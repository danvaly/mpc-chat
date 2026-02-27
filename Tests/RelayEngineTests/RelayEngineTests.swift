import XCTest
@testable import MeshProtocol
@testable import MeshTransport
@testable import MessageStore
@testable import RelayEngine

/// Test spy that captures relay engine delegate callbacks.
final class RelayEngineSpy: RelayEngineDelegate {
    var receivedMessages: [MessageRecord] = []
    var receivedAcks: [UUID] = []
    var peerUpdates: [[PeerRecord]] = []
    var statusUpdateCount = 0

    func engine(_ engine: RelayEngine, didReceiveMessage record: MessageRecord) {
        receivedMessages.append(record)
    }

    func engine(_ engine: RelayEngine, didReceiveAck messageID: UUID) {
        receivedAcks.append(messageID)
    }

    func engine(_ engine: RelayEngine, peersDidChange peers: [PeerRecord]) {
        peerUpdates.append(peers)
    }

    func engineDidUpdateStatus(_ engine: RelayEngine) {
        statusUpdateCount += 1
    }
}

final class RelayEngineTests: XCTestCase {

    private func makeEngine() -> (RelayEngine, MockTransport, MessageStore, RelayEngineSpy) {
        let transport = MockTransport(displayName: "LocalPeer")
        let store = MessageStore(persistenceDirectory: nil)
        let config = RelayEngine.Config(
            maxForwardsPerSecond: 100,
            jitterRangeMs: 0...0, // No jitter in tests
            outboxRetryInterval: 60, // Don't auto-retry
            defaultRoom: "testroom"
        )
        let engine = RelayEngine(transport: transport, store: store, config: config)
        let spy = RelayEngineSpy()
        engine.delegate = spy
        return (engine, transport, store, spy)
    }

    // MARK: - Lifecycle

    func testStartAndStop() {
        let (engine, transport, _, spy) = makeEngine()

        engine.start()
        XCTAssertTrue(engine.isRunning)
        XCTAssertTrue(transport.isRunning)
        XCTAssertGreaterThanOrEqual(spy.statusUpdateCount, 1)

        engine.stop()
        XCTAssertFalse(engine.isRunning)
    }

    // MARK: - Sending

    func testSendBroadcast() {
        let (engine, transport, store, spy) = makeEngine()
        let remotePeer = MeshPeer(displayName: "Remote")
        engine.start()
        transport.simulateConnect(remotePeer)

        engine.sendBroadcast("Hello everyone")

        // Should be stored
        let messages = store.messagesForRoom("testroom")
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?.body, "Hello everyone")

        // Should be sent via transport
        XCTAssertEqual(transport.sentMessages.count, 1)

        // Delegate should be notified
        XCTAssertEqual(spy.receivedMessages.count, 1)
    }

    func testSendDirectMessage() {
        let (engine, transport, store, _) = makeEngine()
        let remotePeer = MeshPeer(displayName: "Bob")
        engine.start()
        transport.simulateConnect(remotePeer)

        engine.sendDirectMessage("Hi Bob", to: "Bob")

        let messages = store.messagesForRoom("testroom")
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?.target, "Bob")
    }

    // MARK: - Receiving

    func testReceiveBroadcast() throws {
        let (engine, transport, store, spy) = makeEngine()
        let remotePeer = MeshPeer(displayName: "Alice")
        engine.start()
        transport.simulateConnect(remotePeer)

        let packet = Packet(type: .chat, origin: "Alice", room: "testroom", payload: "Hello from Alice")
        let data = try PacketCoder.encode(packet)
        transport.simulateReceive(data, from: remotePeer)

        // Should be stored
        let messages = store.messagesForRoom("testroom")
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?.body, "Hello from Alice")

        // Delegate should be notified
        XCTAssertEqual(spy.receivedMessages.count, 1)
    }

    func testReceiveDirectMessageForUs() throws {
        let (engine, transport, _, spy) = makeEngine()
        let remotePeer = MeshPeer(displayName: "Alice")
        engine.start()
        transport.simulateConnect(remotePeer)

        let packet = Packet(type: .chat, origin: "Alice", target: "LocalPeer", room: "testroom", payload: "DM for you")
        let data = try PacketCoder.encode(packet)
        transport.simulateReceive(data, from: remotePeer)

        XCTAssertEqual(spy.receivedMessages.count, 1)
        XCTAssertEqual(spy.receivedMessages.first?.body, "DM for you")
    }

    // MARK: - Deduplication

    func testDuplicatePacketDropped() throws {
        let (engine, transport, store, spy) = makeEngine()
        let remotePeer = MeshPeer(displayName: "Alice")
        engine.start()
        transport.simulateConnect(remotePeer)

        let packet = Packet(type: .chat, origin: "Alice", room: "testroom", payload: "Hello")
        let data = try PacketCoder.encode(packet)

        transport.simulateReceive(data, from: remotePeer)
        transport.simulateReceive(data, from: remotePeer) // duplicate

        XCTAssertEqual(store.messagesForRoom("testroom").count, 1)
        XCTAssertEqual(spy.receivedMessages.count, 1)
    }

    // MARK: - TTL and Relay

    func testPacketWithZeroTTLNotRelayed() throws {
        let (engine, transport, _, _) = makeEngine()
        let alice = MeshPeer(displayName: "Alice")
        let charlie = MeshPeer(displayName: "Charlie")
        engine.start()
        transport.simulateConnect(alice)
        transport.simulateConnect(charlie)
        transport.clearSentMessages()

        let packet = Packet(type: .chat, origin: "Alice", room: "testroom", ttl: 0, payload: "No relay")
        let data = try PacketCoder.encode(packet)
        transport.simulateReceive(data, from: alice)

        // With TTL=0 and jitter=0, no relay should happen
        // Give a tiny window for async relay (which shouldn't happen)
        let expectation = XCTestExpectation(description: "Wait for potential relay")
        expectation.isInverted = true
        wait(for: [expectation], timeout: 0.1)

        XCTAssertEqual(transport.sentMessages.count, 0)
    }

    func testPacketWithTTLIsRelayed() throws {
        let (engine, transport, _, _) = makeEngine()
        let alice = MeshPeer(displayName: "Alice")
        let charlie = MeshPeer(displayName: "Charlie")
        engine.start()
        transport.simulateConnect(alice)
        transport.simulateConnect(charlie)
        transport.clearSentMessages()

        let packet = Packet(type: .chat, origin: "Alice", room: "testroom", ttl: 3, payload: "Relay me")
        let data = try PacketCoder.encode(packet)
        transport.simulateReceive(data, from: alice)

        // With jitter=0, relay should happen almost immediately
        let expectation = XCTestExpectation(description: "Wait for relay")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1.0)

        XCTAssertGreaterThan(transport.sentMessages.count, 0)

        // Verify relayed packet has decremented TTL
        if let sentData = transport.sentMessages.first?.data {
            let relayed = try PacketCoder.decode(sentData)
            XCTAssertEqual(relayed.ttl, 2) // original was 3, decremented to 2
        }
    }

    // MARK: - Acknowledgments

    func testAckReceivedUpdatesStatus() throws {
        let (engine, transport, store, spy) = makeEngine()
        let remotePeer = MeshPeer(displayName: "Bob")
        engine.start()
        transport.simulateConnect(remotePeer)

        // Send a DM
        engine.sendDirectMessage("Hi", to: "Bob")
        let sentID = store.messagesForRoom("testroom").first!.id

        transport.clearSentMessages()

        // Simulate receiving an ACK
        let ack = Packet(type: .ack, origin: "Bob", target: "LocalPeer", room: "testroom", ttl: 0, payload: sentID.uuidString)
        let ackData = try PacketCoder.encode(ack)
        transport.simulateReceive(ackData, from: remotePeer)

        XCTAssertEqual(spy.receivedAcks.count, 1)
        XCTAssertEqual(spy.receivedAcks.first, sentID)

        // Message status should be updated
        let messages = store.messagesForRoom("testroom")
        XCTAssertEqual(messages.first?.status, .delivered)
    }

    // MARK: - Peer management

    func testPeerConnectTriggersHello() throws {
        let (engine, transport, _, _) = makeEngine()
        engine.start()
        transport.clearSentMessages()

        let remotePeer = MeshPeer(displayName: "NewPeer")
        transport.simulateConnect(remotePeer)

        // Should have sent a hello packet
        XCTAssertEqual(transport.sentMessages.count, 1)

        if let sentData = transport.sentMessages.first?.data {
            let hello = try PacketCoder.decode(sentData)
            XCTAssertEqual(hello.type, .hello)
            XCTAssertEqual(hello.origin, "LocalPeer")
        }
    }

    func testPeerDiscoverUpdatesStore() {
        let (engine, transport, store, spy) = makeEngine()
        engine.start()

        transport.simulateDiscover(MeshPeer(displayName: "Nearby"))

        let peers = store.allPeers()
        XCTAssertEqual(peers.count, 1)
        XCTAssertEqual(peers.first?.nickname, "Nearby")
        XCTAssertEqual(spy.peerUpdates.count, 1)
    }

    func testPeerDisconnectUpdatesStore() {
        let (engine, transport, store, _) = makeEngine()
        engine.start()

        let peer = MeshPeer(displayName: "Leaver")
        transport.simulateConnect(peer)
        transport.simulateDisconnect(peer)

        let peers = store.allPeers()
        XCTAssertFalse(peers.first?.isConnected ?? true)
    }

    // MARK: - Rate limiting

    func testRateLimitingStopsExcessiveForwarding() throws {
        let transport = MockTransport(displayName: "Local")
        let store = MessageStore(persistenceDirectory: nil)
        let config = RelayEngine.Config(
            maxForwardsPerSecond: 2, // very low limit
            jitterRangeMs: 0...0,
            outboxRetryInterval: 60,
            defaultRoom: "testroom"
        )
        let engine = RelayEngine(transport: transport, store: store, config: config)
        engine.start()

        let alice = MeshPeer(displayName: "Alice")
        let charlie = MeshPeer(displayName: "Charlie")
        transport.simulateConnect(alice)
        transport.simulateConnect(charlie)
        transport.clearSentMessages()

        // Send many packets rapidly
        for i in 0..<10 {
            let packet = Packet(type: .chat, origin: "Alice", room: "testroom", ttl: 3, payload: "msg \(i)")
            let data = try PacketCoder.encode(packet)
            transport.simulateReceive(data, from: alice)
        }

        // Wait for any async relays
        let expectation = XCTestExpectation(description: "Wait for relays")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1.0)

        // Should have forwarded only up to the rate limit
        XCTAssertLessThanOrEqual(transport.sentMessages.count, 2)
    }
}
