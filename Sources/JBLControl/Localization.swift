import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case polish = "pl"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .english: "English"
        case .polish: "Polski"
        }
    }

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: Pref.language) ?? "en") ?? .english
    }
}

/// Lightweight English / Polish localization. Keeps `Deep`, `Punchy`, EQ options, and `Firmware` in English.
enum L10n {
    static var isPolish: Bool { AppLanguage.current == .polish }

    static func t(_ en: String, _ pl: String) -> String { isPolish ? pl : en }

    static func bassMode(_ mode: String) -> String {
        switch mode {
        case "Off": t("Off", "Wył.")
        default: mode // Deep, Punchy stay in English
        }
    }

    static func batteryLabel(_ level: Int, charging: Bool) -> String {
        charging ? t("Battery \(level)%, charging", "Bateria \(level)%, ładowanie") : t("Battery \(level)%", "Bateria \(level)%")
    }

    static func batteryDetail(_ level: Int, charging: Bool) -> String {
        "\(level)%\(charging ? t(", charging", ", ładowanie") : "")"
    }
}
