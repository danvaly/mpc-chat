import Foundation

/// Encodes and decodes `Packet` instances to/from `Data` (JSON).
public enum PacketCoder {

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        JSONDecoder()
    }()

    /// Encode a packet to JSON `Data`.
    public static func encode(_ packet: Packet) throws -> Data {
        try encoder.encode(packet)
    }

    /// Decode a packet from JSON `Data`.
    public static func decode(_ data: Data) throws -> Packet {
        try decoder.decode(Packet.self, from: data)
    }

    /// Convenience: encode to UTF-8 string.
    public static func encodeToString(_ packet: Packet) throws -> String {
        let data = try encode(packet)
        guard let str = String(data: data, encoding: .utf8) else {
            throw PacketCodingError.invalidUTF8
        }
        return str
    }

    /// Convenience: decode from UTF-8 string.
    public static func decodeFromString(_ string: String) throws -> Packet {
        guard let data = string.data(using: .utf8) else {
            throw PacketCodingError.invalidUTF8
        }
        return try decode(data)
    }
}

public enum PacketCodingError: Error, Sendable {
    case invalidUTF8
}
