import SwiftUI

struct RecordView: View {
    @ObservedObject var recorder: Recorder

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Fully black while recording; a faint hint only when idle.
            VStack {
                Spacer()
                Text(recorder.message)
                    .font(.footnote)
                    .foregroundColor(Color.gray.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { recorder.toggle() }
    }
}
