import SwiftUI

struct OptionsView: View {
    @ObservedObject var recorder: Recorder

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                Text("Options")
                    .font(.title2.bold())
                    .foregroundColor(.white)

                Text("Camera")
                    .foregroundColor(.gray)

                Picker("Camera", selection: $recorder.useFrontCamera) {
                    Text("Back").tag(false)
                    Text("Front").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(recorder.isRecording)

                Spacer()
            }
            .padding(24)
            .padding(.top, 30)
        }
    }
}
