import Foundation

struct VideoItem: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Keeps recordings in the app's own private folder (not the Photos app).
final class VideoStore: ObservableObject {
    @Published var videos: [URL] = []

    static let directory: URL = {
        let base = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Videos", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    init() { reload() }

    static func newFileURL() -> URL {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return directory.appendingPathComponent("Recording-" + f.string(from: Date()) + ".mov")
    }

    func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.directory, includingPropertiesForKeys: [.creationDateKey])) ?? []
        videos = urls
            .filter { $0.pathExtension.lowercased() == "mov" }
            .sorted { created($0) > created($1) }
    }

    func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        reload()
    }

    private func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }
}
