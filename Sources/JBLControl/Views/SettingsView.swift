import AppKit
import JBLControlKit
import SwiftUI

// MARK: - General

struct GeneralSettings: View {
    @State private var loginItem = LoginItem()
    @AppStorage(Pref.showBatteryInMenuBar) private var showBattery = false
    @AppStorage(Pref.menuBarBatteryFontSize) private var batteryFontSize = 12.0
    @AppStorage(Pref.showMuteInMenuBar) private var showMute = true
    @AppStorage(Pref.menuBarIconStyle) private var iconStyle = MenuBarIconStyle.boombox.rawValue
    @AppStorage(Pref.menuBarNormalColor) private var normalColor = MenuBarIconColor.white.rawValue
    @AppStorage(Pref.menuBarAwakeColor) private var awakeColor = MenuBarIconColor.orange.rawValue
    @AppStorage(Pref.menuBarNormalCustomHex) private var normalCustomHex = "#FFFFFF"
    @AppStorage(Pref.menuBarAwakeCustomHex) private var awakeCustomHex = "#FF9429"
    @AppStorage(Pref.lowBatteryAlert) private var lowBatteryAlert = true
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) })) {
                    Text(L10n.t("Launch at login", "Uruchamiaj przy starcie"))
                    Text(L10n.t("Start JBLControl in the menu bar when you log in to your Mac.",
                                "Uruchamiaj JBLControl w pasku menu po zalogowaniu na Macu."))
                }
                if loginItem.needsApproval {
                    LabeledContent(L10n.t("Waiting for your approval in Login Items.", "Oczekiwanie na zatwierdzenie w Elementach logowania.")) {
                        Button(L10n.t("Open Login Items", "Otwórz Elementy logowania")) {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                        }
                    }
                    .font(.caption)
                }
                if let error = loginItem.error {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Picker(L10n.t("Language", "Język"), selection: $language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang.rawValue)
                    }
                }
            }
            Section(L10n.t("Menu bar", "Pasek menu")) {
                Picker(L10n.t("Menu bar icon", "Ikona w pasku menu"), selection: $iconStyle) {
                    ForEach(MenuBarIconStyle.allCases) { style in
                        Text(style.label).tag(style.rawValue)
                    }
                }
                Toggle(isOn: $showBattery) {
                    Text(L10n.t("Show battery percentage", "Pokaż procent baterii"))
                    Text(L10n.t("Next to the speaker icon while connected.", "Obok ikony głośnika po połączeniu."))
                }
                if showBattery {
                    Picker(L10n.t("Battery text size", "Rozmiar tekstu baterii"), selection: $batteryFontSize) {
                        Text(L10n.t("Default", "Domyślny")).tag(0.0)
                        ForEach([9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0], id: \.self) { size in
                            Text("\(Int(size)) pt").tag(size)
                        }
                    }
                }
                Toggle(isOn: $showMute) {
                    Text(L10n.t("Show mute icon", "Pokazuj ikonę wyciszenia"))
                    Text(L10n.t("Show a muted speaker icon when volume is muted.", "Pokaż ikonę wyciszonego głośnika po wyciszeniu."))
                }
                Picker(L10n.t("Speaker icon color", "Kolor ikony głośnika"), selection: $normalColor) {
                    ForEach(MenuBarIconColor.allCases) { c in
                        Text(c.label).tag(c.rawValue)
                    }
                }
                if normalColor == MenuBarIconColor.custom.rawValue {
                    ColorPicker(L10n.t("Custom color", "Własny kolor"), selection: Binding(
                        get: { Color(hexString: normalCustomHex) },
                        set: { normalCustomHex = $0.hexString }
                    ), supportsOpacity: false)
                }
                Picker(L10n.t("Keep Awake icon color", "Kolor ikony (Zawsze włączony)"), selection: $awakeColor) {
                    ForEach(MenuBarIconColor.allCases) { c in
                        Text(c.label).tag(c.rawValue)
                    }
                }
                if awakeColor == MenuBarIconColor.custom.rawValue {
                    ColorPicker(L10n.t("Custom Keep Awake color", "Własny kolor (Zawsze włączony)"), selection: Binding(
                        get: { Color(hexString: awakeCustomHex) },
                        set: { awakeCustomHex = $0.hexString }
                    ), supportsOpacity: false)
                }
            }
            Section(L10n.t("Notifications", "Powiadomienia")) {
                Toggle(isOn: $lowBatteryAlert) {
                    Text(L10n.t("Low battery alert", "Alert niskiego poziomu baterii"))
                    Text(L10n.t("Notify when the speaker drops to \(Notifier.lowBatteryThreshold)%.",
                                "Powiadamiaj, gdy bateria spadnie do \(Notifier.lowBatteryThreshold)%."))
                }
                .onChange(of: lowBatteryAlert) { _, on in
                    if on { Task { _ = await Notifier.requestAuthorization() } }
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { loginItem.refresh() }
    }
}

// MARK: - Speaker

struct SpeakerSettings: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.autoConnect) private var autoConnect = true
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    @State private var confirmForget = false

    var body: some View {
        @Bindable var speaker = speaker
        Form {
            Section {
                SpeakerCard()
            }
            if speaker.status == .connected, speaker.model?.hasBassBoost == true {
                BassBoostLightSection()
            }
            KeepAwakeSection()
            Section(L10n.t("Connection", "Połączenie")) {
                Toggle(isOn: $autoConnect) {
                    Text(L10n.t("Connect automatically", "Łącz automatycznie"))
                    Text(autoConnect
                         ? L10n.t("Reconnects to your speaker whenever it's nearby.", "Ponownie łączy z głośnikiem, gdy jest w pobliżu.")
                         : L10n.t("Pick a speaker in the panel to connect.", "Wybierz głośnik w panelu, aby połączyć."))
                }
                LabeledContent {
                    Button(L10n.t("Forget…", "Zapomnij…"), role: .destructive) { confirmForget = true }
                        .disabled(speaker.activeID == nil)
                } label: {
                    Text(L10n.t("Forget this speaker", "Zapomnij ten głośnik"))
                    Text(L10n.t("Disconnect and stop reconnecting to it.", "Rozłącz i przestań automatycznie łączyć."))
                }
            }
            Section {
                Toggle(isOn: $speaker.allowExperimentalWrites) {
                    Text(L10n.t("Allow experimental EQ", "Zezwól na eksperymentalny EQ"))
                    Text(L10n.t("Lets EQ changes through on models not yet confirmed on real hardware.",
                                "Pozwala zmieniać EQ na modelach jeszcze niepotwierdzonych sprzętowo."))
                }
            } header: {
                Text("Equalizer")
            } footer: {
                if let model = speaker.model, model.support != .verified {
                    Text(L10n.t("\(model.name) is \(model.support.label.lowercased()). A device report helps get it verified.",
                                "\(model.name) ma status \(model.support.label.lowercased()). Raport diagnostyczny pomoże w weryfikacji."))
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog(L10n.t("Forget \(speaker.name ?? "this speaker")?", "Zapomnieć \(speaker.name ?? "ten głośnik")?"),
                            isPresented: $confirmForget) {
            Button(L10n.t("Forget Speaker", "Zapomnij głośnik"), role: .destructive) { speaker.forgetSpeaker() }
        } message: {
            Text(L10n.t("JBLControl will disconnect and won't reconnect to it automatically.",
                        "JBLControl rozłączy się i nie będzie łączyć się automatycznie."))
        }
    }
}

private struct KeepAwakeSection: View {
    @Environment(KeepAwake.self) private var keepAwake
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        @Bindable var keepAwake = keepAwake
        Section {
            Toggle(isOn: $keepAwake.isEnabled) {
                Text(L10n.t("Keep speaker awake", "Nie usypiaj głośnika"))
                Text(L10n.t("Stops auto power-off by playing a brief, inaudible tone every \(Int(KeepAwake.pingInterval / 60)) minutes while nothing is playing.",
                            "Zapobiega auto-wyłączaniu, odtwarzając krótki niesłyszalny ton co \(Int(KeepAwake.pingInterval / 60)) min w ciszy."))
            }
            if keepAwake.state == .waitingForOutput {
                Label(L10n.t("Choose this speaker as your Mac's sound output (Control Center → Sound) for this to work.",
                             "Wybierz ten głośnik jako wyjście dźwięku Maca (Centrum sterowania → Dźwięk), aby to działało."),
                      systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text(L10n.t("Auto power-off", "Automatyczne wyłączanie"))
        } footer: {
            Text(L10n.t("Works with any JBL speaker while your Mac is playing to it, not when a phone is the source. "
                        + "The speaker stays on and keeps using battery until you turn this off.",
                        "Działa z każdym głośnikiem JBL, gdy źródłem dźwięku jest Mac (nie telefon). "
                        + "Głośnik pozostaje włączony i zużywa baterię, dopóki nie wyłączysz tej opcji."))
        }
    }
}

private struct SpeakerCard: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        HStack(spacing: 14) {
            SpeakerArtwork(model: speaker.model, colorCode: speaker.colorCode)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(speaker.name ?? speaker.model?.name ?? L10n.t("No speaker connected", "Brak połączonego głośnika"))
                        .font(.headline)
                    if let model = speaker.model, model.support != .verified {
                        SupportBadge(level: model.support)
                    }
                }
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    private var details: String {
        guard speaker.status == .connected else {
            return speaker.activeID == nil
                ? L10n.t("Turn a JBL speaker on nearby.", "Włącz głośnik JBL w pobliżu.")
                : L10n.t("Connecting…", "Łączenie…")
        }
        var parts = [speaker.model?.name ?? L10n.t("Unknown model", "Nieznany model")]
        if let battery = speaker.battery { parts.append("\(L10n.t("Battery", "Bateria")) \(L10n.batteryDetail(battery, charging: speaker.isCharging))") }
        if let firmware = speaker.firmware { parts.append("Firmware \(firmware)") }
        return parts.joined(separator: " · ")
    }
}

private struct BassBoostLightSection: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        Section("Bass Boost Light") {
            Toggle(isOn: Binding(
                get: { speaker.bassBoostLight ?? true },
                set: { speaker.setBassBoostLight($0) }
            )) {
                Text("Bass Boost Light")
                Text(L10n.t("Turn the speaker's Bass Boost LED backlight on or off.",
                            "Włącza lub wyłącza podświetlenie LED przy Bass Boost na głośniku."))
            }
            .disabled(!speaker.canWrite || speaker.bassBoostLight == nil)
        }
    }
}

// MARK: - Updates

struct UpdateSettings: View {
    @State private var updates = UpdateChecker.shared
    @AppStorage(Pref.autoCheckUpdates) private var autoCheck = true
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Button(L10n.t("Check Now", "Sprawdź teraz")) { Task { await updates.check(userInitiated: true) } }
                        .disabled(updates.state == .checking)
                } label: {
                    Text("\(AppInfo.name) \(AppInfo.version)")
                    Text(status)
                }
                if case .available(_, let url) = updates.state {
                    Link(L10n.t("Download from GitHub", "Pobierz z GitHuba"), destination: url)
                }
            }
            Section {
                Toggle(isOn: $autoCheck) {
                    Text(L10n.t("Check for updates automatically", "Sprawdzaj aktualizacje automatycznie"))
                    Text(L10n.t("Once a day, from GitHub Releases.", "Raz dziennie z GitHub Releases."))
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var status: String {
        switch updates.state {
        case .idle: L10n.t("Updates are published on GitHub.", "Aktualizacje są publikowane na GitHubie.")
        case .checking: L10n.t("Checking…", "Sprawdzanie…")
        case .upToDate: L10n.t("You're on the latest version.", "Masz najnowszą wersję.")
        case .available(let version, _): L10n.t("Version \(version) is available.", "Dostępna jest wersja \(version).")
        case .failed: L10n.t("Couldn't reach GitHub.", "Nie udało się połączyć z GitHubem.")
        }
    }
}

// MARK: - About

struct AboutSettings: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    @State private var copied = false

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Image(nsImage: AppInfo.iconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 96, height: 96)
                Text(AppInfo.name)
                    .font(.title2.weight(.semibold))
                Text(L10n.t("Version \(AppInfo.displayVersion)", "Wersja \(AppInfo.displayVersion)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(AppInfo.tagline)
                    .font(.callout)
            }

            HStack(spacing: 10) {
                Link(destination: AppInfo.repositoryURL) {
                    Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Link(destination: AppInfo.issuesURL) {
                    Label(L10n.t("Report an Issue", "Zgłoś problem"), systemImage: "exclamationmark.bubble")
                }
                Button {
                    Task {
                        await Diagnostics.copyReport(speaker)
                        copied = true
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                } label: {
                    Label(copied ? L10n.t("Copied", "Skopiowano") : L10n.t("Copy Diagnostics", "Kopiuj diagnostykę"),
                          systemImage: copied ? "checkmark" : "stethoscope")
                }
            }
            .adaptiveGlassButtonStyle()
            .tint(nil)
            .controlSize(.regular)

            VStack(spacing: 4) {
                markdownText(L10n.t(
                    "Built on protocol research by [openjbl](https://github.com/NiceDayZc/openjbl) and [jbl-charge5](https://github.com/hudsonbrendon/jbl-charge5).",
                    "Oparte na analizie protokołu przez [openjbl](https://github.com/NiceDayZc/openjbl) oraz [jbl-charge5](https://github.com/hudsonbrendon/jbl-charge5)."))
                Text(L10n.t("Unofficial. Not affiliated with or endorsed by JBL or Harman International.",
                            "Aplikacja nieoficjalna. Nie jest powiązana z JBL ani Harman International."))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }

    private func markdownText(_ source: String) -> Text {
        if let attributed = try? AttributedString(markdown: source) {
            return Text(attributed)
        }
        return Text(source)
    }
}
