import Foundation
import Combine
import MeshProtocol
import MeshTransport
import MessageStore
import RelayEngine

/// Main view model bridging the relay engine to SwiftUI.
@MainActor
public final class MeshViewModel: ObservableObject {

    // MARK: - Published state

    @Published public var messages: [MessageRecord] = []
    @Published public var peers: [PeerRecord] = []
    @Published public var connectedCount: Int = 0
    @Published public var isRunning: Bool = false
    @Published public var nickname: String {
        didSet {
            UserDefaults.standard.set(nickname, forKey: "mesh_nickname")
        }
    }
    @Published public var currentRoom: String = "meshchat"
    @Published public var bluetoothWarning: Bool = false
    @Published public var wifiWarning: Bool = false

    // MARK: - Engine

    private var engine: RelayEngine?
    private let storeDirectory: URL?

    // MARK: - Init

    public init() {
        let saved = UserDefaults.standard.string(forKey: "mesh_nickname")
        self.nickname = saved ?? "User-\(String(Int.random(in: 1000...9999)))"

        // Persistence directory
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            self.storeDirectory = docs.appendingPathComponent("MeshStore", isDirectory: true)
        } else {
            self.storeDirectory = nil
        }
    }

    // MARK: - Lifecycle

    public func startMesh() {
        guard engine == nil else { return }

        let store = MessageStore(persistenceDirectory: storeDirectory)

        #if canImport(MultipeerConnectivity)
        let transport = MultipeerTransport(displayName: nickname)
        #else
        // Fallback for macOS tests / previews
        let transport = MockTransport(displayName: nickname)
        #endif

        let relay = RelayEngine(transport: transport, store: store)
        relay.delegate = self
        relay.start()

        self.engine = relay
        self.isRunning = true
        self.messages = store.messagesForRoom(currentRoom)
        self.peers = store.allPeers()
        self.connectedCount = relay.connectedPeerCount
    }

    public func stopMesh() {
        engine?.stop()
        engine = nil
        isRunning = false
        connectedCount = 0
    }

    // MARK: - Actions

    public func sendMessage(_ text: String) {
        guard let engine, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        engine.sendBroadcast(text, room: currentRoom)
    }

    public func sendDirectMessage(_ text: String, to target: String) {
        guard let engine, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        engine.sendDirectMessage(text, to: target, room: currentRoom)
    }
}

// MARK: - RelayEngineDelegate

extension MeshViewModel: RelayEngineDelegate {

    nonisolated public func engine(_ engine: RelayEngine, didReceiveMessage record: MessageRecord) {
        Task { @MainActor in
            // Avoid duplicates in the view
            if !self.messages.contains(where: { $0.id == record.id }) {
                self.messages.append(record)
                self.messages.sort { $0.timestamp < $1.timestamp }
            }
        }
    }

    nonisolated public func engine(_ engine: RelayEngine, didReceiveAck messageID: UUID) {
        Task { @MainActor in
            if let idx = self.messages.firstIndex(where: { $0.id == messageID }) {
                self.messages[idx].status = .delivered
            }
        }
    }

    nonisolated public func engine(_ engine: RelayEngine, peersDidChange peers: [PeerRecord]) {
        Task { @MainActor in
            self.peers = peers
        }
    }

    nonisolated public func engineDidUpdateStatus(_ engine: RelayEngine) {
        Task { @MainActor in
            self.connectedCount = engine.connectedPeerCount
            self.isRunning = engine.isRunning
        }
    }
}
