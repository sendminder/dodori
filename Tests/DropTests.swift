import AppKit
import UniformTypeIdentifiers

extension Tests {
    static func testDrop(_ root: URL, url: URL) async throws {
        let first = try await MediaReader.song(at: url)
        var state = SavedState()
        state.library.insert([first], into: .library)
        let list = state.library.createPlaylist("Drop target")!
        let model = DodoriModel(storage: nil, state: state)
        let folder = root.appendingPathComponent("A", isDirectory: true)
        let inputs = [url, folder].map { NSItemProvider(object: $0 as NSURL) }
        try check(MusicDrop.files(inputs, to: .playlist(list), in: model), "accept Finder-style file URL providers")
        for _ in 0..<100 {
            if model.library.order.count == 3 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        await model.waitForImports()
        let ids = model.library.ids(in: .playlist(list))
        try check(ids.count == 3 && ids.first == first.id, "ordered drop of file and folder into playlist")
        let selection = Array(ids.reversed())
        let provider = MusicDrop.provider(selection)
        try check(MusicDrop.songs([provider]) { received in model.add(received, to: .favorites) }, "internal selection accepted")
        for _ in 0..<50 {
            if model.library.favorites.count == 3 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        try check(model.library.favorites == Set(ids), "internal multi-selection payload")
        try check(!MusicDrop.files([provider], to: .library, in: model), "internal drags are not Finder imports")
        model.shutdown()
    }
}
