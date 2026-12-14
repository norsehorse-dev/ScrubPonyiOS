import Foundation

/// Drives in-app language switching that takes effect immediately, with no
/// relaunch and no trip to iOS Settings. It keeps the active `.lproj` bundle for
/// the chosen language; `L` reads its strings from here, and views that observe
/// this object re-render the instant the language changes.
/// A selectable language: a code (`nil` follows the system) and its native name.
struct LanguageOption: Identifiable {
    let code: String?
    let name: String
    var id: String { code ?? "system" }
}

final class LocalizationManager: ObservableObject {
    static let shared = LocalizationManager()

    /// The languages ScrubPony ships, shown wherever a picker appears. Native
    /// names stay untranslated on purpose. "System" is localized at use sites.
    static let options: [LanguageOption] = [
        LanguageOption(code: nil, name: "System"),
        LanguageOption(code: "en", name: "English"),
        LanguageOption(code: "de", name: "Deutsch"),
        LanguageOption(code: "es", name: "Español"),
        LanguageOption(code: "fr", name: "Français"),
        LanguageOption(code: "ja", name: "日本語"),
        LanguageOption(code: "pt-BR", name: "Português (Brasil)"),
        LanguageOption(code: "ru", name: "Русский"),
        LanguageOption(code: "zh-Hans", name: "简体中文")
    ]

    /// The selected language code, or `nil` to follow the system.
    @Published private(set) var language: String?

    private var bundle: Bundle = .main
    private let key = "app.language"

    private init() {
        apply(UserDefaults.standard.string(forKey: key), persist: false)
    }

    /// Switch language. Passing `nil` returns to the system language.
    func set(_ code: String?) {
        apply(code, persist: true)
    }

    private func apply(_ code: String?, persist: Bool) {
        language = code
        if let code,
           let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let langBundle = Bundle(path: path) {
            bundle = langBundle
        } else {
            bundle = .main
        }
        if persist {
            let defaults = UserDefaults.standard
            if let code {
                defaults.set(code, forKey: key)
                // Keep system-drawn UI (the add-only Photos prompt) aligned on
                // the next launch; the in-app UI already switched above.
                defaults.set([code], forKey: "AppleLanguages")
            } else {
                defaults.removeObject(forKey: key)
                defaults.removeObject(forKey: "AppleLanguages")
            }
        }
    }

    /// Look up a key in the active language, falling back to the base bundle if
    /// the active one somehow lacks it.
    func string(_ key: String) -> String {
        let value = bundle.localizedString(forKey: key, value: "\u{0}", table: nil)
        if value == "\u{0}" {
            return Bundle.main.localizedString(forKey: key, value: nil, table: nil)
        }
        return value
    }
}
