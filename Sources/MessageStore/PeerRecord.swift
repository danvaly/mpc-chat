import Foundation

/// A persisted peer record.
public struct PeerRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var nickname: String
    public var lastSeen: Date
    public var isConnected: Bool

    public init(id: String, nickname: String, lastSeen: Date = Date(), isConnected: Bool = false) {
        self.id = id
        self.nickname = nickname
        self.lastSeen = lastSeen
        self.isConnected = isConnected
    }
}
