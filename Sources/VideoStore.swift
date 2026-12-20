import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct VideoItem: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Lets a video picked from the photo picker be copied into the app's folder.
struct MovieFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dest = VideoStore.newMediaURL(ext: ext)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return MovieFile(url: dest)
        }
    }
}

/// Keeps recordings and imported photos/videos in the app's own private
/// folder (not the Photos app).
final class VideoStore: ObservableObject {
    @Published var videos: [URL] = []
    @Published var isImporting = false

    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "tiff", "tif", "webp", "bmp"]

    static let directory: URL = {
        var base = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Videos", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? base.setResourceValues(values)
        return base
    }()

    init() { reload() }

    static func isVideo(_ url: URL) -> Bool {
        videoExtensions.contains(url.pathExtension.lowercased())
    }

    private static var stamp: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return f.string(from: Date())
    }

    /// Where a new camera recording goes.
    static func newFileURL() -> URL {
        directory.appendingPathComponent("Recording-" + stamp + ".mov")
    }

    /// Where an imported photo or video goes.
    static func newMediaURL(ext: String) -> URL {
        let id = UUID().uuidString.prefix(6)
        return directory.appendingPathComponent("Import-\(stamp)-\(id).\(ext)")
    }

    func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.directory, includingPropertiesForKeys: [.creationDateKey])) ?? []
        videos = urls
            .filter {
                let e = $0.pathExtension.lowercased()
                return Self.videoExtensions.contains(e) || Self.imageExtensions.contains(e)
            }
            .sorted { created($0) > created($1) }
    }

    func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        reload()
    }

    func deleteAll() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.directory, includingPropertiesForKeys: nil)) ?? []
        for url in urls { try? FileManager.default.removeItem(at: url) }
        reload()
    }

    @MainActor
    func importItems(_ items: [PhotosPickerItem]) async {
        isImporting = true
        for item in items {
            let isMovie = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            if isMovie {
                _ = try? await item.loadTransferable(type: MovieFile.self)
            } else if let data = try? await item.loadTransferable(type: Data.self) {
                let guess = item.supportedContentTypes
                    .first(where: { $0.conforms(to: .image) })?
                    .preferredFilenameExtension ?? "jpg"
                let ext = Self.imageExtensions.contains(guess.lowercased()) ? guess.lowercased() : "jpg"
                try? data.write(to: Self.newMediaURL(ext: ext))
            }
        }
        isImporting = false
        reload()
    }

    private func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }
}
