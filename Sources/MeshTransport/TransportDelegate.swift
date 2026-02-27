import Foundation
import MeshProtocol

/// Events emitted by the transport layer.
public protocol MeshTransportDelegate: AnyObject, Sendable {
    /// A new peer was discovered nearby.
    func transport(_ transport: MeshTransportProtocol, didDiscover peer: MeshPeer)
    /// A peer is no longer visible.
    func transport(_ transport: MeshTransportProtocol, didLose peer: MeshPeer)
    /// A peer connected to our session.
    func transport(_ transport: MeshTransportProtocol, peerDidConnect peer: MeshPeer)
    /// A peer disconnected from our session.
    func transport(_ transport: MeshTransportProtocol, peerDidDisconnect peer: MeshPeer)
    /// Raw data received from a peer.
    func transport(_ transport: MeshTransportProtocol, didReceiveData data: Data, from peer: MeshPeer)
}

/// Abstract transport interface so we can substitute a mock for testing.
public protocol MeshTransportProtocol: AnyObject, Sendable {
    var localPeer: MeshPeer { get }
    var connectedPeers: [MeshPeer] { get }
    var delegate: MeshTransportDelegate? { get set }

    func start()
    func stop()
    func send(_ data: Data, to peers: [MeshPeer]) throws
    func sendToAll(_ data: Data) throws
}
