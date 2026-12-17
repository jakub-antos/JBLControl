import AppKit
import JBLControlKit
import SwiftUI

/// The menu bar panel: the speaker, plus a footer to open the main window and the ••• menu.
struct PanelView: View {
    @Environment(SpeakerManager.self) private var speaker
    @Environment(KeepAwake.self) private var keepAwake
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    /// Opens the main window on a page (and closes the panel).
    var openWindow: (MainWindowController.Page) -> Void = { _ in }
    @State private var toast: String?

    var body: some View {
        VStack(spacing: 14) {
            SpeakerControls()
            FooterView(toast: $toast, openWindow: openWindow)
        }
        .padding(16)
        .frame(width: 360)
        // A fixed (ideal) height lets the menu bar window shrink back when the equalizer
        // hides; without it the window keeps its larger size and shows blank space.
        .fixedSize(horizontal: false, vertical: true)
        .background(alignment: .top) { ambientGlow }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .adaptiveGlass(.regular, in: .capsule)
                    .padding(.bottom, 56)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .animation(.smooth, value: toast)
        .animation(.smooth, value: keepAwake.state)
        .tint(Theme.accent)
        .id(language)

    }

    /// Soft sunset wash behind the glass, so the glass has something to refract.
    private var ambientGlow: some View {
        LinearGradient(
            colors: [Theme.start.opacity(0.38), Theme.end.opacity(0.16), .clear],
            startPoint: .topLeading, endPoint: .bottom
        )
        .blur(radius: 30)
        .ignoresSafeArea()
    }
}

/// The speaker itself: what's connected (or what's being looked for), its presets and equalizer.
/// Shared by the menu bar panel and the main window.
struct SpeakerControls: View {
    @Environment(SpeakerManager.self) private var speaker
    @Environment(SpeakerVolume.self) private var volume
    /// Speaker chips to switch between nearby speakers; the main window lists them in its sidebar instead.
    var showsSwitcher = true
    var artworkSize: CGFloat = 104

    private var connected: Bool { speaker.status == .connected }
    private var ready: Bool { connected && speaker.eq != nil }
    /// While connected, offer switching only when there's another speaker to switch to.
    private var showSwitcher: Bool { showsSwitcher && connected && speaker.switchable.count > 1 }

    var body: some View {
        VStack(spacing: 14) {
            if !connected {
                // Compact: no details of a previous speaker, since a different one may connect.
                SearchingView(showsNearby: showsSwitcher)
                    .transition(.opacity)
            } else {
                if showSwitcher {
                    SpeakerSwitcher()
                        .transition(.opacity)
                }
                HeaderView(artworkSize: artworkSize)
                if volume.device != nil {
                    VolumeRow(volume: volume)
                        .transition(.opacity)
                }
                if speaker.model?.hasBassBoost == true {
                    BassBoostRow()
                        .transition(.opacity)
                }
            }
            if connected, let model = speaker.model, model.hasEQ {
                if model.pickerPresets.count > 1 {
                    PresetPicker().disabled(!ready || !speaker.canWrite)
                }
                // Presets are fixed tunings; the equalizer only appears for Custom, so the panel
                // stays compact otherwise. Models without presets always show it.
                if speaker.isCustomActive || model.pickerPresets.count <= 1 {
                    EqualizerView()
                        .disabled(!ready)
                        .transition(.opacity)
                }
            } else if speaker.status == .connected {
                NoEQNotice()
            }
        }
        .animation(.smooth, value: showSwitcher)
        .animation(.smooth(duration: 0.3), value: connected)
        .animation(.smooth(duration: 0.3), value: speaker.isCustomActive)
        .animation(.smooth, value: volume.device != nil)
        // Volume also changes from the keyboard and Control Center, so keep it current while shown.
        .task(id: speaker.name) {
            while !Task.isCancelled {
                volume.refresh(speakerName: speaker.name)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

struct NoEQNotice: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "questionmark.circle")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(speaker.model == nil
                 ? L10n.t("This speaker isn't in the catalog yet.", "Tego głośnika nie ma jeszcze w katalogu.")
                 : L10n.t("JBL's app has no EQ for this model.", "Aplikacja JBL nie ma EQ dla tego modelu."))
                .font(.callout.weight(.medium))
            Text(L10n.t("Copy Diagnostics from the ••• menu and open an issue to help add support.",
                        "Skopiuj diagnostykę z menu ••• i zgłoś problem, aby pomóc dodać obsługę."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .adaptiveGlass(.regular, in: .rect(cornerRadius: 22))
    }
}

struct FooterView: View {
    @Environment(SpeakerManager.self) private var speaker
    @Environment(KeepAwake.self) private var keepAwake
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    @Binding var toast: String?
    let openWindow: (MainWindowController.Page) -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let firmware = speaker.firmware {
                Label("Firmware \(firmware)", systemImage: "cpu")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                openWindow(.speakers)
            } label: {
                Label(L10n.t("Open \(AppInfo.name)", "Otwórz \(AppInfo.name)"), systemImage: "macwindow")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .adaptiveGlass(.interactive, in: .capsule)
            .focusEffectDisabled()
            .help(L10n.t("Open the \(AppInfo.name) window for all speakers, settings and more",
                         "Otwórz okno \(AppInfo.name) z listą głośników, ustawieniami i dodatkami"))
            // A SwiftUI Menu under a glass effect doesn't open inside a MenuBarExtra panel,
            // so this pops a plain NSMenu at the pointer instead.
            Button {
                MoreMenu.show(speaker, keepAwake: keepAwake, open: openWindow) { message in
                    toast = message
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        toast = nil
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .adaptiveGlass(.interactive, in: .circle)
            // It's the first focusable control; without this, macOS 14–15 draws a focus ring around it.
            .focusEffectDisabled()
            .help(L10n.t("More", "Więcej"))
        }
    }
}

@MainActor
enum MoreMenu {
    static func show(_ speaker: SpeakerManager, keepAwake: KeepAwake,
                     open: @escaping (MainWindowController.Page) -> Void, toast: @escaping (String) -> Void) {
        let menu = NSMenu()
        menu.addItem(ActionItem(L10n.t("Open \(AppInfo.name) Window", "Otwórz okno \(AppInfo.name)"), symbol: "macwindow") { open(.speakers) })
        menu.addItem(.separator())
        let awake = ActionItem(L10n.t("Keep Speaker Awake", "Nie usypiaj głośnika"), symbol: "cup.and.saucer") { keepAwake.isEnabled.toggle() }
        awake.state = keepAwake.isEnabled ? .on : .off
        awake.toolTip = L10n.t("Stops the speaker's auto power-off while it's your Mac's sound output.",
                               "Zapobiega automatycznemu wyłączaniu głośnika, gdy jest wyjściem dźwięku Maca.")
        menu.addItem(awake)
        let showBattery = ActionItem(L10n.t("Show Battery in Menu Bar", "Pokaż baterię na pasku menu"), symbol: "battery.100") {
            let current = UserDefaults.standard.bool(forKey: Pref.showBatteryInMenuBar)
            UserDefaults.standard.set(!current, forKey: Pref.showBatteryInMenuBar)
        }
        showBattery.state = UserDefaults.standard.bool(forKey: Pref.showBatteryInMenuBar) ? .on : .off
        menu.addItem(showBattery)
        let showMute = ActionItem(L10n.t("Show Mute Icon in Menu Bar", "Pokaż ikonę wyciszenia na pasku menu"), symbol: "speaker.slash.fill") {
            let current = UserDefaults.standard.bool(forKey: Pref.showMuteInMenuBar)
            UserDefaults.standard.set(!current, forKey: Pref.showMuteInMenuBar)
        }
        showMute.state = UserDefaults.standard.bool(forKey: Pref.showMuteInMenuBar) ? .on : .off
        menu.addItem(showMute)
        menu.addItem(.separator())
        menu.addItem(ActionItem(L10n.t("Settings…", "Ustawienia…"), symbol: "gearshape", key: ",") { open(.settings) })

        menu.addItem(.separator())
        menu.addItem(ActionItem(L10n.t("Copy Diagnostics", "Kopiuj diagnostykę"), symbol: "stethoscope") {
            Task {
                await Diagnostics.copyReport(speaker)
                toast(L10n.t("Diagnostics copied", "Skopiowano diagnostykę"))
            }
        })
        menu.addItem(ActionItem(L10n.t("Report an Issue…", "Zgłoś problem…"), symbol: "exclamationmark.bubble") {
            NSWorkspace.shared.open(AppInfo.issuesURL)
        })

        menu.addItem(.separator())
        menu.addItem(ActionItem(L10n.t("About \(AppInfo.name)", "O programie \(AppInfo.name)"), symbol: "info.circle") { open(.about) })
        menu.addItem(ActionItem(L10n.t("Quit \(AppInfo.name)", "Zakończ \(AppInfo.name)"), symbol: "power", key: "q") { NSApp.terminate(nil) })
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    /// NSMenuItem that runs a closure.
    final class ActionItem: NSMenuItem {
        private let handler: () -> Void

        init(_ title: String, symbol: String?, key: String = "", handler: @escaping () -> Void) {
            self.handler = handler
            super.init(title: title, action: #selector(run), keyEquivalent: key)
            target = self
            image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        }

        required init(coder: NSCoder) { fatalError("not used") }

        @objc private func run() { handler() }
    }
}
