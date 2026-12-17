import Foundation

/// JBL Portable BLE control protocol ("legacy" AA-framed generation), as used by the Flip 7.
/// See docs/PROTOCOL-FLIP7.md for the captures this is built from.
public enum JBL {
    public static let serviceUUID = "65786365-6C70-6F69-6E74-2E636F6D0000"
    /// Speaker → app notifications.
    public static let notifyUUID = "65786365-6C70-6F69-6E74-2E636F6D0001"
    /// App → speaker commands.
    public static let writeUUID = "65786365-6C70-6F69-6E74-2E636F6D0002"
    /// Bluetooth SIG company identifiers used in JBL/Harman manufacturer advertising data.
    public static let harmanCompanyID: UInt16 = 0x0057
    public static let harmanCompanyIDs: Set<UInt16> = [0x0057, 0x0ECB]
    /// Advertised service-data keys that identify JBL Portable speakers.
    public static let advertisedServiceIDs: Set<String> = ["FDDF", "FC69", "DFFD", "0ECB"]

    /// Normalizes a 16-bit or Bluetooth Base 128-bit UUID string to 4 uppercase hex digits when applicable.
    public static func shortServiceID(_ uuid: String) -> String? {
        let compact = uuid.uppercased().replacingOccurrences(of: "-", with: "")
        if compact.count == 4 { return compact }
        if compact.count == 32, compact.hasPrefix("0000"), compact.hasSuffix("00001000800000805F9B34FB") {
            let start = compact.index(compact.startIndex, offsetBy: 4)
            let end = compact.index(start, offsetBy: 4)
            return String(compact[start..<end])
        }
        return nil
    }

    public static func isHarmanManufacturerData(_ data: Data) -> Bool {
        let b = [UInt8](data)
        guard b.count >= 2 else { return false }
        let company = UInt16(b[0]) | UInt16(b[1]) << 8
        return harmanCompanyIDs.contains(company)
    }

    public static func isHarmanServiceUUID(_ uuid: String) -> Bool {
        let compact = uuid.lowercased().replacingOccurrences(of: "-", with: "")
        if compact.hasPrefix("657863656c706f696e74") { return true }
        if let short = shortServiceID(uuid), advertisedServiceIDs.contains(short) { return true }
        return false
    }

    /// Product ID from manufacturer data: `57 00 | PID little-endian | …` (or `CB 0E`, or offset +2 for TWS).
    public static func productID(fromManufacturerData data: Data) -> UInt16? {
        let b = [UInt8](data)
        guard b.count >= 4, isHarmanManufacturerData(data) else { return nil }
        let primary = UInt16(b[2]) | UInt16(b[3]) << 8
        if Catalog.model(primary) != nil || b.count < 6 { return primary }
        let tws = UInt16(b[4]) | UInt16(b[5]) << 8
        return Catalog.model(tws) != nil ? tws : primary
    }

    /// Product ID from advertised service data (`FDDF`, `FC69`, `0ECB` at offset 0; `DFFD` at offset 1).
    public static func productID(fromServiceData serviceData: [String: Data]) -> UInt16? {
        for (uuid, data) in serviceData {
            guard let short = shortServiceID(uuid), advertisedServiceIDs.contains(short) else { continue }
            let offset = short == "DFFD" ? 1 : 0
            let b = [UInt8](data)
            guard b.count >= offset + 2 else { continue }
            let pid = UInt16(b[offset]) | UInt16(b[offset + 1]) << 8
            if Catalog.model(pid) != nil { return pid }
        }
        return nil
    }

    /// Product ID encoded in derived vendor service UUIDs (`65786365-6C70-6F69-6E74-2E04FF<PID_LE><MID>`).
    public static func productID(fromServiceUUIDs uuids: [String]) -> UInt16? {
        for uuid in uuids {
            let compact = uuid.lowercased().replacingOccurrences(of: "-", with: "")
            guard compact.count == 32, compact.hasPrefix("657863656c706f696e742e04ff") else { continue }
            let start = compact.index(compact.startIndex, offsetBy: 26)
            let end = compact.index(start, offsetBy: 4)
            guard let raw = UInt16(compact[start..<end], radix: 16) else { continue }
            let pid = raw.byteSwapped
            if Catalog.model(pid) != nil { return pid }
        }
        return nil
    }
}

public enum Command: UInt8, Sendable {
    case devAck = 0x00
    case requestInfo = 0x11
    case info = 0x12
    case requestVersion = 0x41
    case version = 0x42
    case notifyEQChange = 0x64
    case setAdvancedEQ = 0x97
    case requestAdvancedEQ = 0x98
    case advancedEQ = 0x99
    case unsupported = 0xEE
}

public struct Frame: Equatable, Sendable {
    public static let identifier: UInt8 = 0xAA
    /// Commands whose length field is two bytes big-endian.
    static let longLengthCommands: Set<UInt8> = [0x92, 0x96, 0x97, 0x98, 0x99]

    public var command: UInt8
    public var payload: [UInt8]

    public init(_ command: UInt8, _ payload: [UInt8] = []) {
        self.command = command
        self.payload = payload
    }

    public init(_ command: Command, _ payload: [UInt8] = []) {
        self.init(command.rawValue, payload)
    }

    public var isLong: Bool { Self.longLengthCommands.contains(command) }

    public var encoded: Data {
        var out: [UInt8] = [Self.identifier, command]
        if isLong {
            out += [UInt8(payload.count >> 8 & 0xFF), UInt8(payload.count & 0xFF)]
        } else {
            out.append(UInt8(payload.count))
        }
        return Data(out + payload)
    }

    public static let requestInfo = Frame(.requestInfo)
    public static let requestVersion = Frame(.requestVersion)
    public static let requestEQ = Frame(.requestAdvancedEQ)
}

/// Reassembles frames that may be split across (or packed into) BLE notifications.
public struct FrameDecoder: Sendable {
    private var buffer: [UInt8] = []

    public init() {}

    public mutating func feed(_ data: Data) -> [Frame] {
        buffer += data
        var frames: [Frame] = []
        while true {
            guard let start = buffer.firstIndex(of: Frame.identifier) else { buffer.removeAll(); break }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 3 else { break }
            let long = Frame.longLengthCommands.contains(buffer[1])
            let header = long ? 4 : 3
            guard buffer.count >= header else { break }
            let size = long ? Int(buffer[2]) << 8 | Int(buffer[3]) : Int(buffer[2])
            guard buffer.count >= header + size else { break }
            frames.append(Frame(buffer[1], Array(buffer[header..<header + size])))
            buffer.removeFirst(header + size)
        }
        return frames
    }
}

// MARK: - Speaker info (0x12 tokens)

/// One `0x12` notification carries one token: `00 | token | value`.
/// Tokens with the high bit set carry a length-prefixed UTF-8 string.
public enum InfoToken: Equatable, Sendable {
    case name(String)
    case serial(String)
    case productID(UInt16)
    case color(UInt8)
    /// Percentage in the low 7 bits; the high bit is set while charging (Flip 7: `0x8A` = charging, 10%).
    case battery(level: Int, charging: Bool)
    case audioChannel(UInt8)
    case audioSourceConnected(Bool)
    case firmware(String)
    case other(token: UInt8, value: [UInt8])

    public static func parse(_ payload: [UInt8]) -> InfoToken? {
        guard payload.count >= 2 else { return nil }
        let token = payload[1]
        var value = Array(payload.dropFirst(2))
        if token & 0x80 != 0, let length = value.first {
            value = Array(value.dropFirst().prefix(Int(length)))
            let text = String(decoding: value, as: UTF8.self)
            switch token {
            case 0xC1: return .name(text)
            case 0xC2: return .serial(text)
            default: return .other(token: token, value: value)
            }
        }
        switch (token, value.count) {
        case (0x42, 2...): return .productID(UInt16(value[0]) << 8 | UInt16(value[1]))
        case (0x43, 1...): return .color(value[0])
        case (0x44, 1...): return .battery(level: Int(value[0] & 0x7F), charging: value[0] & 0x80 != 0)
        case (0x46, 1...): return .audioChannel(value[0])
        case (0x47, 1...): return .audioSourceConnected(value[0] != 0)
        case (0x4D, 1...): return .firmware(FirmwareVersion.format(value))
        default: return .other(token: token, value: value)
        }
    }
}

public enum FirmwareVersion {
    /// `00 07 02 00` → "0.7.2.0"
    public static func format(_ bytes: [UInt8]) -> String {
        bytes.map(String.init).joined(separator: ".")
    }
}
