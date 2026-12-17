import AppKit
import JBLControlKit
import SwiftUI

struct HeaderView: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    var artworkSize: CGFloat = 104

    var body: some View {
        HStack(spacing: 14) {
            SpeakerArtwork(model: speaker.model, colorCode: speaker.colorCode)
                .frame(width: artworkSize, height: artworkSize)
                .opacity(speaker.status == .connected ? 1 : 0.55)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let model = speaker.model, model.support != .verified {
                        SupportBadge(level: model.support)
                    }
                }
                AdaptiveGlassContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        StatusPill()
                        // One pill for battery and Keep Awake, so the row never wraps.
                        BatteryPill(level: speaker.status == .connected ? speaker.battery : nil,
                                    charging: speaker.isCharging)
                    }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }

    private var title: String {
        speaker.name ?? speaker.model?.name ?? L10n.t("JBL Speaker", "Głośnik JBL")
    }

    private var subtitle: String {
        guard let model = speaker.model else {
            return speaker.productID.map { String(format: L10n.t("Unknown model %04X", "Nieznany model %04X"), $0) }
                ?? L10n.t("Looking for speakers…", "Szukanie głośników…")
        }
        guard let code = speaker.colorCode else { return model.shortName }
        return "\(model.shortName) · \(model.color(code).name)"
    }
}

struct SupportBadge: View {
    let level: SupportLevel

    var body: some View {
        Text(level.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(tint)
            .background(tint.opacity(0.15), in: .capsule)
            .help(help)
    }

    private var tint: Color {
        switch level {
        case .verified: .green
        case .beta: .orange
        case .experimental: .purple
        case .unsupported: .secondary
        }
    }

    private var help: String {
        switch level {
        case .verified: "Confirmed on real hardware."
        case .beta: "Protocol taken from JBL's app. Reading works; EQ changes are untested on this model."
        case .experimental: "Newer protocol nobody has tested from a Mac yet. Please send a diagnostics report."
        case .unsupported: "This model can't be controlled over Bluetooth LE from a Mac."
        }
    }
}

struct StatusPill: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue

    var body: some View {
        HStack(spacing: 5) {
            switch speaker.status {
            case .connected:
                Circle().fill(.green).frame(width: 7, height: 7)
                Text(L10n.t("Connected", "Połączono"))
            case .connecting, .searching:
                ProgressView().controlSize(.mini)
                Text(speaker.status == .searching ? L10n.t("Searching…", "Szukanie…") : L10n.t("Connecting…", "Łączenie…"))
            case .bluetoothOff:
                Image(systemName: "bolt.horizontal.circle")
                Text(L10n.t("Bluetooth off", "Bluetooth wył."))
            case .unauthorized:
                Image(systemName: "lock.fill")
                Button(L10n.t("Allow Bluetooth", "Zezwól na Bluetooth")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .adaptiveGlass(.regular, in: .capsule)
    }
}

/// Battery (small monochrome battery icon + percentage) and, while Keep Awake is on, a cup that
/// turns it off when clicked. Hidden when there's nothing to show.
struct BatteryPill: View {
    @Environment(KeepAwake.self) private var keepAwake
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    let level: Int?
    let charging: Bool

    var body: some View {
        if level != nil || keepAwake.state != .off {
            HStack(spacing: 6) {
                if let level {
                    BatteryBadge(level: level, charging: charging)
                }
                if keepAwake.state != .off {
                    let active = keepAwake.state == .active
                    Button {
                        withAnimation(.smooth) { keepAwake.isEnabled = false }
                    } label: {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(active ? Theme.accent : .secondary)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(active
                          ? L10n.t("Keeping the speaker awake. Click to turn off.",
                                   "Zapobieganie uśpieniu włączone. Kliknij, aby wyłączyć.")
                          : L10n.t("Keep Awake is on, but this speaker isn't your Mac's sound output, so it can't be kept "
                                   + "awake. Choose it in Control Center → Sound. Click to turn off.",
                                   "Tryb nie usypiaj jest włączony, ale ten głośnik nie jest wyjściem dźwięku Maca. "
                                   + "Wybierz go w Centrum sterowania → Dźwięk. Kliknij, aby wyłączyć."))
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .adaptiveGlass(.regular, in: .capsule)
            .help(level.map { L10n.batteryLabel($0, charging: charging) } ?? "")
        }
    }
}

/// Compact monochrome battery icon followed by the percentage.
struct BatteryBadge: View {
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    let level: Int
    let charging: Bool

    private var symbol: String {
        if charging { return "battery.100.bolt" }
        switch level {
        case 88...: return "battery.100"
        case 63...: return "battery.75"
        case 38...: return "battery.50"
        case 13...: return "battery.25"
        default: return "battery.0"
        }
    }

    private var iconColor: Color {
        !charging && level <= Notifier.lowBatteryThreshold ? .red : .primary
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(iconColor)
            Text("\(level)%")
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .accessibilityElement()
        .accessibilityLabel(L10n.batteryLabel(level, charging: charging))
    }
}
