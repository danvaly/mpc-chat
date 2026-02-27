import Foundation
import MeshProtocol

/// In-memory mock transport for unit tests and simulation.
///
/// Call `simulateReceive(_:from:)` to inject incoming data.
/// Sent data is captured in `sentMessages` for assertions.
public final class MockTransport: MeshTransportProtocol, @unchecked Sendable {

    public struct SentMessage: Sendable {
        public let data: Data
        public let peers: [MeshPeer]
    }

    public let localPeer: MeshPeer
    public weak var delegate: MeshTransportDelegate?

    private let lock = NSLock()
    private var _connectedPeers: [MeshPeer] = []
    private var _sentMessages: [SentMessage] = []
    private var _isRunning = false

    public var connectedPeers: [MeshPeer] {
        lock.lock()
        defer { lock.unlock() }
        return _connectedPeers
    }

    public var sentMessages: [SentMessage] {
        lock.lock()
        defer { lock.unlock() }
        return _sentMessages
    }

    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isRunning
    }

    public init(displayName: String = "MockPeer") {
        self.localPeer = MeshPeer(displayName: displayName, id: displayName)
    }

    public func start() {
        lock.lock()
        _isRunning = true
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        _isRunning = false
        _connectedPeers.removeAll()
        lock.unlock()
    }

    public func send(_ data: Data, to peers: [MeshPeer]) throws {
        lock.lock()
        _sentMessages.append(SentMessage(data: data, peers: peers))
        lock.unlock()
    }

    public func sendToAll(_ data: Data) throws {
        let peers = connectedPeers
        lock.lock()
        _sentMessages.append(SentMessage(data: data, peers: peers))
        lock.unlock()
    }

    // MARK: - Simulation helpers

    /// Simulate a peer connecting.
    public func simulateConnect(_ peer: MeshPeer) {
        lock.lock()
        _connectedPeers.append(peer)
        lock.unlock()
        delegate?.transport(self, peerDidConnect: peer)
    }

    /// Simulate a peer disconnecting.
    public func simulateDisconnect(_ peer: MeshPeer) {
        lock.lock()
        _connectedPeers.removeAll { $0.id == peer.id }
        lock.unlock()
        delegate?.transport(self, peerDidDisconnect: peer)
    }

    /// Simulate receiving data from a peer.
    public func simulateReceive(_ data: Data, from peer: MeshPeer) {
        delegate?.transport(self, didReceiveData: data, from: peer)
    }

    /// Simulate discovering a peer.
    public func simulateDiscover(_ peer: MeshPeer) {
        delegate?.transport(self, didDiscover: peer)
    }

    /// Simulate losing a peer.
    public func simulateLose(_ peer: MeshPeer) {
        delegate?.transport(self, didLose: peer)
    }

    /// Clear recorded sent messages.
    public func clearSentMessages() {
        lock.lock()
        _sentMessages.removeAll()
        lock.unlock()
    }
}
