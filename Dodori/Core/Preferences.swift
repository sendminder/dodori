import Foundation

struct Preferences: Equatable {
    enum Skip: Int, CaseIterable {
        case three = 3, five = 5, ten = 10, fifteen = 15, thirty = 30
    }

    var language: AppLanguage = .system
    var rememberPosition = true
    var playOnFirstImport = true
    var skip: Skip = .five

    private enum Key {
        static let language = "displayLanguage"
        static let resume = "rememberPosition"
        static let autoPlay = "playOnFirstImport"
        static let skip = "skipSeconds"
    }

    init(defaults: UserDefaults? = nil, upgrading: Bool = false) {
        guard let defaults else { return }
        if let code = defaults.string(forKey: Key.language) {
            language = AppLanguage(rawValue: code) ?? .system
        } else {
            // Version 1.0 used Korean exclusively. Do this migration only once.
            language = upgrading ? .korean : .system
            defaults.set(language.rawValue, forKey: Key.language)
        }
        rememberPosition = defaults.object(forKey: Key.resume) as? Bool ?? true
        playOnFirstImport = defaults.object(forKey: Key.autoPlay) as? Bool ?? true
        skip = Skip(rawValue: defaults.integer(forKey: Key.skip)) ?? .five
    }

    func save(to defaults: UserDefaults?) {
        defaults?.set(language.rawValue, forKey: Key.language)
        defaults?.set(rememberPosition, forKey: Key.resume)
        defaults?.set(playOnFirstImport, forKey: Key.autoPlay)
        defaults?.set(skip.rawValue, forKey: Key.skip)
    }
}
