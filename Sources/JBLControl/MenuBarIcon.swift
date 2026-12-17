import AppKit
import SwiftUI

enum MenuBarIconStyle: String, CaseIterable, Identifiable {
    case speaker, boombox

    var id: String { rawValue }

    var label: String {
        switch self {
        case .boombox: L10n.t("JBL Boombox (Default)", "JBL Boombox (Domyślna)")
        case .speaker: L10n.t("Speaker (SF Symbol)", "Głośnik (SF Symbol)")
        }
    }
}

enum MenuBarIconColor: String, CaseIterable, Identifiable {
    case system, white, orange, green, blue, cyan, purple, yellow, pink, red, custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: L10n.t("System (Auto)", "Systemowy (Auto)")
        case .white: L10n.t("White", "Biały")
        case .orange: L10n.t("Orange", "Pomarańczowy")
        case .green: L10n.t("Green", "Zielony")
        case .blue: L10n.t("Blue", "Niebieski")
        case .cyan: L10n.t("Cyan", "Turkusowy")
        case .purple: L10n.t("Purple", "Fioletowy")
        case .yellow: L10n.t("Yellow", "Żółty")
        case .pink: L10n.t("Pink", "Różowy")
        case .red: L10n.t("Red", "Czerwony")
        case .custom: L10n.t("Custom…", "Własny…")
        }
    }

    func nsColor(customHex: String) -> NSColor? {
        switch self {
        case .system: nil
        case .white: .white
        case .orange: .systemOrange
        case .green: .systemGreen
        case .blue: .systemBlue
        case .cyan: .systemCyan
        case .purple: .systemPurple
        case .yellow: .systemYellow
        case .pink: .systemPink
        case .red: .systemRed
        case .custom: NSColor(hexString: customHex) ?? .white
        }
    }
}

extension NSColor {
    convenience init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let rgb = UInt64(cleaned, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }

    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(format: "#%02X%02X%02X",
                      Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()),
                      Int((c.blueComponent * 255).rounded()))
    }
}

extension Color {
    init(hexString: String) {
        self.init(nsColor: NSColor(hexString: hexString) ?? .white)
    }

    var hexString: String {
        NSColor(self).hexString
    }
}

/// The status-item image: the speaker (or muted speaker) symbol in the configured color, plus an
/// optional charging bolt when battery percentage is shown in the menu bar.
enum MenuBarIcon {
    private static func boomboxSymbol() -> NSImage? {
        guard let image = Bundle.main.image(forResource: "MenuBarBoombox") else { return nil }
        image.size = NSSize(width: 28, height: 17)
        image.isTemplate = true
        return image
    }

    static func image(connected: Bool, battery: Int?, charging: Bool,
                      keepingAwake: Bool = false, muted: Bool = false,
                      style: MenuBarIconStyle = .boombox,
                      normalColor: NSColor? = nil, awakeColor: NSColor? = .systemOrange) -> NSImage {
        let symbol: NSImage
        if muted && connected {
            let weight: NSFont.Weight = keepingAwake ? .bold : .regular
            symbol = NSImage(systemSymbolName: "speaker.slash.fill", accessibilityDescription: "JBLControl")!
                .withSymbolConfiguration(.init(pointSize: 13, weight: weight))!
        } else if style == .boombox, let custom = boomboxSymbol() {
            symbol = custom
        } else {
            let symbolName = keepingAwake ? "hifispeaker" : (connected ? "hifispeaker.fill" : "hifispeaker")
            let weight: NSFont.Weight = keepingAwake ? .bold : .regular
            symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: "JBLControl")!
                .withSymbolConfiguration(.init(pointSize: 13, weight: weight))!
        }

        let showBolt = battery != nil && charging
        let chosenColor = keepingAwake ? awakeColor : normalColor

        guard showBolt || chosenColor != nil else { return symbol }

        let bolt = showBolt ? NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold)) : nil
        let gap: CGFloat = 2
        let width = symbol.size.width + (bolt.map { gap + $0.size.width } ?? 0)
        let height = max(symbol.size.height, bolt?.size.height ?? 0)
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            let speaker = chosenColor.map { tinted(symbol, $0) } ?? symbol
            speaker.draw(in: NSRect(x: 0, y: (size.height - speaker.size.height) / 2,
                                    width: speaker.size.width, height: speaker.size.height))
            if let bolt {
                let b = chosenColor != nil ? tinted(bolt, .labelColor) : bolt
                b.draw(in: NSRect(x: symbol.size.width + gap, y: (size.height - b.size.height) / 2,
                                  width: b.size.width, height: b.size.height))
            }
            return true
        }
        image.isTemplate = chosenColor == nil
        var description = keepingAwake ? "Keeping speaker awake" : "JBLControl"
        if muted && connected { description += ", muted" }
        if let battery { description += ", battery \(battery)%\(charging ? ", charging" : "")" }
        image.accessibilityDescription = description
        return image
    }

    /// The symbol used as a mask and filled with `color`, keeping its cut-outs transparent.
    private static func tinted(_ symbol: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
