import AVFoundation
import UIKit

final class Recorder: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    @Published var isRecording = false
    @Published var message = "Tap to record"
    @Published var activeInfo = ""
    @Published var maxZoom: Double = 10

    // MARK: Saved settings

    @Published var useFrontCamera: Bool = UserDefaults.standard.bool(forKey: "useFrontCamera") {
        didSet {
            UserDefaults.standard.set(useFrontCamera, forKey: "useFrontCamera")
            pushSettings(.camera)
        }
    }

    /// 720, 1080 or 2160 (4K)
    @Published var resolution: Int = {
        let v = UserDefaults.standard.integer(forKey: "resolution")
        return [720, 1080, 2160].contains(v) ? v : 1080
    }() {
        didSet {
            UserDefaults.standard.set(resolution, forKey: "resolution")
            pushSettings(.format)
        }
    }

    /// 30 or 60
    @Published var frameRate: Int = {
        let v = UserDefaults.standard.integer(forKey: "frameRate")
        return v == 60 ? 60 : 30
    }() {
        didSet {
            UserDefaults.standard.set(frameRate, forKey: "frameRate")
            pushSettings(.format)
        }
    }

    @Published var zoom: Double = {
        let v = UserDefaults.standard.double(forKey: "zoom")
        return v >= 1 ? v : 1
    }() {
        didSet {
            UserDefaults.standard.set(zoom, forKey: "zoom")
            pushSettings(.zoom)
        }
    }

    var store: VideoStore?

    // MARK: Internals

    private enum Change { case camera, format, zoom }

    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "recorder.session")
    private var configured = false
    private var currentDevice: AVCaptureDevice?

    // Only touched on `queue`
    private var wantFront = false
    private var wantRes = 1080
    private var wantFPS = 30
    private var wantZoom: CGFloat = 1

    // Only touched on the main thread
    private var savedBrightness: CGFloat?

    // MARK: Setup

    func prepare() {
        requestAccess { [weak self] granted in
            guard let self = self else { return }
            guard granted else {
                DispatchQueue.main.async {
                    self.message = "Allow camera and microphone in Settings"
                }
                return
            }
            self.queue.async {
                let d = UserDefaults.standard
                self.wantFront = d.bool(forKey: "useFrontCamera")
                self.wantRes = [720, 1080, 2160].contains(d.integer(forKey: "resolution"))
                    ? d.integer(forKey: "resolution") : 1080
                self.wantFPS = d.integer(forKey: "frameRate") == 60 ? 60 : 30
                self.wantZoom = CGFloat(max(1, d.double(forKey: "zoom")))

                self.configure()
                self.applyFormat()
                self.applyZoom()
                self.publishInfo()
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    private func requestAccess(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { video in
            AVCaptureDevice.requestAccess(for: .audio) { audio in
                done(video && audio)
            }
        }
    }

    private func configure() {
        guard !configured else { return }
        session.beginConfiguration()
        session.sessionPreset = .high

        addVideoInput()

        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(input) {
            session.addInput(input)
        }
        if session.canAddOutput(output) {
            session.addOutput(output)
        }

        session.commitConfiguration()
        configured = true
    }

    private func addVideoInput() {
        let position: AVCaptureDevice.Position = wantFront ? .front : .back
        if let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: cam),
           session.canAddInput(input) {
            session.addInput(input)
            currentDevice = cam
        }
    }

    // MARK: Applying settings

    private func pushSettings(_ change: Change) {
        let front = useFrontCamera
        let res = resolution
        let fps = frameRate
        let z = CGFloat(zoom)
        queue.async {
            self.wantFront = front
            self.wantRes = res
            self.wantFPS = fps
            self.wantZoom = z
            self.reconfigure(change)
        }
    }

    private func reconfigure(_ change: Change) {
        guard configured else { return }

        // While recording, only zoom may change.
        if change == .zoom || output.isRecording {
            applyZoom()
            return
        }

        if change == .camera {
            session.beginConfiguration()
            for input in session.inputs {
                if let dev = input as? AVCaptureDeviceInput, dev.device.hasMediaType(.video) {
                    session.removeInput(dev)
                }
            }
            addVideoInput()
            session.commitConfiguration()
        }

        applyFormat()
        applyZoom()
        publishInfo()
    }

    /// Picks a camera format matching the wanted size and frame rate.
    private func applyFormat() {
        guard let device = currentDevice else { return }

        let width: Int32
        let height: Int32
        switch wantRes {
        case 720:  width = 1280; height = 720
        case 2160: width = 3840; height = 2160
        default:   width = 1920; height = 1080
        }

        func find(fps: Int) -> AVCaptureDevice.Format? {
            device.formats.first { f in
                let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                guard d.width == width && d.height == height else { return false }
                return f.videoSupportedFrameRateRanges.contains {
                    $0.minFrameRate <= Double(fps) && Double(fps) <= $0.maxFrameRate
                }
            }
        }

        var usedFPS = wantFPS
        var format = find(fps: wantFPS)
        if format == nil {
            usedFPS = 30
            format = find(fps: 30)
        }
        guard let chosen = format else { return }   // keep what the camera already uses

        do {
            try device.lockForConfiguration()
            device.activeFormat = chosen
            let duration = CMTime(value: 1, timescale: CMTimeScale(usedFPS))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            device.unlockForConfiguration()
        } catch {
            // ignore; the previous format stays active
        }
    }

    private func applyZoom() {
        guard let device = currentDevice else { return }
        let limit = min(device.activeFormat.videoMaxZoomFactor, 10)
        let z = max(1, min(wantZoom, limit))
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = z
            device.unlockForConfiguration()
        } catch {}
    }

    private func publishInfo() {
        guard let device = currentDevice else { return }
        let d = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let fps = Int((1.0 / CMTimeGetSeconds(device.activeVideoMinFrameDuration)).rounded())
        let limit = Double(min(device.activeFormat.videoMaxZoomFactor, 10))
        let text = "\(d.width)x\(d.height) at \(fps) fps"
        DispatchQueue.main.async {
            self.activeInfo = text
            self.maxZoom = limit
            if self.zoom > limit { self.zoom = limit }
        }
    }

    // MARK: Screen brightness

    func dimScreen() {
        if savedBrightness == nil { savedBrightness = UIScreen.main.brightness }
        UIScreen.main.brightness = 0
    }

    func restoreScreen() {
        if let b = savedBrightness {
            UIScreen.main.brightness = b
            savedBrightness = nil
        }
    }

    // MARK: Tap handling

    func toggle() {
        queue.async {
            if self.output.isRecording {
                self.output.stopRecording()
                return
            }
            guard self.session.isRunning else {
                DispatchQueue.main.async { self.message = "Camera not ready. Tap again" }
                return
            }
            if let conn = self.output.connection(with: .video), conn.isVideoOrientationSupported {
                conn.videoOrientation = .portrait
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + ".mov")
            self.output.startRecording(to: url, recordingDelegate: self)
        }
    }

    // MARK: Delegate

    func fileOutput(_ output: AVCaptureFileOutput,
                    didStartRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async {
            self.isRecording = true
            self.message = ""
            self.dimScreen()
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput,
                    didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection],
                    error: Error?) {
        var saved = false
        do {
            try FileManager.default.moveItem(at: outputFileURL, to: VideoStore.newFileURL())
            saved = true
        } catch {
            saved = false
        }
        DispatchQueue.main.async {
            self.isRecording = false
            self.restoreScreen()
            self.store?.reload()
            self.message = saved ? "Saved to gallery. Tap to record again"
                                 : "Couldn’t save. Tap to try again"
        }
    }
}
