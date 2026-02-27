import XCTest
@testable import MeshProtocol
@testable import MessageStore

final class MessageStoreTests: XCTestCase {

    private func makeStore() -> MessageStore {
        MessageStore(persistenceDirectory: nil) // ephemeral
    }

    // MARK: - Seen cache

    func testMarkAndCheckSeen() {
        let store = makeStore()
        let id = UUID()

        XCTAssertFalse(store.hasSeen(id))
        store.markSeen(id)
        XCTAssertTrue(store.hasSeen(id))
    }

    func testSeenCacheIdempotent() {
        let store = makeStore()
        let id = UUID()

        store.markSeen(id)
        store.markSeen(id) // duplicate
        XCTAssertTrue(store.hasSeen(id))
    }

    // MARK: - Messages

    func testStoreAndRetrieveMessage() {
        let store = makeStore()
        let packet = Packet(type: .chat, origin: "Alice", room: "test", payload: "Hello")
        let record = MessageRecord(from: packet, status: .delivered)

        XCTAssertTrue(store.storeMessage(record))

        let messages = store.messagesForRoom("test")
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?.body, "Hello")
    }

    func testDuplicateMessageRejected() {
        let store = makeStore()
        let packet = Packet(type: .chat, origin: "Alice", payload: "Hello")
        let record = MessageRecord(from: packet)

        XCTAssertTrue(store.storeMessage(record))
        XCTAssertFalse(store.storeMessage(record)) // duplicate
    }

    func testMessagesFilteredByRoom() {
        let store = makeStore()

        let p1 = Packet(type: .chat, origin: "A", room: "room1", payload: "msg1")
        let p2 = Packet(type: .chat, origin: "A", room: "room2", payload: "msg2")
        let p3 = Packet(type: .chat, origin: "A", room: "room1", payload: "msg3")

        store.storeMessage(MessageRecord(from: p1))
        store.storeMessage(MessageRecord(from: p2))
        store.storeMessage(MessageRecord(from: p3))

        let room1 = store.messagesForRoom("room1")
        let room2 = store.messagesForRoom("room2")

        XCTAssertEqual(room1.count, 2)
        XCTAssertEqual(room2.count, 1)
    }

    func testUpdateStatus() {
        let store = makeStore()
        let packet = Packet(type: .chat, origin: "A", payload: "test")
        let record = MessageRecord(from: packet, status: .pending)
        store.storeMessage(record)

        store.updateStatus(packet.id, to: .delivered)

        let messages = store.messagesForRoom("meshchat")
        XCTAssertEqual(messages.first?.status, .delivered)
    }

    func testMessagesSortedByTimestamp() {
        let store = makeStore()

        let p1 = Packet(type: .chat, origin: "A", room: "r", timestamp: 3000, payload: "third")
        let p2 = Packet(type: .chat, origin: "A", room: "r", timestamp: 1000, payload: "first")
        let p3 = Packet(type: .chat, origin: "A", room: "r", timestamp: 2000, payload: "second")

        store.storeMessage(MessageRecord(from: p1))
        store.storeMessage(MessageRecord(from: p2))
        store.storeMessage(MessageRecord(from: p3))

        let messages = store.messagesForRoom("r")
        XCTAssertEqual(messages.map(\.body), ["first", "second", "third"])
    }

    // MARK: - Outbox

    func testOutboxAddAndRetrieve() {
        let store = makeStore()
        let packet = Packet(type: .chat, origin: "A", payload: "retry me")
        let entry = OutboxEntry(packet: packet, nextRetryAt: Date.distantPast)

        store.addToOutbox(entry)

        let pending = store.pendingOutboxEntries()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending.first?.packet.payload, "retry me")
    }

    func testOutboxRemove() {
        let store = makeStore()
        let packet = Packet(type: .chat, origin: "A", payload: "test")
        store.addToOutbox(OutboxEntry(packet: packet, nextRetryAt: Date.distantPast))

        store.removeFromOutbox(packet.id)

        XCTAssertEqual(store.pendingOutboxEntries().count, 0)
    }

    func testOutboxMarkRetried() {
        let store = makeStore()
        let packet = Packet(type: .chat, origin: "A", payload: "test")
        store.addToOutbox(OutboxEntry(packet: packet, nextRetryAt: Date.distantPast))

        store.markRetried(packet.id)

        // After retry, nextRetryAt should be in the future
        let pending = store.pendingOutboxEntries(now: Date())
        XCTAssertEqual(pending.count, 0) // not yet ready for retry
    }

    func testOutboxCount() {
        let store = makeStore()
        XCTAssertEqual(store.outboxCount, 0)

        store.addToOutbox(OutboxEntry(packet: Packet(type: .chat, origin: "A", payload: "1")))
        store.addToOutbox(OutboxEntry(packet: Packet(type: .chat, origin: "A", payload: "2")))

        XCTAssertEqual(store.outboxCount, 2)
    }

    // MARK: - Peers

    func testUpsertAndRetrievePeers() {
        let store = makeStore()
        let peer = PeerRecord(id: "peer1", nickname: "Alice", isConnected: true)
        store.upsertPeer(peer)

        let peers = store.allPeers()
        XCTAssertEqual(peers.count, 1)
        XCTAssertEqual(peers.first?.nickname, "Alice")
        XCTAssertTrue(peers.first?.isConnected ?? false)
    }

    func testMarkPeerDisconnected() {
        let store = makeStore()
        store.upsertPeer(PeerRecord(id: "p1", nickname: "Bob", isConnected: true))
        store.markPeerDisconnected("p1")

        let peers = store.allPeers()
        XCTAssertFalse(peers.first?.isConnected ?? true)
    }

    // MARK: - Persistence

    func testPersistenceRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MeshStoreTest-\(UUID().uuidString)")

        // Write
        let store1 = MessageStore(persistenceDirectory: tmpDir)
        let packet = Packet(type: .chat, origin: "A", room: "r", payload: "persist me")
        store1.storeMessage(MessageRecord(from: packet))
        store1.markSeen(packet.id)
        store1.upsertPeer(PeerRecord(id: "p", nickname: "Nick"))
        store1.saveToDisk()

        // Read back
        let store2 = MessageStore(persistenceDirectory: tmpDir)
        XCTAssertTrue(store2.hasSeen(packet.id))
        XCTAssertEqual(store2.messagesForRoom("r").count, 1)
        XCTAssertEqual(store2.allPeers().first?.nickname, "Nick")

        // Cleanup
        try? FileManager.default.removeItem(at: tmpDir)
    }

    // MARK: - Outbox backoff

    func testOutboxBackoffGrows() {
        var entry = OutboxEntry(packet: Packet(type: .chat, origin: "A", payload: "test"))
        let first = entry.nextBackoff()
        entry.retries = 3
        let later = entry.nextBackoff()
        XCTAssertGreaterThan(later, first)
    }

    func testOutboxBackoffCapped() {
        var entry = OutboxEntry(packet: Packet(type: .chat, origin: "A", payload: "test"))
        entry.retries = 100
        let backoff = entry.nextBackoff()
        XCTAssertLessThanOrEqual(backoff, 300)
    }
}
