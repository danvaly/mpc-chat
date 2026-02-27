import Foundation
import MeshProtocol
import MeshTransport
import MessageStore

/// Delegate for relay engine events (new messages to display, status changes).
public protocol RelayEngineDelegate: AnyObject {
    /// A chat message was received (broadcast or targeted at us).
    func engine(_ engine: RelayEngine, didReceiveMessage record: MessageRecord)
    /// An ack was received for a message we sent.
    func engine(_ engine: RelayEngine, didReceiveAck messageID: UUID)
    /// Peer list changed.
    func engine(_ engine: RelayEngine, peersDidChange peers: [PeerRecord])
    /// Mesh status changed (connected count, relay active, etc.).
    func engineDidUpdateStatus(_ engine: RelayEngine)
}

/// Core relay engine implementing TTL-based flooding with store-carry-forward.
///
/// Responsibilities:
/// - Receive packets from transport, deduplicate, store, display, and relay
/// - Send new chat messages
/// - Retry outbox entries when peers connect
/// - Rate limiting and jitter to prevent broadcast storms
public final class RelayEngine: @unchecked Sendable {

    // MARK: - Configuration

    public struct Config: Sendable {
        /// Maximum forwards per second to prevent storms.
        public var maxForwardsPerSecond: Int
        /// Jitter range in milliseconds added before forwarding.
        public var jitterRangeMs: ClosedRange<UInt64>
        /// Interval between outbox retry sweeps.
        public var outboxRetryInterval: TimeInterval
        /// Default room name.
        public var defaultRoom: String

        public init(
            maxForwardsPerSecond: Int = 10,
            jitterRangeMs: ClosedRange<UInt64> = 50...200,
            outboxRetryInterval: TimeInterval = 5,
            defaultRoom: String = "meshchat"
        ) {
            self.maxForwardsPerSecond = maxForwardsPerSecond
            self.jitterRangeMs = jitterRangeMs
            self.outboxRetryInterval = outboxRetryInterval
            self.defaultRoom = defaultRoom
        }
    }

    // MARK: - Public

    public let transport: MeshTransportProtocol
    public let store: MessageStore
    public let config: Config
    public weak var delegate: RelayEngineDelegate?

    /// Number of currently connected peers.
    public var connectedPeerCount: Int {
        transport.connectedPeers.count
    }

    /// Whether the relay engine is running.
    public private(set) var isRunning: Bool = false

    // MARK: - Private

    private let lock = NSLock()
    private var forwardCount = 0
    private var forwardWindowStart = Date()
    private var outboxTimer: Timer?

    // MARK: - Init

    public init(transport: MeshTransportProtocol, store: MessageStore, config: Config = Config()) {
        self.transport = transport
        self.store = store
        self.config = config
    }

    // MARK: - Lifecycle

    public func start() {
        transport.delegate = self
        transport.start()
        isRunning = true
        startOutboxTimer()
        delegate?.engineDidUpdateStatus(self)
    }

    public func stop() {
        transport.stop()
        isRunning = false
        outboxTimer?.invalidate()
        outboxTimer = nil
        store.saveToDisk()
        delegate?.engineDidUpdateStatus(self)
    }

    // MARK: - Sending

    /// Send a chat message to the default room (broadcast).
    public func sendBroadcast(_ text: String, room: String? = nil) {
        let packet = Packet(
            type: .chat,
            origin: transport.localPeer.id,
            target: Packet.broadcastTarget,
            room: room ?? config.defaultRoom,
            payload: text
        )
        sendPacket(packet)
    }

    /// Send a direct message to a specific peer.
    public func sendDirectMessage(_ text: String, to target: String, room: String? = nil) {
        let packet = Packet(
            type: .chat,
            origin: transport.localPeer.id,
            target: target,
            room: room ?? config.defaultRoom,
            payload: text
        )
        sendPacket(packet)
    }

    /// Send a packet and store it.
    public func sendPacket(_ packet: Packet) {
        // Store locally
        store.markSeen(packet.id)
        let record = MessageRecord(from: packet, status: .sent)
        store.storeMessage(record)

        // Attempt send
        do {
            let data = try PacketCoder.encode(packet)
            try transport.sendToAll(data)
            store.updateStatus(packet.id, to: .sent)
        } catch {
            // Store in outbox for retry
            store.updateStatus(packet.id, to: .pending)
            store.addToOutbox(OutboxEntry(packet: packet))
        }

        delegate?.engine(self, didReceiveMessage: record)
    }

    // MARK: - Packet processing

    /// Process an incoming packet. Called by the transport delegate.
    func processIncoming(_ packet: Packet, from sender: MeshPeer) {
        // 1. Deduplicate
        guard !store.hasSeen(packet.id) else { return }
        store.markSeen(packet.id)

        // 2. Handle by type
        switch packet.type {
        case .chat:
            processChatPacket(packet, from: sender)
        case .ack:
            processAckPacket(packet)
        case .hello:
            // Update peer info
            store.upsertPeer(PeerRecord(
                id: packet.origin,
                nickname: packet.payload,
                lastSeen: Date(),
                isConnected: true
            ))
            delegate?.engine(self, peersDidChange: store.allPeers())
        case .peerInfo:
            break // Future use
        }
    }

    private func processChatPacket(_ packet: Packet, from sender: MeshPeer) {
        // Store to inbox
        let isForMe = packet.target == transport.localPeer.id
        let isBroadcast = packet.isBroadcast

        let status: DeliveryStatus = (isForMe || isBroadcast) ? .delivered : .relayed
        let record = MessageRecord(from: packet, status: status)
        store.storeMessage(record)

        // Display if for me or broadcast
        if isForMe || isBroadcast {
            delegate?.engine(self, didReceiveMessage: record)

            // Send ack for DMs
            if isForMe {
                sendAck(for: packet)
            }
        }

        // Relay if TTL > 0
        if packet.ttl > 0 {
            relayPacket(packet, excludingSender: sender)
        }
    }

    private func processAckPacket(_ packet: Packet) {
        // The payload of an ack contains the original message ID
        if let originalID = UUID(uuidString: packet.payload) {
            store.updateStatus(originalID, to: .delivered)
            store.removeFromOutbox(originalID)
            delegate?.engine(self, didReceiveAck: originalID)
        }

        // Relay ack too (so origin peer gets it even if not directly connected)
        if packet.ttl > 0 {
            relayPacket(packet, excludingSender: MeshPeer(displayName: ""))
        }
    }

    private func sendAck(for packet: Packet) {
        let ack = Packet(
            type: .ack,
            origin: transport.localPeer.id,
            target: packet.origin,
            room: packet.room,
            payload: packet.id.uuidString
        )
        store.markSeen(ack.id)
        if let data = try? PacketCoder.encode(ack) {
            try? transport.sendToAll(data)
        }
    }

    // MARK: - Relay

    private func relayPacket(_ packet: Packet, excludingSender sender: MeshPeer) {
        // Rate limiting
        guard canForward() else { return }

        var relayed = packet
        relayed.ttl -= 1

        // Jitter: add random delay before forwarding
        let jitterMs = UInt64.random(in: config.jitterRangeMs)
        let delay = TimeInterval(jitterMs) / 1000.0

        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isRunning else { return }
            do {
                let data = try PacketCoder.encode(relayed)
                // Send to all peers except the sender
                let recipients = self.transport.connectedPeers.filter { $0.id != sender.id }
                if !recipients.isEmpty {
                    try self.transport.send(data, to: recipients)
                }
            } catch {
                // Relay failure is not critical; packet may reach via other paths
            }
        }
    }

    /// Rate limit check: allows `maxForwardsPerSecond` per rolling window.
    private func canForward() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        let now = Date()
        if now.timeIntervalSince(forwardWindowStart) >= 1.0 {
            forwardCount = 0
            forwardWindowStart = now
        }

        if forwardCount >= config.maxForwardsPerSecond {
            return false
        }

        forwardCount += 1
        return true
    }

    // MARK: - Outbox retry

    private func startOutboxTimer() {
        outboxTimer?.invalidate()
        outboxTimer = Timer.scheduledTimer(
            withTimeInterval: config.outboxRetryInterval,
            repeats: true
        ) { [weak self] _ in
            self?.retryOutbox()
        }
    }

    private func retryOutbox() {
        guard isRunning, !transport.connectedPeers.isEmpty else { return }

        let entries = store.pendingOutboxEntries()
        for entry in entries {
            do {
                let data = try PacketCoder.encode(entry.packet)
                try transport.sendToAll(data)
                store.updateStatus(entry.id, to: .sent)
                store.removeFromOutbox(entry.id)
            } catch {
                store.markRetried(entry.id)
            }
        }
    }
}

// MARK: - MeshTransportDelegate

extension RelayEngine: MeshTransportDelegate {

    public func transport(_ transport: MeshTransportProtocol, didDiscover peer: MeshPeer) {
        store.upsertPeer(PeerRecord(id: peer.id, nickname: peer.displayName, isConnected: false))
        delegate?.engine(self, peersDidChange: store.allPeers())
    }

    public func transport(_ transport: MeshTransportProtocol, didLose peer: MeshPeer) {
        store.markPeerDisconnected(peer.id)
        delegate?.engine(self, peersDidChange: store.allPeers())
        delegate?.engineDidUpdateStatus(self)
    }

    public func transport(_ transport: MeshTransportProtocol, peerDidConnect peer: MeshPeer) {
        store.upsertPeer(PeerRecord(id: peer.id, nickname: peer.displayName, lastSeen: Date(), isConnected: true))
        delegate?.engine(self, peersDidChange: store.allPeers())
        delegate?.engineDidUpdateStatus(self)

        // Send hello to new peer
        let hello = Packet(
            type: .hello,
            origin: self.transport.localPeer.id,
            ttl: 0, // hello doesn't relay
            payload: self.transport.localPeer.displayName
        )
        if let data = try? PacketCoder.encode(hello) {
            try? transport.send(data, to: [peer])
        }

        // Retry outbox on new peer connection
        retryOutbox()
    }

    public func transport(_ transport: MeshTransportProtocol, peerDidDisconnect peer: MeshPeer) {
        store.markPeerDisconnected(peer.id)
        delegate?.engine(self, peersDidChange: store.allPeers())
        delegate?.engineDidUpdateStatus(self)
    }

    public func transport(_ transport: MeshTransportProtocol, didReceiveData data: Data, from peer: MeshPeer) {
        guard let packet = try? PacketCoder.decode(data) else { return }
        processIncoming(packet, from: peer)
    }
}
