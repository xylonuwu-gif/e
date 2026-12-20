import SwiftUI

struct RecordView: View {
    @ObservedObject var recorder: Recorder

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if recorder.isRecording {
                VStack {
                    HStack {
                        Spacer()
                        Circle()
                            .fill(Color(red: 0.35, green: 0, blue: 0))
                            .frame(width: 10, height: 10)
                            .padding(24)
                    }
                    Spacer()
                }
            }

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
