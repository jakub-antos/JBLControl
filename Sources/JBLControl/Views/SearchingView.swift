import AppKit
import JBLControlKit
import SwiftUI

/// The compact panel shown while no speaker is connected: what's happening, what to do, and any
/// JBL speakers nearby to pick. No details from a previous speaker — a different one may connect.
struct SearchingView: View {
    @Environment(SpeakerManager.self) private var speaker
    @AppStorage(Pref.language) private var language = AppLanguage.english.rawValue
    /// Chips for the speakers nearby; the main window lists them in its sidebar instead.
    var showsNearby = true

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Theme.accent)
                .symbolEffect(.variableColor.iterative, isActive: isLooking)
                .frame(height: 36)

            VStack(spacing: 4) {
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let action {
                Button(action.title) { NSWorkspace.shared.open(action.url) }
                    .adaptiveGlassButtonStyle()
                    .controlSize(.small)
            }

            if showsNearby, isLooking, !speaker.switchable.isEmpty {
                VStack(spacing: 6) {
                    Text(L10n.t("Nearby", "W pobliżu"))
                        .font(.caption2.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                    SpeakerSwitcher()
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 14)
        .adaptiveGlass(.regular, in: .rect(cornerRadius: 22))
    }

    private var isLooking: Bool { speaker.status == .searching || speaker.status == .connecting }

    private var symbol: String {
        switch speaker.status {
        case .bluetoothOff: "bolt.horizontal.circle"
        case .unauthorized: "lock.circle"
        default: "dot.radiowaves.left.and.right"
        }
    }

    private var title: String {
        switch speaker.status {
        case .bluetoothOff: L10n.t("Bluetooth is off", "Bluetooth jest wyłączony")
        case .unauthorized: L10n.t("Bluetooth access needed", "Wymagany dostęp do Bluetooth")
        // Without a recent sighting (it was pruned), the speaker is probably off: keep looking.
        case .connecting: speaker.connectingName.map { L10n.t("Connecting to \($0)…", "Łączenie z \($0)…") }
            ?? L10n.t("Looking for JBL speakers…", "Szukanie głośników JBL…")
        default: L10n.t("Looking for JBL speakers…", "Szukanie głośników JBL…")
        }
    }

    private var detail: String {
        switch speaker.status {
        case .bluetoothOff:
            L10n.t("Turn Bluetooth on to connect to your speaker.", "Włącz Bluetooth, aby połączyć się z głośnikiem.")
        case .unauthorized:
            L10n.t("Allow JBLControl to use Bluetooth in System Settings.",
                   "Zezwól JBLControl na korzystanie z Bluetooth w Ustawieniach systemowych.")
        default:
            L10n.t("Turn your speaker on nearby. If JBL Portable is open on your phone, close it — the speaker takes one control connection at a time.",
                   "Włącz głośnik w pobliżu. Jeśli aplikacja JBL Portable jest otwarta na telefonie, zamknij ją — głośnik obsługuje jedno połączenie sterujące naraz.")
        }
    }

    private var action: (title: String, url: URL)? {
        switch speaker.status {
        case .bluetoothOff:
            (L10n.t("Open Bluetooth Settings", "Otwórz ustawienia Bluetooth"),
             URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
        case .unauthorized:
            (L10n.t("Open Privacy Settings", "Otwórz ustawienia prywatności"),
             URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!)
        default:
            nil
        }
    }
}
