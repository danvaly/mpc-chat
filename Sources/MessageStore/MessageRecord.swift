import Foundation
import MeshProtocol

/// Delivery status of a message.
public enum DeliveryStatus: String, Codable, Sendable {
    case pending
    case sent
    case relayed
    case delivered
    case failed
}

/// A persisted message record.
public struct MessageRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let room: String
    public let origin: String
    public let target: String
    public let timestamp: UInt64
    public let body: String
    public var status: DeliveryStatus
    public let packetType: PacketType

    public init(from packet: Packet, status: DeliveryStatus = .pending) {
        self.id = packet.id
        self.room = packet.room
        self.origin = packet.origin
        self.target = packet.target
        self.timestamp = packet.timestamp
        self.body = packet.payload
        self.status = status
        self.packetType = packet.type
    }

    /// Convenience: date representation of the timestamp.
    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(timestamp) / 1000)
    }
}
