import AVFoundation
import Foundation

final class Recorder: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    @Published var isRecording = false
    @Published var message = "Tap to record"

    /// Camera choice from the Options page (saved between launches).
    @Published var useFrontCamera: Bool = UserDefaults.standard.bool(forKey: "useFrontCamera") {
        didSet {
            UserDefaults.standard.set(useFrontCamera, forKey: "useFrontCamera")
            let front = useFrontCamera
            queue.async {
                self.wantFront = front
                self.applyCamera()
            }
        }
    }

    var store: VideoStore?

    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "recorder.session")
    private var configured = false
    private var wantFront = false   // only touched on `queue`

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
                self.wantFront = UserDefaults.standard.bool(forKey: "useFrontCamera")
                self.configure()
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
        }
    }

    private func applyCamera() {
        guard configured, !output.isRecording else { return }
        session.beginConfiguration()
        for input in session.inputs {
            if let dev = input as? AVCaptureDeviceInput, dev.device.hasMediaType(.video) {
                session.removeInput(dev)
            }
        }
        addVideoInput()
        session.commitConfiguration()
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
            self.store?.reload()
            self.message = saved ? "Saved to gallery. Tap to record again"
                                 : "Couldn’t save. Tap to try again"
        }
    }
}
