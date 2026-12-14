// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

enum AppLanguage: String, CaseIterable {
    case system
    case english = "en"
    case french = "fr"

    static let key = "displayLanguage"
    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system
    }

    var code: String {
        switch self {
        case .system: return Bundle.main.preferredLocalizations.first == "fr" ? "fr" : "en"
        case .english, .french: return rawValue
        }
    }

    var title: String {
        switch self {
        case .system: return localized("Use macOS language")
        case .english: return "English"
        case .french: return "Français"
        }
    }

    private static let translations: [String: Bundle] = {
        var result = [String: Bundle]()
        for language in [Self.english, Self.french] {
            if let path = Bundle.main.url(forResource: language.rawValue, withExtension: "lproj") {
                result[language.rawValue] = Bundle(url: path)
            }
        }
        return result
    }()

    var resources: Bundle { Self.translations[code] ?? .main }
}

func localized(_ key: String.LocalizationValue) -> String {
    let language = AppLanguage.current
    return String(localized: key, bundle: language.resources, locale: Locale(identifier: language.code))
}
