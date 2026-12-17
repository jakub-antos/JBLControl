import Foundation
import UserNotifications

/// UserDefaults keys for the Settings window.
enum Pref {
    static let autoConnect = "autoConnect"
    static let showBatteryInMenuBar = "showBatteryInMenuBar"
    static let menuBarBatteryFontSize = "menuBarBatteryFontSize"
    static let showMuteInMenuBar = "showMuteInMenuBar"
    static let menuBarIconStyle = "menuBarIconStyle"
    static let menuBarNormalColor = "menuBarNormalColor"
    static let menuBarAwakeColor = "menuBarAwakeColor"
    static let menuBarNormalCustomHex = "menuBarNormalCustomHex"
    static let menuBarAwakeCustomHex = "menuBarAwakeCustomHex"
    static let lowBatteryAlert = "lowBatteryAlert"
    static let autoCheckUpdates = "autoCheckUpdates"
    static let allowExperimentalWrites = "allowExperimentalWrites"
    static let keepAwake = "keepAwake"
    static let language = "language"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            autoConnect: true,
            showBatteryInMenuBar: false,
            menuBarBatteryFontSize: 12.0,
            showMuteInMenuBar: true,
            menuBarIconStyle: "boombox",
            menuBarNormalColor: "white",
            menuBarAwakeColor: "orange",
            menuBarNormalCustomHex: "#FFFFFF",
            menuBarAwakeCustomHex: "#FF9429",
            lowBatteryAlert: true,
            autoCheckUpdates: true,
            allowExperimentalWrites: false,
            keepAwake: true,
            language: "en",
        ])
    }
}

enum Notifier {
    static let lowBatteryThreshold = 20

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func lowBattery(speaker: String, level: Int) {
        Task {
            guard await requestAuthorization() else { return }
            let content = UNMutableNotificationContent()
            content.title = L10n.t("\(speaker) battery low", "\(speaker): niski poziom baterii")
            content.body = L10n.t("\(level)% left. Time to plug it in.", "Pozostało \(level)%. Podłącz ładowarkę.")
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "lowBattery", content: content, trigger: nil))
        }
    }
}
