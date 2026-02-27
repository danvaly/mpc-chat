import Foundation
import MeshProtocol

/// Thread-safe in-memory message store with persistence to JSON files.
///
/// In v1 we use simple JSON file persistence. This can be swapped for
/// CoreData or SQLite in a later phase without changing the public API.
public final class MessageStore: @unchecked Sendable {

    // MARK: - Storage

    private let lock = NSLock()
    private var messages: [UUID: MessageRecord] = [:]
    private var seenIDs: Set<UUID> = []
    private var outbox: [UUID: OutboxEntry] = [:]
    private var peers: [String: PeerRecord] = [:]
    private let storeURL: URL?

    /// Maximum number of seen IDs to keep (LRU eviction by insertion order).
    private let maxSeenIDs = 10_000
    private var seenOrder: [UUID] = []

    // MARK: - Init

    /// - Parameter persistenceDirectory: directory for JSON files, or nil for ephemeral (tests).
    public init(persistenceDirectory: URL? = nil) {
        self.storeURL = persistenceDirectory
        if let dir = persistenceDirectory {
            loadFromDisk(directory: dir)
        }
    }

    // MARK: - Seen cache

    /// Returns `true` if this packet ID has been seen before.
    public func hasSeen(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return seenIDs.contains(id)
    }

    /// Mark a packet ID as seen.
    public func markSeen(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        guard !seenIDs.contains(id) else { return }
        seenIDs.insert(id)
        seenOrder.append(id)
        // Evict oldest if over capacity.
        while seenOrder.count > maxSeenIDs {
            let old = seenOrder.removeFirst()
            seenIDs.remove(old)
        }
    }

    // MARK: - Messages

    /// Store a message record. Returns `false` if already exists.
    @discardableResult
    public func storeMessage(_ record: MessageRecord) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard messages[record.id] == nil else { return false }
        messages[record.id] = record
        return true
    }

    /// Get all messages for a room, sorted by timestamp.
    public func messagesForRoom(_ room: String) -> [MessageRecord] {
        lock.lock()
        defer { lock.unlock() }
        return messages.values
            .filter { $0.room == room }
            .sorted { $0.timestamp < $1.timestamp }
    }

    /// Get all stored messages.
    public func allMessages() -> [MessageRecord] {
        lock.lock()
        defer { lock.unlock() }
        return Array(messages.values).sorted { $0.timestamp < $1.timestamp }
    }

    /// Update the delivery status of a message.
    public func updateStatus(_ id: UUID, to status: DeliveryStatus) {
        lock.lock()
        defer { lock.unlock() }
        messages[id]?.status = status
    }

    // MARK: - Outbox

    /// Add a packet to the outbox for retry.
    public func addToOutbox(_ entry: OutboxEntry) {
        lock.lock()
        defer { lock.unlock() }
        outbox[entry.id] = entry
    }

    /// Remove a successfully delivered packet from the outbox.
    public func removeFromOutbox(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        outbox.removeValue(forKey: id)
    }

    /// Get all outbox entries ready for retry.
    public func pendingOutboxEntries(now: Date = Date()) -> [OutboxEntry] {
        lock.lock()
        defer { lock.unlock() }
        return outbox.values
            .filter { $0.nextRetryAt <= now && $0.retries < OutboxEntry.maxRetries }
            .sorted { $0.nextRetryAt < $1.nextRetryAt }
    }

    /// Increment retry count and update next retry time.
    public func markRetried(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        guard var entry = outbox[id] else { return }
        entry.retries += 1
        entry.nextRetryAt = Date().addingTimeInterval(entry.nextBackoff())
        outbox[id] = entry
    }

    /// Number of entries currently in the outbox.
    public var outboxCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return outbox.count
    }

    // MARK: - Peers

    /// Record a peer sighting.
    public func upsertPeer(_ record: PeerRecord) {
        lock.lock()
        defer { lock.unlock() }
        peers[record.id] = record
    }

    /// Mark a peer as disconnected.
    public func markPeerDisconnected(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        peers[id]?.isConnected = false
    }

    /// Get all known peers.
    public func allPeers() -> [PeerRecord] {
        lock.lock()
        defer { lock.unlock() }
        return Array(peers.values)
    }

    // MARK: - Persistence

    /// Save current state to disk.
    public func saveToDisk() {
        guard let dir = storeURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        lock.lock()
        let msgData = try? encoder.encode(Array(messages.values))
        let seenData = try? encoder.encode(Array(seenIDs))
        let outboxData = try? encoder.encode(Array(outbox.values))
        let peerData = try? encoder.encode(Array(peers.values))
        lock.unlock()

        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = msgData { try? d.write(to: dir.appendingPathComponent("messages.json")) }
        if let d = seenData { try? d.write(to: dir.appendingPathComponent("seen.json")) }
        if let d = outboxData { try? d.write(to: dir.appendingPathComponent("outbox.json")) }
        if let d = peerData { try? d.write(to: dir.appendingPathComponent("peers.json")) }
    }

    private func loadFromDisk(directory dir: URL) {
        let decoder = JSONDecoder()

        if let data = try? Data(contentsOf: dir.appendingPathComponent("messages.json")),
           let records = try? decoder.decode([MessageRecord].self, from: data) {
            for r in records { messages[r.id] = r }
        }
        if let data = try? Data(contentsOf: dir.appendingPathComponent("seen.json")),
           let ids = try? decoder.decode([UUID].self, from: data) {
            seenIDs = Set(ids)
            seenOrder = ids
        }
        if let data = try? Data(contentsOf: dir.appendingPathComponent("outbox.json")),
           let entries = try? decoder.decode([OutboxEntry].self, from: data) {
            for e in entries { outbox[e.id] = e }
        }
        if let data = try? Data(contentsOf: dir.appendingPathComponent("peers.json")),
           let records = try? decoder.decode([PeerRecord].self, from: data) {
            for r in records { peers[r.id] = r }
        }
    }
}
