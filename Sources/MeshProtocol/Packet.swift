import Foundation

/// Protocol version for forward compatibility.
public enum ProtocolVersion: UInt8, Codable, Sendable {
    case v1 = 1
}

/// Type of mesh packet.
public enum PacketType: String, Codable, Sendable {
    case chat
    case ack
    case hello
    case peerInfo = "peer_info"
}

/// A mesh network packet that can be relayed across peers.
///
/// Design: kept small (<4 KB) for efficient Bluetooth transfer.
/// Uses JSON encoding for simplicity in v1; can migrate to binary later.
public struct Packet: Codable, Sendable, Identifiable, Equatable {
    /// Unique message identifier for deduplication.
    public let id: UUID
    /// Protocol version.
    public let version: ProtocolVersion
    /// Packet type.
    public let type: PacketType
    /// Originating peer identifier.
    public let origin: String
    /// Target: broadcast ("*") or a specific peer ID.
    public let target: String
    /// Room/channel name.
    public let room: String
    /// Time-to-live: decremented on each relay hop.
    public var ttl: UInt8
    /// Unix timestamp in milliseconds.
    public let timestamp: UInt64
    /// Text payload.
    public let payload: String
    /// Signature placeholder (Phase 5).
    public let signature: String?

    /// Broadcast target constant.
    public static let broadcastTarget = "*"

    /// Default TTL for new packets.
    public static let defaultTTL: UInt8 = 5

    public init(
        id: UUID = UUID(),
        version: ProtocolVersion = .v1,
        type: PacketType,
        origin: String,
        target: String = Packet.broadcastTarget,
        room: String = "meshchat",
        ttl: UInt8 = Packet.defaultTTL,
        timestamp: UInt64? = nil,
        payload: String,
        signature: String? = nil
    ) {
        self.id = id
        self.version = version
        self.type = type
        self.origin = origin
        self.target = target
        self.room = room
        self.ttl = ttl
        self.timestamp = timestamp ?? UInt64(Date().timeIntervalSince1970 * 1000)
        self.payload = payload
        self.signature = signature
    }

    /// Whether this packet is a broadcast.
    public var isBroadcast: Bool {
        target == Self.broadcastTarget
    }
}
