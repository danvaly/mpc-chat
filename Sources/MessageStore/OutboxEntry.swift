import Foundation
import MeshProtocol

/// An outbox entry for store-carry-forward delivery.
public struct OutboxEntry: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let packet: Packet
    public var retries: Int
    public var nextRetryAt: Date
    public var lastPeerSentTo: String?

    public init(packet: Packet, retries: Int = 0, nextRetryAt: Date? = nil) {
        self.id = packet.id
        self.packet = packet
        self.retries = retries
        self.nextRetryAt = nextRetryAt ?? Date()
        self.lastPeerSentTo = nil
    }

    /// Maximum retry attempts before giving up.
    public static let maxRetries = 20

    /// Backoff interval calculation (capped exponential).
    public func nextBackoff() -> TimeInterval {
        min(Double(1 << min(retries, 8)), 300) // 1s, 2s, 4s, ... up to 300s
    }
}
