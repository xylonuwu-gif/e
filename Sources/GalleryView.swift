import SwiftUI
import AVKit
import PhotosUI
import ImageIO

struct GalleryView: View {
    @ObservedObject var store: VideoStore
    @ObservedObject var vault: Vault
    @State private var selected: VideoItem?
    @State private var picked: [PhotosPickerItem] = []

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 2)]

    var body: some View {
        Group {
            if vault.isUnlocked {
                content
            } else {
                LockView(vault: vault, onReset: { store.deleteAll() })
            }
        }
        .onChange(of: vault.isUnlocked) { unlocked in
            if !unlocked { selected = nil }
        }
    }

    private var content: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                if store.videos.isEmpty {
                    Spacer()
                    Text("Nothing here yet.\nTap + to add photos or videos.")
                        .multilineTextAlignment(.center)
                        .foregroundColor(.gray)
                    Spacer()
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
        }
        .fullScreenCover(item: $selected) { item in
            PlayerScreen(item: item, store: store)
        }
        .onChange(of: picked) { items in
            guard !items.isEmpty else { return }
            Task { @MainActor in
                await store.importItems(items)
                picked = []
            }
        }
    }

    private var header: some View {
        HStack(spacing: 22) {
            Button { vault.lock() } label: {
                Image(systemName: "lock.fill")
            }
            Spacer()
            if store.isImporting {
                ProgressView().tint(.gray)
            }
            PhotosPicker(selection: $picked, matching: .any(of: [.images, .videos])) {
                Image(systemName: "plus")
            }
        }
        .font(.title3)
        .foregroundColor(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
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
            .overlay(alignment: .bottomLeading) {
                if VideoStore.isVideo(url) {
                    Image(systemName: "play.fill")
                        .font(.caption2)
                        .foregroundColor(.white)
                        .shadow(radius: 2)
                        .padding(6)
                }
            }
            .contentShape(Rectangle())
            .task { image = await Self.thumbnail(for: url) }
    }

    static func thumbnail(for url: URL) async -> UIImage? {
        if VideoStore.isVideo(url) {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 400, height: 400)
            do {
                let result = try await generator.image(at: CMTime(value: 1, timescale: 10))
                return UIImage(cgImage: result.image)
            } catch {
                return nil
            }
        } else {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 400
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            return UIImage(cgImage: cg)
        }
    }
}
