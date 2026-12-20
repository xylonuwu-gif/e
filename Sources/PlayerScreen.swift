import SwiftUI
import AVKit

/// Full-screen viewer. Swipe left/right to move between photos and videos.
struct PlayerScreen: View {
    @ObservedObject var store: VideoStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var current: URL
    @State private var player: AVPlayer?
    @State private var confirmDelete = false
    @State private var toast: String?

    init(item: VideoItem, store: VideoStore) {
        _store = ObservedObject(wrappedValue: store)
        _current = State(initialValue: item.url)
    }

    private var currentIsVideo: Bool { VideoStore.isVideo(current) }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            TabView(selection: $current) {
                ForEach(store.videos, id: \.self) { url in
                    page(for: url).tag(url)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            topBar

            // Hide the content in the app switcher.
            if scenePhase != .active {
                Color.black.ignoresSafeArea()
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.footnote)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.2).opacity(0.95))
                    .cornerRadius(10)
                    .padding(.bottom, 110)
            }
        }
        .onAppear { activate(current) }
        .onChange(of: current) { url in activate(url) }
        .onDisappear { player?.pause() }
        .onChange(of: scenePhase) { phase in
            if phase != .active { player?.pause() }
        }
        .confirmationDialog("Delete this?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { deleteCurrent() }
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func page(for url: URL) -> some View {
        if VideoStore.isVideo(url) {
            if url == current, let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                Color.black
            }
        } else {
            ImagePage(url: url)
        }
    }

    private var topBar: some View {
        HStack(spacing: 22) {
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
            }
            Spacer()
            if currentIsVideo {
                Button { saveFrame() } label: {
                    Image(systemName: "camera.viewfinder")
                }
            }
            ShareLink(item: current) {
                Image(systemName: "square.and.arrow.up")
            }
            Button { confirmDelete = true } label: {
                Image(systemName: "trash")
            }
        }
        .font(.title2)
        .foregroundColor(.white)
        .shadow(radius: 4)
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    // MARK: Actions

    /// Only the page you're on gets a player; it starts playing right away.
    private func activate(_ url: URL) {
        player?.pause()
        player = nil
        if VideoStore.isVideo(url) {
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
    }

    private func deleteCurrent() {
        let old = current
        let list = store.videos
        let index = list.firstIndex(of: old) ?? 0
        var next: URL?
        if index + 1 < list.count {
            next = list[index + 1]
        } else if index > 0 {
            next = list[index - 1]
        }

        player?.pause()
        guard let next else {
            store.delete(old)
            dismiss()
            return
        }
        current = next
        store.delete(old)
    }

    /// Saves the exact frame you're watching as a photo in the gallery.
    private func saveFrame() {
        guard let player, currentIsVideo else { return }
        let url = current
        let time = player.currentTime()
        Task {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            do {
                let result = try await generator.image(at: time)
                guard let data = UIImage(cgImage: result.image).jpegData(compressionQuality: 0.95) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: VideoStore.newMediaURL(ext: "jpg"))
                await MainActor.run {
                    store.reload()
                    showToast("Frame saved to gallery")
                }
            } catch {
                await MainActor.run { showToast("Couldn’t save the frame") }
            }
        }
    }

    private func showToast(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run { toast = nil }
        }
    }
}

/// A single photo page with pinch to zoom.
private struct ImagePage: View {
    let url: URL
    @State private var image: UIImage?
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { scale = max(1, $0) }
                            .onEnded { _ in withAnimation { scale = 1 } }
                    )
            }
        }
        .task {
            image = await Task.detached { UIImage(contentsOfFile: url.path) }.value
        }
    }
}
