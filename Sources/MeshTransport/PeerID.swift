import Foundation

/// A lightweight, Sendable representation of a peer in the mesh network.
/// Decouples our domain model from `MCPeerID` so the protocol/relay layers
/// don't need to import MultipeerConnectivity.
public struct MeshPeer: Hashable, Sendable, Identifiable, Codable {
    /// Stable display name (user-chosen nickname).
    public let displayName: String
    /// Unique identifier for this peer instance.
    public let id: String

    public init(displayName: String, id: String? = nil) {
        self.displayName = displayName
        self.id = id ?? displayName
    }
}
