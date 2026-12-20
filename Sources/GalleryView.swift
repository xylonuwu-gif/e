import SwiftUI
import AVKit

struct GalleryView: View {
    @ObservedObject var store: VideoStore
    @State private var selected: VideoItem?

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 2)]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if store.videos.isEmpty {
                Text("No videos yet")
                    .foregroundColor(.gray)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 2) {
                        ForEach(store.videos, id: \.self) { url in
                            ThumbnailView(url: url)
                                .onTapGesture { selected = VideoItem(url: url) }
                        }
                    }
                }
            }
        }
        .fullScreenCover(item: $selected) { item in
            PlayerScreen(item: item, store: store)
        }
    }
}

struct ThumbnailView: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        Color(white: 0.12)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay(
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
            )
            .clipped()
            .contentShape(Rectangle())
            .task { image = await Self.thumbnail(for: url) }
    }

    static func thumbnail(for url: URL) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 400, height: 400)
        do {
            let result = try await generator.image(at: CMTime(value: 1, timescale: 10))
            return UIImage(cgImage: result.image)
        } catch {
            return nil
        }
    }
}

struct PlayerScreen: View {
    let item: VideoItem
    @ObservedObject var store: VideoStore
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var confirmDelete = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            VideoPlayer(player: player)
                .ignoresSafeArea()

            HStack(spacing: 22) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                Spacer()
                ShareLink(item: item.url) {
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
        .onAppear {
            let p = AVPlayer(url: item.url)
            player = p
            p.play()
        }
        .onDisappear { player?.pause() }
        .confirmationDialog("Delete this video?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                player?.pause()
                store.delete(item.url)
                dismiss()
            }
        }
    }
}
