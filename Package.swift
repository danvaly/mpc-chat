// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MPCChat",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "MPCChat",
            targets: ["MeshTransport", "MeshProtocol", "RelayEngine", "MessageStore"]
        )
    ],
    targets: [
        // Core transport layer wrapping Multipeer Connectivity
        .target(
            name: "MeshTransport",
            dependencies: ["MeshProtocol"],
            path: "Sources/MeshTransport"
        ),
        // Packet format, encoding/decoding, versioning
        .target(
            name: "MeshProtocol",
            path: "Sources/MeshProtocol"
        ),
        // Relay engine: flooding, TTL, dedupe, jitter, rate limiting
        .target(
            name: "RelayEngine",
            dependencies: ["MeshProtocol", "MeshTransport", "MessageStore"],
            path: "Sources/RelayEngine"
        ),
        // Persistence: messages, seen cache, outbox, peers
        .target(
            name: "MessageStore",
            dependencies: ["MeshProtocol"],
            path: "Sources/MessageStore"
        ),
        // Tests
        .testTarget(
            name: "MeshProtocolTests",
            dependencies: ["MeshProtocol"],
            path: "Tests/MeshProtocolTests"
        ),
        .testTarget(
            name: "RelayEngineTests",
            dependencies: ["RelayEngine", "MeshTransport", "MeshProtocol", "MessageStore"],
            path: "Tests/RelayEngineTests"
        ),
        .testTarget(
            name: "MessageStoreTests",
            dependencies: ["MessageStore", "MeshProtocol"],
            path: "Tests/MessageStoreTests"
        )
    ]
)
