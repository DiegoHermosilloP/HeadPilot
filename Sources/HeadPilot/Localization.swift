import Foundation

/// Translated text for `key` (the English wording), from Resources/Localization/<language>.lproj.
/// Falls back to the English key when there's no translation.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Languages HeadPilot ships translations for, with their own names.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, es, pt, fr, de, ja, zhHans = "zh-Hans"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: return L("Same as macOS")
        case .en: return "English"
        case .es: return "Español"
        case .pt: return "Português"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .ja: return "日本語"
        case .zhHans: return "简体中文"
        }
    }

    /// The language HeadPilot is set to (stored as this app's AppleLanguages preference).
    static var current: AppLanguage {
        guard let stored = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String],
              let first = stored.first else { return .system }
        return AppLanguage(rawValue: first) ?? .system
    }

    /// Takes effect the next time HeadPilot starts.
    func apply() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        }
    }
}
