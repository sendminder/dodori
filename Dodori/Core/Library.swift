import Foundation

struct Song: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var url: URL
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var hasArtwork: Bool

    init(id: UUID = UUID(), url: URL, title: String? = nil, artist: String = "",
         album: String = "", duration: Double, hasArtwork: Bool = false) {
        self.id = id
        self.url = url
        self.title = title?.nilIfEmpty ?? url.deletingPathExtension().lastPathComponent
        self.artist = artist
        self.album = album
        self.duration = duration
        self.hasArtwork = hasArtwork
    }

    var format: String { url.pathExtension.uppercased() }

    func matches(_ query: String) -> Bool {
        query.isEmpty || [title, artist, album, url.lastPathComponent].contains {
            $0.localizedStandardContains(query)
        }
    }
}

extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct Playlist: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var songIDs: [UUID]
}

enum CollectionID: Hashable, Codable {
    case library, favorites, playlist(UUID)

    var playlistID: UUID? {
        guard case .playlist(let id) = self else { return nil }
        return id
    }
}

struct Library: Codable, Equatable {
    private(set) var songs: [UUID: Song] = [:]
    private(set) var order: [UUID] = []
    private(set) var favorites: Set<UUID> = []
    private(set) var playlists: [Playlist] = []

    func playlist(_ id: UUID) -> Playlist? { playlists.first { $0.id == id } }

    func contains(_ collection: CollectionID) -> Bool {
        guard case .playlist(let id) = collection else { return true }
        return playlist(id) != nil
    }

    func ids(in collection: CollectionID) -> [UUID] {
        switch collection {
        case .library: order
        case .favorites: order.filter(favorites.contains)
        case .playlist(let id): playlist(id)?.songIDs ?? []
        }
    }

    func canNamePlaylist(_ name: String, except id: UUID? = nil) -> Bool {
        guard let name = name.nilIfEmpty else { return false }
        return !playlists.contains {
            $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    @discardableResult
    mutating func createPlaylist(_ name: String, including ids: [UUID] = []) -> UUID? {
        guard canNamePlaylist(name), let clean = name.nilIfEmpty else { return nil }
        let id = UUID()
        playlists.append(Playlist(id: id, name: clean, songIDs: []))
        add(ids, to: .playlist(id))
        return id
    }

    mutating func renamePlaylist(_ id: UUID, to name: String) {
        guard canNamePlaylist(name, except: id), let name = name.nilIfEmpty,
              let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = name
    }

    mutating func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
    }

    /// Return IDs in input order, including matches already in the library.
    /// The same file can be added to another playlist without importing it twice.
    @discardableResult
    mutating func insert(_ batch: [Song], into target: CollectionID) -> [UUID] {
        var known = Dictionary(order.compactMap { id in
            songs[id].map { ($0.url, id) }
        }, uniquingKeysWith: { first, _ in first })
        var ids: [UUID] = []
        for song in batch {
            if let existing = known[song.url] {
                ids.append(existing)
            } else {
                songs[song.id] = song
                known[song.url] = song.id
                order.append(song.id)
                ids.append(song.id)
            }
        }
        add(ids, to: target)
        return ids
    }

    @discardableResult
    mutating func add(_ ids: [UUID], to collection: CollectionID) -> Int {
        let valid = ids.filter { songs[$0] != nil }
        switch collection {
        case .library:
            return 0
        case .favorites:
            let before = favorites.count
            favorites.formUnion(valid)
            return favorites.count - before
        case .playlist(let id):
            guard let i = playlists.firstIndex(where: { $0.id == id }) else { return 0 }
            var seen = Set(playlists[i].songIDs)
            let fresh = valid.filter { seen.insert($0).inserted }
            playlists[i].songIDs.append(contentsOf: fresh)
            return fresh.count
        }
    }

    mutating func remove(_ ids: Set<UUID>, from collection: CollectionID) {
        switch collection {
        case .favorites:
            favorites.subtract(ids)
        case .playlist(let id):
            guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
            playlists[i].songIDs.removeAll(where: ids.contains)
        case .library:
            for id in ids { songs.removeValue(forKey: id) }
            order.removeAll(where: ids.contains)
            favorites.subtract(ids)
            for index in playlists.indices {
                playlists[index].songIDs.removeAll(where: ids.contains)
            }
        }
    }

    /// Move a selection as one block, preserving playlist order even if selected backwards.
    mutating func move(_ selection: Set<UUID>, in playlistID: UUID, before target: UUID?) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }),
              target.map({ !selection.contains($0) }) ?? true else { return }
        var items = playlists[i].songIDs
        let moving = items.filter(selection.contains)
        items.removeAll(where: selection.contains)
        let destination = target.flatMap { items.firstIndex(of: $0) } ?? items.endIndex
        items.insert(contentsOf: moving, at: destination)
        playlists[i].songIDs = items
    }

    mutating func relink(_ id: UUID, with replacement: Song) -> Bool {
        guard songs[id] != nil, !songs.values.contains(where: {
            $0.id != id && $0.url == replacement.url
        }) else { return false }
        songs[id] = Song(id: id, url: replacement.url, title: replacement.title,
                         artist: replacement.artist, album: replacement.album,
                         duration: replacement.duration, hasArtwork: replacement.hasArtwork)
        return true
    }
}

enum TimeLabel {
    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 && seconds < Double(Int.max) else { return "0:00" }
        let t = Int(seconds)
        if t >= 3600 {
            return String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60)
        }
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    static func precise(_ seconds: Double) -> String {
        let ticks = Int((seconds * 10).rounded())
        return clock(Double(ticks / 10)) + ".\(ticks % 10)"
    }
}
