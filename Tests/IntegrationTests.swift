import AVFoundation

extension Tests {
    static func testImport(_ root: URL, url: URL) async throws {
        let fm = FileManager.default
        let nested = root.appendingPathComponent("A")
        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        let item2 = nested.appendingPathComponent("2 두번째.caf")
        let item10 = nested.appendingPathComponent("10 끝.caf")
        let bad = nested.appendingPathComponent("notes.txt")
        try fm.copyItem(at: url, to: item10)
        try fm.copyItem(at: url, to: item2)
        try Data("skip".utf8).write(to: bad)
        try fm.createSymbolicLink(at: nested.appendingPathComponent("cycle"), withDestinationURL: root)
        try fm.copyItem(at: url, to: nested.appendingPathComponent(".hidden.caf"))
        let scan = MediaReader.scan([nested, item2, url, bad])
        try check(scan.urls.count == 3 && scan.failed == 1, "folder filter and deduplication")
        try check(scan.urls.map(\.lastPathComponent) == [item2, item10, url].map(\.lastPathComponent),
                  "natural order, even with mixed roots")
        let song = try await MediaReader.song(at: url)
        let envelope = try MediaReader.waveform(at: url)
        try check(song.title == "Signal" && song.duration == 16, "filename fallback")
        try check(envelope.count == 1024 && envelope.max() == 1 && envelope.min()! > 0, "normalized waveform")
        let uneven = try MediaReader.waveform(at: url, bins: 4103)
        try check(uneven.count == 4103 && uneven.last! > 0.2, "waveform covers the final bin")

        var state = SavedState()
        state.library.insert([song], into: .library)
        let storage = Storage(url: root.appendingPathComponent("model/Library.json"))
        let model = DodoriModel(storage: storage, state: state)
        model.createPlaylist("밤", songs: [])
        let destination = model.collection
        model.importFiles([nested], to: destination)
        model.importFiles([item2, url], to: destination)
        await model.waitForImports()
        try check(model.library.ids(in: destination).count == 3 && model.library.order.count == 3, "queued imports")
        try check(model.visibleIDs.last == song.id, "reuse library song")
        model.select(model.visibleIDs[0])
        model.select(model.visibleIDs[2], modifiers: .shift)
        try check(model.selection.count == 3, "range select")
        model.select(model.visibleIDs[1], modifiers: .command)
        try check(model.selection.count == 2, "multi-select")
        model.search = "끝"
        try check(model.visibleIDs.count == 1, "Korean search")
        model.show(.library)
        model.toggleFavorite(song.id)
        model.setRepeatMode(.all)
        model.setVolume(0.41)
        model.toggleMute()
        model.shutdown()
        let resumed = DodoriModel(storage: storage)
        try check(resumed.library == model.library && resumed.repeatMode == .all, "restore library and repeat")
        try check(resumed.volume == 0.41 && resumed.activeVolume == 0, "restore muted volume")
        resumed.toggleMute()
        try check(resumed.activeVolume == 0.41, "unmute to previous volume")
        resumed.remove([song.id], from: .library)
        try check(fm.fileExists(atPath: url.path), "source file kept")
        resumed.shutdown()
    }

    static func testFormats(_ directory: URL) async throws -> Int {
        let sources = MediaReader.scan([directory]).urls
        guard !sources.isEmpty else { return 0 }
        try check(sources.count == 5, "fixture set")
        let output = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let engine = PlaybackEngine()
        try engine.useOfflineOutput(output)
        for url in sources {
            let ext = url.pathExtension
            do {
                progress("Reading \(ext) metadata")
                let song = try await MediaReader.song(at: url)
                try check(abs(song.duration - 3.2) < 0.1, "\(ext) duration")
                if ext == "mp3" || ext == "m4a" {
                    try check(song.title == "달빛" && song.artist == "Dodori" && song.album == "Midnight", "\(ext) tags")
                }
                if ext == "mp3" {
                    let cover = await MediaReader.artwork(at: url)
                    try check(song.hasArtwork && cover?.width == 384, "MP3 embedded artwork")
                }
                progress("Decoding \(ext) waveform")
                let envelope = try MediaReader.waveform(at: url)
                try check(envelope.count == 1024 && envelope.max() == 1, "\(ext) waveform")
                progress("Looping \(ext) audio")
                try engine.open(url)
                try engine.play(from: 0.45, loop: 0.45..<0.95)
                for _ in 0..<15 {
                    let frames = try engine.render(4096)
                    try check(frames.contains { abs($0) > 0.03 }, "\(ext) muted output")
                }
                try check((0.45..<0.95).contains(engine.position), "\(ext) position after wraps")
                engine.pause()
                var finished = false
                engine.onFinish = { finished = true }
                try engine.play(from: engine.duration - 0.20, loop: nil)
                for _ in 0..<4 where engine.isPlaying {
                    _ = try engine.render(4096)
                    await Task.yield()
                }
                try await Task.sleep(for: .milliseconds(50))
                try check(finished, "\(ext) whole-track end callback")
                engine.onFinish = nil
            } catch { throw CheckError("Format \(ext)  \(error)") }
        }
        engine.close()
        return sources.count
    }

    static func testTransport(_ root: URL, url: URL) async throws {
        let first = try await MediaReader.song(at: url)
        let second = try await MediaReader.song(at: root.appendingPathComponent("A/2 두번째.caf"))
        var state = SavedState()
        state.library.insert([first, second], into: .library)
        state.repeatMode = .all
        state.volume = 1
        let player = PlaybackEngine()
        try player.useOfflineOutput(format)
        let model = DodoriModel(storage: nil, state: state, player: player)
        progress("Testing final track to first track")
        model.playSong(second.id)
        model.seek(to: 15.99)
        _ = try player.render(2048)
        try await Task.sleep(for: .milliseconds(75))
        try check(model.isPlaying && model.currentID == first.id, "repeat all after final track")
        progress("Testing single-track repeat")
        model.setRepeatMode(.one)
        model.seek(to: 15.99)
        let rendered = try player.render(2048)
        try check(abs(rendered[480] - sample(0)) < 0.0001 && model.currentID == first.id, "repeat one at boundary")
        model.seek(to: 1.5)
        progress("Testing AB repeat")
        model.setLoop(from: 1.5, to: 1.75)
        for _ in 0..<4 { _ = try player.render(4096) }
        try check((1.5..<1.75).contains(player.position), "loop stays within AB")
        let position = player.position
        model.preferences.language = .japanese
        try check(model.text(.repeatOne) == "1曲リピート" && model.isPlaying &&
                  player.position == position && model.markers.range == 1.5..<1.75, "language switch during playback")
        let afterSwitch = try player.render(1024)
        try check(abs(afterSwitch[0] - sample(Int((position * Double(rate)).rounded()))) < 0.0001,
                  "changing language must not restart the current loop")
        model.clearLoop()
        try check(model.repeatMode == .one && model.markers.a == nil, "restore one after AB")
        progress("Testing next and stop")
        model.next()
        try check(model.currentID == second.id, "manual next overrides repeat one")
        model.setRepeatMode(.off)
        model.seek(to: 15.99)
        _ = try player.render(2048)
        try await Task.sleep(for: .milliseconds(75))
        try check(!model.isPlaying && model.elapsed == 0, "stop after final track")
        model.shutdown()
    }
}

extension Tests {
    /// Exercise real-time callbacks in a desktop session. Mute only this player's
    /// node before playback and never change the user's system audio settings.
    static func testSilentDevice(_ url: URL) async throws {
        progress("Verifying muted device playback")
        let audio = PlaybackEngine()
        try audio.open(url)
        defer { audio.close() }
        audio.volume = 0
        try check(audio.volume == 0, "test node must be muted")
        try audio.play(from: 1, loop: 1..<1.5)
        try await Task.sleep(for: .milliseconds(400))
        audio.setEqualizer(EQState(enabled: true, curve: EQPreset.bass.curve))
        try await Task.sleep(for: .milliseconds(385))
        try check(audio.volume == 0, "changing EQ preserves the test node mute")
        try check(audio.isPlaying && (1.001..<1.5).contains(audio.position), "muted device clock")
        audio.pause()
        let paused = audio.position
        try await Task.sleep(for: .milliseconds(80))
        try check(audio.position == paused, "pause freezes device clock")
        progress("Checking hardware playback completion")
        var finished = false
        audio.onFinish = { finished = true }
        try audio.play(from: 15.8, loop: nil)
        for _ in 0..<100 {
            if finished { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        try check(finished && !audio.isPlaying, "device playback completion")
    }
}
