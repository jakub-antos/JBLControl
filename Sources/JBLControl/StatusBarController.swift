import AppKit
import Observation
import SwiftUI

/// The menu bar item and its popover. A popover (unlike SwiftUI's MenuBarExtra window) resizes
/// with its content in both directions, which the panel needs when the equalizer shows and hides.
@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let speaker: SpeakerManager
    private let keepAwake: KeepAwake
    private let volume: SpeakerVolume
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var volumePollTask: Task<Void, Never>?

    init(speaker: SpeakerManager, keepAwake: KeepAwake, volume: SpeakerVolume, mainWindow: MainWindowController) {
        self.speaker = speaker
        self.keepAwake = keepAwake
        self.volume = volume
        super.init()

        let panel = PanelView { [weak self] page in
            self?.popover.performClose(nil)
            mainWindow.show(page)
        }
        let host = NSHostingController(rootView: panel.environment(speaker).environment(keepAwake).environment(volume))
        // The popover follows the panel's size as the equalizer appears and disappears.
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)

        render()
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
        volumePollTask = Task { [weak self] in
            while !Task.isCancelled {
                if let self, self.speaker.status == .connected,
                   UserDefaults.standard.bool(forKey: Pref.showMuteInMenuBar) {
                    self.volume.refresh(speakerName: self.speaker.name)
                }
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    @objc private func toggle() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPanel()
        }
    }

    /// Opens the panel under the menu bar icon.
    func showPanel() {
        guard let button = item.button, !popover.isShown else { return }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let window = popover.contentViewController?.view.window
        window?.makeKey()
        // Don't hand keyboard focus to the first control (it would draw a focus ring on open).
        window?.makeFirstResponder(nil)
    }

    // MARK: NSPopoverDelegate

    func popoverWillShow(_ notification: Notification) { speaker.panelOpened() }
    func popoverDidClose(_ notification: Notification) { speaker.panelClosed() }

    // MARK: Menu bar icon

    @objc private func defaultsChanged() { render() }

    /// Redraws the icon, and re-arms itself whenever a speaker property it read changes.
    private func render() {
        withObservationTracking {
            let d = UserDefaults.standard
            let connected = speaker.status == .connected
            let showBattery = d.bool(forKey: Pref.showBatteryInMenuBar)
            let showMute = d.bool(forKey: Pref.showMuteInMenuBar)
            let battery = showBattery && connected ? speaker.battery : nil
            let muted = showMute && connected && volume.isEffectivelyMuted
            let normalChoice = MenuBarIconColor(rawValue: d.string(forKey: Pref.menuBarNormalColor) ?? "white") ?? .white
            let awakeChoice = MenuBarIconColor(rawValue: d.string(forKey: Pref.menuBarAwakeColor) ?? "orange") ?? .orange
            let iconStyle = MenuBarIconStyle(rawValue: d.string(forKey: Pref.menuBarIconStyle) ?? "boombox") ?? .boombox
            let normalColor = normalChoice.nsColor(customHex: d.string(forKey: Pref.menuBarNormalCustomHex) ?? "#FFFFFF")
            let awakeColor = awakeChoice.nsColor(customHex: d.string(forKey: Pref.menuBarAwakeCustomHex) ?? "#FF9429")
            let batteryFontSize = d.double(forKey: Pref.menuBarBatteryFontSize)
            item.button?.font = .monospacedDigitSystemFont(
                ofSize: batteryFontSize > 0 ? batteryFontSize : 12.0,
                weight: .regular
            )
            item.button?.image = MenuBarIcon.image(connected: connected, battery: battery, charging: speaker.isCharging,
                                                   keepingAwake: keepAwake.state != .off, muted: muted,
                                                   style: iconStyle,
                                                   normalColor: normalColor, awakeColor: awakeColor)
            item.button?.title = battery.map { "\($0)%" } ?? ""
            item.button?.toolTip = keepAwake.state == .off
                ? (speaker.name ?? AppInfo.name)
                : "\(speaker.name ?? AppInfo.name): \(L10n.t("keeping awake", "zapobiegam uśpieniu"))"
        } onChange: { [weak self] in
            Task { @MainActor in self?.render() }
        }
    }
}
