#if canImport(MultipeerConnectivity)
import Foundation
import MultipeerConnectivity
import MeshProtocol

/// Concrete `MeshTransportProtocol` backed by Apple's Multipeer Connectivity framework.
///
/// Handles advertising, browsing, and session management. Automatically invites
/// discovered peers and accepts incoming invitations (open mesh).
public final class MultipeerTransport: NSObject, MeshTransportProtocol, @unchecked Sendable {

    // MARK: - Configuration

    /// Bonjour service type. Must be 1–15 chars, lowercase ASCII + hyphens.
    public static let serviceType = "meshchat"

    // MARK: - Public properties

    public let localPeer: MeshPeer
    public var connectedPeers: [MeshPeer] {
        lock.lock()
        defer { lock.unlock() }
        return Array(peerMap.values)
    }
    public weak var delegate: MeshTransportDelegate?

    // MARK: - Private

    private let mcPeerID: MCPeerID
    private let session: MCSession
    private let advertiser: MCNearbyServiceAdvertiser
    private let browser: MCNearbyServiceBrowser
    private let lock = NSLock()

    /// Maps MCPeerID → MeshPeer for connected peers.
    private var peerMap: [MCPeerID: MeshPeer] = [:]
    /// Maps MCPeerID → MeshPeer for discovered (not yet connected) peers.
    private var discoveredMap: [MCPeerID: MeshPeer] = [:]

    // MARK: - Init

    public init(displayName: String) {
        let mcPeer = MCPeerID(displayName: displayName)
        self.mcPeerID = mcPeer
        self.localPeer = MeshPeer(displayName: displayName, id: displayName)
        self.session = MCSession(
            peer: mcPeer,
            securityIdentity: nil,
            encryptionPreference: .required
        )
        self.advertiser = MCNearbyServiceAdvertiser(
            peer: mcPeer,
            discoveryInfo: nil,
            serviceType: Self.serviceType
        )
        self.browser = MCNearbyServiceBrowser(
            peer: mcPeer,
            serviceType: Self.serviceType
        )
        super.init()
        session.delegate = self
        advertiser.delegate = self
        browser.delegate = self
    }

    // MARK: - Transport protocol

    public func start() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
    }

    public func stop() {
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        session.disconnect()
        lock.lock()
        peerMap.removeAll()
        discoveredMap.removeAll()
        lock.unlock()
    }

    public func send(_ data: Data, to peers: [MeshPeer]) throws {
        let mcPeers = lock.withLock {
            peers.compactMap { meshPeer in
                peerMap.first(where: { $0.value.id == meshPeer.id })?.key
            }
        }
        guard !mcPeers.isEmpty else { return }
        try session.send(data, toPeers: mcPeers, with: .reliable)
    }

    public func sendToAll(_ data: Data) throws {
        let mcPeers = lock.withLock { Array(peerMap.keys) }
        guard !mcPeers.isEmpty else { return }
        try session.send(data, toPeers: mcPeers, with: .reliable)
    }

    // MARK: - Helpers

    private func meshPeer(for mcPeer: MCPeerID) -> MeshPeer {
        MeshPeer(displayName: mcPeer.displayName, id: mcPeer.displayName)
    }
}

// MARK: - MCSessionDelegate

extension MultipeerTransport: MCSessionDelegate {

    public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let peer = meshPeer(for: peerID)
        switch state {
        case .connected:
            lock.lock()
            peerMap[peerID] = peer
            lock.unlock()
            delegate?.transport(self, peerDidConnect: peer)
        case .notConnected:
            lock.lock()
            peerMap.removeValue(forKey: peerID)
            lock.unlock()
            delegate?.transport(self, peerDidDisconnect: peer)
        case .connecting:
            break
        @unknown default:
            break
        }
    }

    public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let peer = meshPeer(for: peerID)
        delegate?.transport(self, didReceiveData: data, from: peer)
    }

    // Required but unused for our purposes (we use send/receive data only).
    public func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - MCNearbyServiceAdvertiserDelegate

extension MultipeerTransport: MCNearbyServiceAdvertiserDelegate {

    public func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        // Auto-accept: open mesh network.
        invitationHandler(true, session)
    }

    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        // In production, surface this via delegate or notification.
        print("[MeshTransport] Advertising failed: \(error.localizedDescription)")
    }
}

// MARK: - MCNearbyServiceBrowserDelegate

extension MultipeerTransport: MCNearbyServiceBrowserDelegate {

    public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let peer = meshPeer(for: peerID)
        lock.lock()
        discoveredMap[peerID] = peer
        lock.unlock()
        delegate?.transport(self, didDiscover: peer)

        // Auto-invite discovered peers.
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 30)
    }

    public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let peer = meshPeer(for: peerID)
        lock.lock()
        discoveredMap.removeValue(forKey: peerID)
        lock.unlock()
        delegate?.transport(self, didLose: peer)
    }

    public func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        print("[MeshTransport] Browsing failed: \(error.localizedDescription)")
    }
}
#endif
