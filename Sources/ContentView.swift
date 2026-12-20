import SwiftUI

struct ContentView: View {
    @StateObject private var store = VideoStore()
    @StateObject private var recorder = Recorder()
    @StateObject private var vault = Vault()
    @State private var page = 1   // 0 = Gallery, 1 = Record, 2 = Options
    @State private var wasInBackground = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $page) {
            GalleryView(store: store, vault: vault).tag(0)
            RecordView(recorder: recorder).tag(1)
            OptionsView(recorder: recorder).tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .overlay {
            // Hide the gallery in the app switcher.
            if scenePhase != .active && page == 0 {
                Color.black.ignoresSafeArea()
            }
        }
        .onAppear {
            recorder.store = store
            recorder.prepare()
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onChange(of: page) { newPage in
            // Entering the gallery asks for Face ID; leaving it locks it again.
            if newPage == 0 {
                vault.authenticateIfNeeded()
            } else {
                vault.lock()
            }
        }
        .onChange(of: scenePhase) { phase in
            // Never leave the phone dimmed if the app is left.
            if phase != .active {
                recorder.restoreScreen()
            } else if recorder.isRecording {
                recorder.dimScreen()
            }

            if phase == .background {
                vault.lock()
                wasInBackground = true
            }
            if phase == .active && wasInBackground {
                wasInBackground = false
                if page == 0 { vault.authenticateIfNeeded() }
            }
        }
    }
}
