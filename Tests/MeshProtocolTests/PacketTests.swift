import XCTest
@testable import MeshProtocol

final class PacketTests: XCTestCase {

    // MARK: - Construction

    func testDefaultPacketCreation() {
        let packet = Packet(type: .chat, origin: "Alice", payload: "Hello")

        XCTAssertEqual(packet.version, .v1)
        XCTAssertEqual(packet.type, .chat)
        XCTAssertEqual(packet.origin, "Alice")
        XCTAssertEqual(packet.target, Packet.broadcastTarget)
        XCTAssertEqual(packet.room, "meshchat")
        XCTAssertEqual(packet.ttl, Packet.defaultTTL)
        XCTAssertEqual(packet.payload, "Hello")
        XCTAssertNil(packet.signature)
        XCTAssertTrue(packet.isBroadcast)
    }

    func testDirectMessagePacket() {
        let packet = Packet(type: .chat, origin: "Alice", target: "Bob", payload: "Hi Bob")

        XCTAssertEqual(packet.target, "Bob")
        XCTAssertFalse(packet.isBroadcast)
    }

    func testCustomTTL() {
        let packet = Packet(type: .chat, origin: "Alice", ttl: 10, payload: "far")
        XCTAssertEqual(packet.ttl, 10)
    }

    func testTimestampIsReasonable() {
        let before = UInt64(Date().timeIntervalSince1970 * 1000)
        let packet = Packet(type: .chat, origin: "Alice", payload: "test")
        let after = UInt64(Date().timeIntervalSince1970 * 1000)

        XCTAssertGreaterThanOrEqual(packet.timestamp, before)
        XCTAssertLessThanOrEqual(packet.timestamp, after)
    }

    // MARK: - Encoding / Decoding

    func testRoundTripEncoding() throws {
        let original = Packet(
            type: .chat,
            origin: "Alice",
            target: "Bob",
            room: "testroom",
            ttl: 3,
            payload: "Hello World"
        )

        let data = try PacketCoder.encode(original)
        let decoded = try PacketCoder.decode(data)

        XCTAssertEqual(original, decoded)
    }

    func testStringRoundTrip() throws {
        let original = Packet(type: .ack, origin: "Bob", payload: UUID().uuidString)

        let str = try PacketCoder.encodeToString(original)
        let decoded = try PacketCoder.decodeFromString(str)

        XCTAssertEqual(original, decoded)
    }

    func testEncodedSizeIsSmall() throws {
        let packet = Packet(
            type: .chat,
            origin: "Alice",
            target: Packet.broadcastTarget,
            room: "meshchat",
            payload: "This is a test message with some content."
        )

        let data = try PacketCoder.encode(packet)
        // Should be well under 4KB
        XCTAssertLessThan(data.count, 4096)
    }

    func testAllPacketTypes() throws {
        for packetType in [PacketType.chat, .ack, .hello, .peerInfo] {
            let packet = Packet(type: packetType, origin: "test", payload: "data")
            let data = try PacketCoder.encode(packet)
            let decoded = try PacketCoder.decode(data)
            XCTAssertEqual(decoded.type, packetType)
        }
    }

    func testInvalidDataDecoding() {
        let garbage = Data("not json".utf8)
        XCTAssertThrowsError(try PacketCoder.decode(garbage))
    }

    // MARK: - TTL mutation

    func testTTLDecrement() {
        var packet = Packet(type: .chat, origin: "Alice", ttl: 5, payload: "test")
        packet.ttl -= 1
        XCTAssertEqual(packet.ttl, 4)
    }

    // MARK: - Equatable

    func testEqualPackets() {
        let id = UUID()
        let ts: UInt64 = 1000000
        let a = Packet(id: id, type: .chat, origin: "A", timestamp: ts, payload: "hi")
        let b = Packet(id: id, type: .chat, origin: "A", timestamp: ts, payload: "hi")
        XCTAssertEqual(a, b)
    }

    func testUnequalPackets() {
        let a = Packet(type: .chat, origin: "A", payload: "hi")
        let b = Packet(type: .chat, origin: "B", payload: "hi")
        XCTAssertNotEqual(a, b)
    }
}
