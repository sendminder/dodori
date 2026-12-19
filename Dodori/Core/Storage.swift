import Foundation

struct SavedState: Codable, Equatable {
    var library = Library()
    var selected = CollectionID.library
    var source = CollectionID.library
    var current: UUID?
    var position = 0.0
    var volume: Float = 0.65
    var muted = false
    var repeatMode = RepeatMode.off
    var shuffle = false
}

final class Storage {
    static var application: Storage {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        // Keep the original identifier so existing libraries and playlists remain available.
        let folder = Bundle.main.bundleIdentifier ?? "local.melo.player"
        return Storage(url: base.appendingPathComponent(folder).appendingPathComponent("Library.json"))
    }

    let url: URL
    private let queue = DispatchQueue(label: "dodori.save", qos: .utility)

    init(url: URL) { self.url = url }

    func read() throws -> SavedState {
        guard FileManager.default.fileExists(atPath: url.path) else { return SavedState() }
        return try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: url))
    }

    func save(_ state: SavedState, failure: @escaping @MainActor (String) -> Void) {
        queue.async { [self] in
            do { try write(state) }
            catch {
                let message = error.localizedDescription
                DispatchQueue.main.async { failure(message) }
            }
        }
    }

    func flush(_ state: SavedState) throws {
        try queue.sync { try write(state) }
    }

    private func write(_ state: SavedState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }

    func backUpUnreadableFile() throws {
        let copy = url.deletingLastPathComponent().appendingPathComponent("Library-backup-\(UUID()).json")
        try FileManager.default.copyItem(at: url, to: copy)
    }
}
