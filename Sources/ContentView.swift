import SwiftUI

struct ContentView: View {
    @StateObject private var store = VideoStore()
    @StateObject private var recorder = Recorder()
    @State private var page = 1   // 0 = Gallery, 1 = Record, 2 = Options

    var body: some View {
        TabView(selection: $page) {
            GalleryView(store: store).tag(0)
            RecordView(recorder: recorder).tag(1)
            OptionsView(recorder: recorder).tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            recorder.store = store
            recorder.prepare()
            UIApplication.shared.isIdleTimerDisabled = true
        }
    }
}
