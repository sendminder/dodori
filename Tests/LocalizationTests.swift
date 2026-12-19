import Foundation

extension Tests {
    static func testLanguages(_ root: URL, url: URL) async throws {
        guard let resources = Bundle.main.resourceURL else { throw CheckError("No test resources") }
        try testTranslations(resources)

        try check(AppLanguage.preferred(in: ["it-IT", "ko-KR", "en-US"]) == .korean, "preferred language order")
        try check(AppLanguage.preferred(in: ["es-MX"]) == .spanish, "Spanish region")
        try check(AppLanguage.preferred(in: ["pt-PT"]) == .portuguese, "Portuguese region")
        try check(AppLanguage.preferred(in: ["zh-CN"]) == .simplifiedChinese, "mainland Chinese")
        try check(AppLanguage.preferred(in: ["zh-TW"]) == .traditionalChinese, "Taiwanese Chinese")
        try check(AppLanguage.preferred(in: ["zh-HK"]) == .traditionalChinese, "Hong Kong Chinese")
        try check(AppLanguage.preferred(in: ["zh-Hans-TW"]) == .simplifiedChinese, "explicit script wins")
        try check(AppLanguage.preferred(in: ["it-IT"]) == .english, "unsupported languages")
        try check(AppLanguage.preferred(in: []) == .english, "no language preference")
        try check(Messages(.system).language == AppLanguage.preferred(), "system default")
        let en = Messages(.english), ko = Messages(.korean)
        try check(en.songs(1) == "1 song" && en.songs(0) == "0 songs" && en.songs(2) == "2 songs", "English plurals")
        try check(Messages(.french).songs(0) == "0 morceau", "French zero")
        try check(ko.duration(3660) == "1시간 1분" && ko.duration(67) == "1분 7초" &&
                  ko.duration(6) == "6초", "duration formats")
        try check(Messages(.german).preciseTime(72.5) == "1:12,5", "decimal separator")
        let title = "모음 100% %@ 🌙"
        try check(ko(.addedTo, ko.songs(3), title) == "‘\(title)’에 3곡을 추가했습니다.", "reordered Korean placeholders")
        try check(en(.addedTo, en.songs(3), title) == "Added 3 songs to “\(title)”.", "English placeholders")

        let suite = "local.dodori.test.\(UUID())"
        guard let defaults = UserDefaults(suiteName: suite) else { throw CheckError("test defaults unavailable") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = Preferences(defaults: defaults)
        try check(fresh == Preferences(), "fresh installation follows system and previous player behavior")
        try check(Preferences(defaults: defaults, upgrading: true).language == .system, "relaunch after first library save")
        defaults.set("unsupported", forKey: "displayLanguage")
        defaults.set(600, forKey: "skipSeconds")
        try check(Preferences(defaults: defaults) == fresh, "invalid preferences use defaults")
        defaults.removePersistentDomain(forName: suite)

        var state = SavedState()
        let song = Song(url: url, title: "Night 밤", artist: "Été", duration: 16)
        state.library.insert([song], into: .library)
        let list = state.library.createPlaylist(title, including: [song.id])!
        state.selected = .playlist(list)
        state.current = song.id
        state.position = 3.9
        let storage = Storage(url: root.appendingPathComponent("languages/Library.json"))
        try storage.flush(state)
        let model = DodoriModel(storage: storage, defaults: defaults)
        try check(model.preferences.language == .korean && model.elapsed == 3.9, "existing library stays in Korean")
        model.setLoop(from: 4.5, to: 6.5)
        model.search = "밤"
        model.select(song.id)
        model.preferences.language = .english
        try check(model.text(.settings) == "Settings" && model.name(of: .library) == "All Music", "immediate language change")
        try check(model.current == song && model.text.artist(of: song) == "Été" && model.name(of: .playlist(list)) == title,
                  "user data preserved")
        try check(model.markers.range == 4.5..<6.5 && model.elapsed == 4.5 &&
                  model.visibleIDs == [song.id] && model.selection == [song.id], "loop, position, selection and search survive")
        model.preferences.skip = .fifteen
        model.preferences.playOnFirstImport = false
        model.preferences.rememberPosition = false
        try check(model.elapsed == 4.5 && model.seekStep == 15, "settings do not cause a seek")
        model.shutdown()
        let resumed = DodoriModel(storage: storage, defaults: defaults)
        try check(resumed.preferences == model.preferences && resumed.text(.settings) == "Settings", "settings persisted")
        try check(resumed.elapsed == 0 && resumed.current == song && resumed.library == state.library, "resume disabled")
        resumed.preferences.rememberPosition = true
        resumed.preferences.language = .system
        resumed.seek(to: 9.5)
        resumed.shutdown()
        let restored = DodoriModel(storage: storage, defaults: defaults)
        try check(restored.preferences.language == .system && restored.elapsed == 9.5, "re-enable resume and system language")
        restored.shutdown()

        let empty = DodoriModel(storage: nil, state: SavedState(muted: true), defaults: defaults)
        empty.importFiles([url], to: .library)
        await empty.waitForImports()
        try check(empty.library.order.count == 1 && !empty.isPlaying && empty.currentID == nil, "first-import autoplay disabled")
        empty.shutdown()
    }

    // Read each table directly so a missing translation cannot hide behind the English fallback.
    private static func testTranslations(_ resources: URL) throws {
        let two: Set<MessageKey> = [.durationHM, .durationMS, .addedTo, .importing, .partialImport]
        let one: Set<MessageKey> = [.seconds, .searchResults, .oneSong, .manySongs, .durationS, .deleteDetails,
                                    .confirmRemove, .seekShortcut, .saveFailed, .imported, .locateFile, .cantPlay, .pointA, .eqDeleteDetail]
        let keys = Set(MessageKey.allCases.map(\.rawValue))
        for language in AppLanguage.allCases where language != .system {
            let code = language.rawValue
            let folder = resources.appendingPathComponent("\(code).lproj")
            func table(_ name: String) throws -> [String: String] {
                let data = try Data(contentsOf: folder.appendingPathComponent("\(name).strings"))
                guard let strings = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
                else { throw CheckError("Unreadable \(code)/\(name)") }
                return strings
            }
            let strings = try table("Localizable")
            let info = try table("InfoPlist")
            try check(Set(info.keys) == ["Audio File", "Music Folder", "Dodori Song Selection",
                                        "CFBundleName", "CFBundleDisplayName"], "document names \(code)")
            try check(Set(strings.keys) == keys, "\(code) translation keys: \(keys.symmetricDifference(strings.keys))")
            let messages = Messages(language, resources: resources)
            try check(info["CFBundleName"] == messages(.appName) && info["CFBundleDisplayName"] == messages(.appName),
                      "app name matches localized display name")
            for key in MessageKey.allCases {
                let template = messages(key)
                try check(template == strings[key.rawValue] && !template.isEmpty, "\(code)/\(key) translation lookup")
                let expected = two.contains(key) ? 2 : one.contains(key) ? 1 : 0
                let format = template.replacingOccurrences(of: "%1$@", with: "%@").replacingOccurrences(of: "%2$@", with: "%@")
                let parts = format.components(separatedBy: "%@")
                try check(parts.count == expected + 1 && !parts.joined().contains("%"), "\(code)/\(key) placeholders")
                if expected == 2 {
                    let result = messages(key, "firstToken", "secondToken")
                    try check(result.contains("firstToken") && result.contains("secondToken"), "\(code)/\(key) values")
                }
            }
        }
    }
}
