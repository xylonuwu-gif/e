import SwiftUI

struct OptionsView: View {
    @ObservedObject var recorder: Recorder

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Options")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                        .padding(.bottom, 6)

                    caption("Camera")
                    Picker("Camera", selection: $recorder.useFrontCamera) {
                        Text("Back").tag(false)
                        Text("Front").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .disabled(recorder.isRecording)

                    caption("Quality")
                    Picker("Quality", selection: $recorder.resolution) {
                        Text("720p HD").tag(720)
                        Text("1080p").tag(1080)
                        Text("4K").tag(2160)
                    }
                    .pickerStyle(.segmented)
                    .disabled(recorder.isRecording)

                    caption("Frame rate")
                    Picker("Frame rate", selection: $recorder.frameRate) {
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
                    }
                    .pickerStyle(.segmented)
                    .disabled(recorder.isRecording)

                    caption(String(format: "Zoom  %.1fx", recorder.zoom))
                    Slider(value: $recorder.zoom,
                           in: 1...max(recorder.maxZoom, 1.1),
                           step: 0.1)
                        .tint(.gray)

                    if !recorder.activeInfo.isEmpty {
                        Text("Active: \(recorder.activeInfo)")
                            .font(.footnote)
                            .foregroundColor(.gray)
                            .padding(.top, 8)
                    }
                    Text("If the camera can’t do a combination (for example 4K at 60 fps on the front camera), the closest one it supports is used.")
                        .font(.caption)
                        .foregroundColor(Color.gray.opacity(0.7))
                }
                .padding(24)
                .padding(.top, 30)
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .foregroundColor(.gray)
            .padding(.top, 6)
    }
}
