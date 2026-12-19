import Foundation

extension Tests {
    static func testModel(_ root: URL) throws {
        let items = ["달", "Rain", "02", "04"].map { Song(url: root.appendingPathComponent("\($0).mp3"), duration: 90) }
        let ids = items.map(\.id)
        var library = Library()
        try check(library.insert(items, into: .library) == ids, "input order")
        let id = library.createPlaylist("  저녁  ", including: [ids[0], ids[2], ids[0]])!
        try check(library.playlist(id)?.name == "저녁", "trim name")
        try check(library.createPlaylist("저녁") == nil && library.createPlaylist("  ") == nil, "unique names")
        library.renamePlaylist(id, to: "Study")
        try check(library.createPlaylist("STUDY") == nil, "renamed playlists stay unique")
        let copy = Song(url: items[0].url, duration: 22)
        try check(library.insert([copy, items[1]], into: .playlist(id)) == [ids[0], ids[1]], "canonical ids")
        try check(library.songs.count == 4 && library.ids(in: .playlist(id)) == [ids[0], ids[2], ids[1]], "deduplicate")
        library.move([ids[1], ids[2]], in: id, before: ids[0])
        try check(library.ids(in: .playlist(id)) == [ids[2], ids[1], ids[0]], "move multiple")
        library.move([ids[2]], in: id, before: nil)
        try check(library.ids(in: .playlist(id)) == [ids[1], ids[0], ids[2]], "move last")
        library.add([ids[0], ids[1]], to: .favorites)
        library.remove([ids[1]], from: .playlist(id))
        try check(library.ids(in: .favorites) == Array(ids.prefix(2)) && library.songs.count == 4, "remove membership only")
        library.remove([ids[0]], from: .library)
        try check(!library.favorites.contains(ids[0]) && library.playlist(id)?.songIDs == [ids[2]], "cleanup references")
        try check(!library.relink(ids[2], with: items[1]), "block conflict")
        try check(library.relink(ids[2], with: items[0]) && library.songs[ids[2]]?.title == "달", "relink maintains identity")
        var stored = SavedState()
        stored.library = library
        stored.current = ids[2]
        stored.source = .playlist(id)
        stored.repeatMode = .all
        stored.position = 12.345
        let store = Storage(url: root.appendingPathComponent("state/Library.json"))
        try store.flush(stored)
        let restored = try store.read()
        try check(restored == stored, "save and restore")
        library.deletePlaylist(id)
        try check(library.playlists.isEmpty && library.songs.count == 3, "delete playlist only")
        try check(items[1].matches("RAIN") && !items[1].matches("cloudy"), "search")
        try check(TimeLabel.clock(3710.8) == "1:01:50" && TimeLabel.precise(59.98) == "1:00.0", "time labels")

        var queue = PlayQueue()
        queue.reset(ids, from: .library, shuffled: false, current: nil)
        try check(queue.next(after: ids[3], repeatMode: .off, manual: false) == nil, "stop after last")
        try check(queue.next(after: ids[3], repeatMode: .all, manual: false) == ids[0], "wrap all")
        try check(queue.next(after: ids[2], repeatMode: .one, manual: false) == ids[2], "repeat one")
        try check(queue.next(after: ids[2], repeatMode: .one, manual: true) == ids[3], "manual next")
        try check(queue.previous(before: ids[0]) == ids[3], "wrap previous")
        queue.reset(ids, from: .favorites, shuffled: true, current: ids[1])
        try check(queue.ids.first == ids[1] && Set(queue.ids) == Set(ids), "shuffle")
        let extra = UUID()
        queue.reconcile(with: Array(ids.dropFirst()) + [extra])
        try check(queue.ids.last == extra && !queue.ids.contains(ids[0]), "stable shuffle update")

        var marks = Markers()
        try check(!marks.markA(at: 19.99, duration: 20), "invalid A")
        try check(marks.markA(at: 2, duration: 20), "arm A")
        try check(!marks.markB(at: 1, duration: 20), "backwards B")
        try check(!marks.markB(at: 2.05, duration: 20), "too small")
        try check(marks.markB(at: 8, duration: 20), "valid B")
        try check(marks.playbackRange(mode: .one, duration: 20) == 2..<8, "AB priority")
        try check(marks.markA(at: 5, duration: 20) && marks.b == nil, "reset B")
        try check(marks.playbackRange(mode: .one, duration: 20) == 0..<20, "resume repeat mode")
    }
}
