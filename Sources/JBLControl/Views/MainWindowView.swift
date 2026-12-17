import AppKit
import JBLControlKit
import SwiftUI

/// The main window's content: nearby speakers, Settings and About in the sidebar; the selected page beside it.
struct MainWindowView: View {
    @Environment(MainNavigation.self) private var navigation
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
        } detail: {
            switch navigation.page {
            case .speakers: SpeakerPage()
            case .settings: SettingsPage()
            case .about: AboutPage()
            }
        }
        .id(language)
        // Below this the sidebar and the speaker no longer fit side by side.
        .frame(minWidth: 760, minHeight: 520)
        .tint(Theme.accent)
    }
}

// MARK: - Sidebar

private enum SidebarItem: Hashable {
    case speaker(UUID)
    case settings
    case about
}

/// One sidebar row: a nearby speaker, or the connected one.
private struct SidebarSpeaker: Identifiable {
    let id: UUID
    let name: String
    let model: SpeakerModel?
    /// The speaker found nearby, to connect to; nil for the connected one when it isn't advertising.
    let discovered: DiscoveredSpeaker?
}

private struct Sidebar: View {
    @Environment(SpeakerManager.self) private var speaker
    @Environment(MainNavigation.self) private var navigation
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        List(selection: selection) {
            Section(L10n.t("Speakers", "Głośniki")) {
                if rows.isEmpty {
                    Label(speaker.status == .bluetoothOff ? L10n.t("Bluetooth is off", "Bluetooth jest wyłączony") : L10n.t("Looking for speakers…", "Szukanie głośników…"),
                          systemImage: speaker.status == .bluetoothOff ? "bolt.horizontal.circle" : "dot.radiowaves.left.and.right")
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                }
                ForEach(rows) { row in
                    SpeakerRow(row: row, isActive: row.id == speaker.activeID)
                        .tag(SidebarItem.speaker(row.id))
                }
            }
            Section {
                Label(L10n.t("Settings", "Ustawienia"), systemImage: "gearshape").tag(SidebarItem.settings)
                Label(L10n.t("About", "O programie"), systemImage: "info.circle").tag(SidebarItem.about)
            }
        }
        .animation(.smooth, value: rows.map(\.id))
    }

    /// Every supported speaker nearby (SpeakerSwitcher in the panel), the active one first.
    private var rows: [SidebarSpeaker] {
        var list = speaker.switchable.map { SidebarSpeaker(id: $0.id, name: SpeakerLabel.name($0), model: $0.model, discovered: $0) }
        if let active = speaker.activeID, speaker.status == .connected, !list.contains(where: { $0.id == active }) {
            list.append(SidebarSpeaker(id: active, name: speaker.name ?? "", model: speaker.model, discovered: nil))
        }
        return list.filter { $0.id == speaker.activeID } + list.filter { $0.id != speaker.activeID }
    }

    /// Follows the page; on the speaker page, the speaker being controlled. Picking another speaker switches to it.
    private var selection: Binding<SidebarItem?> {
        Binding {
            switch navigation.page {
            case .settings: .settings
            case .about: .about
            case .speakers: speaker.activeID.map(SidebarItem.speaker)
            }
        } set: { item in
            switch item {
            case .settings: navigation.page = .settings
            case .about: navigation.page = .about
            case .speaker(let id):
                if id != speaker.activeID, let s = rows.first(where: { $0.id == id })?.discovered {
                    withAnimation(.smooth(duration: 0.3)) { speaker.choose(s) }
                }
                navigation.page = .speakers
            case nil: break
            }
        }
    }
}

private struct SpeakerRow: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    let row: SidebarSpeaker
    let isActive: Bool

    var body: some View {
        // A Label, so the icon takes the sidebar's tint and turns white on the selected row like Settings and About.
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .fontWeight(isActive ? .semibold : .regular)
                    .lineLimit(1)
                Text("\(row.model?.shortName ?? L10n.t("Unknown model", "Nieznany model")) · \(state)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } icon: {
            Image(systemName: SpeakerLabel.symbol(row.model?.formFactor))
                .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }
        .padding(.vertical, 3)
        .help(isActive ? "\(name) — \(state)" : L10n.t("Connect to \(name)", "Połącz z \(name)"))
        .accessibilityElement(children: .combine)
    }

    private var name: String {
        isActive ? speaker.name ?? row.name : row.name
    }

    private var state: String {
        guard isActive else { return L10n.t("Nearby", "W pobliżu") }
        guard speaker.status == .connected else { return L10n.t("Connecting…", "Łączenie…") }
        guard let battery = speaker.battery else { return L10n.t("Connected", "Połączono") }
        return "\(L10n.t("Connected", "Połączono")) · \(L10n.batteryDetail(battery, charging: speaker.isCharging))"
    }
}

// MARK: - Speaker

/// The connected speaker in full: what the panel shows, larger, plus its details and actions.
private struct SpeakerPage: View {
    @Environment(SpeakerManager.self) private var speaker

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SpeakerControls(showsSwitcher: false, artworkSize: 150)
                if speaker.status == .connected {
                    DetailsSection()
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.smooth(duration: 0.3), value: speaker.status == .connected)
        }
        .background(alignment: .top) { ambientGlow }
        .navigationTitle(speaker.status == .connected ? speaker.name ?? AppInfo.name : AppInfo.name)
    }

    /// The panel's sunset wash, so the glass has something to refract here too.
    private var ambientGlow: some View {
        LinearGradient(colors: [Theme.start.opacity(0.22), Theme.end.opacity(0.08), .clear],
                       startPoint: .topLeading, endPoint: .bottom)
            .frame(height: 360)
            .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            .blur(radius: 40)
            .ignoresSafeArea()
    }
}

/// Everything the speaker reports, plus the actions the panel keeps in its ••• menu.
private struct DetailsSection: View {
    @Environment(SpeakerManager.self) private var speaker
    @Environment(KeepAwake.self) private var keepAwake
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    @State private var copied = false

    var body: some View {
        @Bindable var keepAwake = keepAwake
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("Details", "Szczegóły"))
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                ForEach(facts, id: \.label) { fact in
                    GridRow {
                        Text(fact.label)
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.leading)
                        Text(fact.value)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .adaptiveGlass(.regular, in: .rect(cornerRadius: 18))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Keep speaker awake", "Nie usypiaj głośnika"))
                    Text(awakeDetail)
                        .font(.caption)
                        .foregroundStyle(keepAwake.state == .waitingForOutput ? .orange : .secondary)
                }
                Spacer()
                Toggle(L10n.t("Keep speaker awake", "Nie usypiaj głośnika"), isOn: $keepAwake.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            .padding(16)
            .adaptiveGlass(.regular, in: .rect(cornerRadius: 18))

            HStack(spacing: 8) {
                Button(L10n.t("Refresh", "Odśwież"), systemImage: "arrow.clockwise") { speaker.refresh() }
                Button(copied ? L10n.t("Copied", "Skopiowano") : L10n.t("Copy Diagnostics", "Kopiuj diagnostykę"), systemImage: copied ? "checkmark" : "stethoscope") {
                    Task {
                        await Diagnostics.copyReport(speaker)
                        copied = true
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                }
                Button(L10n.t("Report an Issue", "Zgłoś problem"), systemImage: "exclamationmark.bubble") {
                    NSWorkspace.shared.open(AppInfo.issuesURL)
                }
            }
            .adaptiveGlassButtonStyle()
            .tint(nil)
            .padding(.top, 2)
        }
    }

    private var facts: [(label: String, value: String)] {
        let model = speaker.model
        let rows: [(String, String?)] = [
            (L10n.t("Name", "Nazwa"), speaker.name),
            (L10n.t("Model", "Model"), model?.name ?? speaker.productID.map { String(format: L10n.t("Unknown (%04X)", "Nieznany (%04X)"), $0) }),
            (L10n.t("Color", "Kolor"), model.flatMap { m in speaker.colorCode.map { m.color($0).name } }),
            (L10n.t("Battery", "Bateria"), speaker.battery.map { L10n.batteryDetail($0, charging: speaker.isCharging) }),
            ("Bass Boost", speaker.bassBoost.map { L10n.bassMode($0.name) }),
            ("Firmware", speaker.firmware),
            (L10n.t("Product ID", "ID produktu"), speaker.productID.map { String(format: "%04X", $0) }),
            // Only worth a line when there's a caveat.
            (L10n.t("Support", "Obsługa"), {
                switch model?.support {
                case .beta: L10n.t("Beta: reading works; EQ changes untested", "Beta: odczyt działa; zapis EQ nieprzetestowany")
                case .experimental: L10n.t("Experimental: please send a diagnostics report", "Eksperymentalny: prześlij raport diagnostyczny")
                case .unsupported: L10n.t("Unsupported over Bluetooth LE", "Nieobsługiwany przez Bluetooth LE")
                default: nil
                }
            }()),
        ]
        return rows.compactMap { label, value in value.map { (label, $0) } }
    }

    private var awakeDetail: String {
        switch keepAwake.state {
        case .active: L10n.t("Keeping the speaker awake.", "Zapobieganie uśpieniu głośnika aktywne.")
        case .waitingForOutput: L10n.t("Waiting: choose this speaker as your Mac's sound output (Control Center → Sound).",
                                       "Oczekiwanie: wybierz ten głośnik jako wyjście dźwięku Maca (Centrum sterowania → Dźwięk).")
        case .off: L10n.t("Stops the speaker's auto power-off while it's your Mac's sound output.",
                          "Zapobiega automatycznemu wyłączaniu głośnika, gdy jest wyjściem dźwięku Maca.")
        }
    }
}

// MARK: - Settings and About

/// The Settings window's sections, on one page.
private struct SettingsPage: View {
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                section(L10n.t("Speaker", "Głośnik")) { SpeakerSettings() }
                section(L10n.t("General", "Ogólne")) { GeneralSettings() }
                section(L10n.t("Updates", "Aktualizacje")) { UpdateSettings() }
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(L10n.t("Settings", "Ustawienia"))
    }

    private func section<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 20)
                .padding(.top, 12)
            content()
                // One continuous page rather than a band of background behind each form.
                .scrollContentBackground(.hidden)
        }
    }
}

private struct AboutPage: View {
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        ScrollView {
            AboutSettings()
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
        }
        .navigationTitle(L10n.t("About", "O programie"))
    }
}
