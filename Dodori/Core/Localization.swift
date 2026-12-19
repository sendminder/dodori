import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case korean = "ko"
    case english = "en"
    case japanese = "ja"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case german = "de"
    case spanish = "es"
    case french = "fr"
    case portuguese = "pt-BR"

    var id: String { rawValue }

    /// Keep each option readable even if Dodori is currently in an unfamiliar language.
    var nativeName: String {
        switch self {
        case .system: "macOS"
        case .korean: "한국어"
        case .english: "English"
        case .japanese: "日本語"
        case .simplifiedChinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        case .german: "Deutsch"
        case .spanish: "Español"
        case .french: "Français"
        case .portuguese: "Português (Brasil)"
        }
    }

    static func preferred(in identifiers: [String] = Locale.preferredLanguages) -> Self {
        for id in identifiers {
            let language = Locale.Language(identifier: id)
            switch language.languageCode?.identifier {
            case "zh":
                return language.script?.identifier == "Hant" ? .traditionalChinese : .simplifiedChinese
            case "pt": return .portuguese
            case let code?:
                if let supported = Self(rawValue: code), supported != .system { return supported }
            default: break
            }
        }
        return .english
    }
}

/// The same language bundle drives native panels, SwiftUI, menu commands and media metadata.
/// No system or process-wide language defaults are modified.
struct Messages {
    let language: AppLanguage
    let locale: Locale
    private let bundle: Bundle
    private let fallback: Bundle

    init(_ selection: AppLanguage, resources: URL? = Bundle.main.resourceURL) {
        let language = selection == .system ? AppLanguage.preferred() : selection
        self.language = language
        locale = Locale(identifier: language.rawValue)
        func resourcesFor(_ choice: AppLanguage) -> Bundle? {
            guard let url = resources?.appendingPathComponent(choice.rawValue + ".lproj") else { return nil }
            return Bundle(url: url)
        }
        fallback = resourcesFor(.english) ?? .main
        bundle = resourcesFor(language) ?? fallback
    }

    func callAsFunction(_ key: MessageKey, _ arguments: String...) -> String {
        let value = bundle.localizedString(forKey: key.rawValue, value: nil, table: nil)
        let format = value == key.rawValue
            ? fallback.localizedString(forKey: key.rawValue, value: nil, table: nil) : value
        guard !arguments.isEmpty else { return format }
        return String(format: format, locale: locale, arguments: arguments)
    }

    func songs(_ count: Int) -> String {
        let singular = count == 1 || (count == 0 && (language == .french || language == .portuguese))
        return self(singular ? .oneSong : .manySongs, count.formatted(.number.locale(locale)))
    }

    func duration(_ value: Double) -> String {
        let seconds = Int(value.rounded())
        if seconds >= 3600 { return self(.durationHM, String(seconds / 3600), String(seconds / 60 % 60)) }
        if seconds >= 60 { return self(.durationMS, String(seconds / 60), String(seconds % 60)) }
        return self(.durationS, String(seconds))
    }

    func preciseTime(_ seconds: Double) -> String {
        TimeLabel.precise(seconds).replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }

    func artist(of song: Song) -> String { song.artist.nilIfEmpty ?? self(.unknownArtist) }

    func name(of collection: CollectionID, in library: Library) -> String {
        switch collection {
        case .library: self(.allMusic)
        case .favorites: self(.favorites)
        case .playlist(let id): library.playlist(id)?.name ?? self(.playlists)
        }
    }
}

extension Messages {
    func gain(_ level: Float) -> String {
        if level == 0 { return "0" }
        let value = abs(level).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        return (level > 0 ? "+" : "−") + value
    }

    func frequency(_ hertz: Int) -> String {
        guard hertz >= 1000 else { return String(hertz) }
        return (Double(hertz) / 1000).formatted(.number.precision(.fractionLength(0...2)).locale(locale)) + "k"
    }
}
