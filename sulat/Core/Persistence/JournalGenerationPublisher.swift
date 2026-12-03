import Darwin
import CryptoKit
import Foundation

/// One authenticated selector and an OS-level nonblocking lock serialize generation activation.
/// The caller must hold its library mutation barrier throughout preparation/publication.
@MainActor final class JournalGenerationPublisher {
    enum Failure: Error { case busy, stale, invalid, pending }
    enum Phase: String, Codable { case selected, verified, complete }
    enum Checkpoint: CaseIterable { case selected, verified, keysRetired, complete }
    struct Selection: Codable {
        let version: Int
        let libraryID: UUID
        let generationID: UUID
        let keyID: UUID
        let retiringIDs: Set<UUID>
        let phase: Phase
        let authentication: Data
    }
    let root: URL
    struct SelectorStamp: Equatable, Sendable {
        let device: UInt64; let inode: UInt64; let mode: UInt32; let size: Int64
        let seconds: Int64; let nanoseconds: Int64; let digest: Data?
    }
    init(root: URL) { self.root = root }
    func directory(_ generation: UUID) -> URL {
        root.appendingPathComponent("generations", isDirectory: true).appendingPathComponent(generation.uuidString, isDirectory: true)
    }
    func currentBytes() throws -> Data? {
        let url = root.appendingPathComponent("active.json")
        var info = stat()
        if lstat(url.path, &info) != 0 {
            guard errno == ENOENT else { throw Failure.invalid }
            var established = stat()
            guard lstat(root.appendingPathComponent("security-established").path, &established) != 0, errno == ENOENT else { throw Failure.invalid }
            return nil
        }
        guard info.st_mode & S_IFMT == S_IFREG else { throw Failure.invalid }
        return try JournalGenerationStage.readMetadata(url)
    }
    func selection() throws -> Selection? {
        guard let bytes = try currentBytes() else { return nil }
        let value = try JSONDecoder().decode(Selection.self, from: bytes)
        guard value.version == 1, value.retiringIDs.count <= 256, !value.retiringIDs.contains(value.keyID), value.authentication.count == 28 else { throw Failure.invalid }
        return value
    }
    func selectorStamp() throws -> SelectorStamp? {
        let url = root.appendingPathComponent("active.json")
        var info = stat()
        if lstat(url.path, &info) != 0 { guard errno == ENOENT else { throw Failure.invalid }; return nil }
        let digest: Data?
        if info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0, info.st_size <= 65_536 {
            digest = try Data(SHA256.hash(data: JournalGenerationStage.readMetadata(url)))
        } else { digest = nil }
        return SelectorStamp(device: UInt64(truncatingIfNeeded: info.st_dev), inode: UInt64(info.st_ino), mode: UInt32(info.st_mode), size: Int64(info.st_size),
                             seconds: Int64(info.st_mtimespec.tv_sec), nanoseconds: Int64(info.st_mtimespec.tv_nsec), digest: digest)
    }
    /// Only the explicit replacement-restore path may supersede an unreadable selector. Previous ciphertext is retained.
    func replaceFromBackup(ring: SecurityKeyring, material: SecurityKeyring.Material, expected: SelectorStamp?, retiringIDs: Set<UUID>, retire: (UUID) throws -> Void) async throws {
        try await locked {
            guard try selectorStamp() == expected else { throw Failure.stale }
            guard retiringIDs.count <= 256, retiringIDs.isDisjoint(with: [ring.ordinaryID, ring.protectedID, ring.maintenanceID]) else { throw Failure.invalid }
            _ = try await JournalGenerationStage.verifyAsync(directory: directory(ring.generationID), libraryID: ring.libraryID, generationID: ring.generationID,
                                                            ordinaryKey: material.ordinary, protectedKey: material.protected, maintenanceKey: material.maintenance)
            try Task.checkCancellation()
            if let expected, expected.mode & UInt32(S_IFMT) == UInt32(S_IFDIR) {
                let quarantine = root.appendingPathComponent("retained-selector-" + UUID().uuidString)
                guard Darwin.rename(root.appendingPathComponent("active.json").path, quarantine.path) == 0 else { throw Failure.invalid }
                try JournalGenerationStage.synchronize(root)
            }
            try write(ring: ring, phase: .selected, retiringIDs: retiringIDs, key: material.ordinary)
            try await finish(key: material.ordinary, protectedKey: material.protected, maintenanceKey: material.maintenance, retire: retire, checkpoint: { _ in })
        }
    }
    func keyring() throws -> SecurityKeyring? {
        guard let value = try selection() else { return nil }
        let ring = try JSONDecoder().decode(SecurityKeyring.self, from: JournalGenerationStage.readMetadata(directory(value.generationID).appendingPathComponent("keyring.json")))
        guard ring.libraryID == value.libraryID, ring.generationID == value.generationID, ring.ordinaryID == value.keyID else { throw Failure.invalid }
        try ring.validate()
        return ring
    }
    func active(ordinaryKey: Data) throws -> (SecurityKeyring, URL) {
        guard let value = try selection(), value.phase == .complete, let ring = try keyring() else { throw Failure.pending }
        try authenticate(value, key: ordinaryKey); try ring.verify(ordinaryKey: ordinaryKey)
        return (ring, directory(value.generationID))
    }
    func publish(ring: SecurityKeyring, ordinaryKey: Data, protectedKey: Data? = nil, maintenanceKey: Data? = nil, expectedActive: Data?, retiringIDs: Set<UUID>,
                 retire: (UUID) throws -> Void, checkpoint: (Checkpoint) throws -> Void = { _ in }) async throws {
        try await locked {
            guard try currentBytes() == expectedActive else { throw Failure.stale }
            guard retiringIDs.count <= 256, retiringIDs.isDisjoint(with: [ring.ordinaryID, ring.protectedID, ring.maintenanceID]) else { throw Failure.invalid }
            _ = try await JournalGenerationStage.verifyAsync(directory: directory(ring.generationID), libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: ordinaryKey, protectedKey: protectedKey, maintenanceKey: maintenanceKey)
            try Task.checkCancellation()
            try write(ring: ring, phase: .selected, retiringIDs: retiringIDs, key: ordinaryKey)
            try checkpoint(.selected)
            try await finish(key: ordinaryKey, protectedKey: protectedKey, maintenanceKey: maintenanceKey, retire: retire, checkpoint: checkpoint)
        }
    }
    func resume(ordinaryKey: Data, protectedKey: Data? = nil, maintenanceKey: Data? = nil, retire: (UUID) throws -> Void,
                checkpoint: (Checkpoint) throws -> Void = { _ in }) async throws {
        try await locked { try await finish(key: ordinaryKey, protectedKey: protectedKey, maintenanceKey: maintenanceKey, retire: retire, checkpoint: checkpoint) }
    }
    private func finish(key: Data, protectedKey: Data?, maintenanceKey: Data?, retire: (UUID) throws -> Void, checkpoint: (Checkpoint) throws -> Void) async throws {
        guard let value = try selection(), let ring = try keyring() else { throw Failure.pending }
        try authenticate(value, key: key); try ring.verify(ordinaryKey: key)
        guard value.retiringIDs.isDisjoint(with: [ring.ordinaryID, ring.protectedID, ring.maintenanceID]) else { throw Failure.invalid }
        if value.phase == .selected {
            _ = try await JournalGenerationStage.verifyAsync(directory: directory(ring.generationID), libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: key, protectedKey: protectedKey, maintenanceKey: maintenanceKey)
            try write(ring: ring, phase: .verified, retiringIDs: value.retiringIDs, key: key)
            try checkpoint(.verified)
        }
        if value.phase != .complete {
            _ = try await JournalGenerationStage.verifyAsync(directory: directory(ring.generationID), libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: key, protectedKey: protectedKey, maintenanceKey: maintenanceKey)
            try markEstablished()
            // remove is idempotent; a retry after partial retirement must finish forward, never reopen the old bypass.
            for id in value.retiringIDs.sorted(by: { $0.uuidString < $1.uuidString }) { try Task.checkCancellation(); try retire(id) }
            try checkpoint(.keysRetired)
            try write(ring: ring, phase: .complete, retiringIDs: value.retiringIDs, key: key)
            try checkpoint(.complete)
        }
        _ = try active(ordinaryKey: key)
    }
    private func markEstablished() throws {
        let url = root.appendingPathComponent("security-established"), bytes = Data("sulat.security-established/1".utf8)
        if FileManager.default.fileExists(atPath: url.path) {
            guard try JournalGenerationStage.readMetadata(url) == bytes else { throw Failure.invalid }
            return
        }
        try bytes.write(to: url, options: [.atomic, .completeFileProtection])
        let handle = try FileHandle(forWritingTo: url); defer { try? handle.close() }
        try handle.synchronize(); try JournalGenerationStage.synchronize(root)
    }
    private func write(ring: SecurityKeyring, phase: Phase, retiringIDs: Set<UUID>, key: Data) throws {
        let unsigned = Selection(version: 1, libraryID: ring.libraryID, generationID: ring.generationID, keyID: ring.ordinaryID,
                                 retiringIDs: retiringIDs, phase: phase, authentication: Data())
        let value = try Selection(version: 1, libraryID: ring.libraryID, generationID: ring.generationID, keyID: ring.ordinaryID,
                                  retiringIDs: retiringIDs, phase: phase, authentication: SecurityKeyring.seal(Data(), key: key, aad: aad(unsigned)))
        let url = root.appendingPathComponent("active.json")
        let temporary = root.appendingPathComponent(".selector-" + UUID().uuidString)
        let descriptor = Darwin.open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw Failure.invalid }
        defer { Darwin.close(descriptor); try? FileManager.default.removeItem(at: temporary) }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: temporary.path)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        try handle.write(contentsOf: JSONEncoder().encode(value)); try handle.synchronize()
        guard Darwin.rename(temporary.path, url.path) == 0 else { throw Failure.invalid }
        try JournalGenerationStage.synchronize(root)
    }
    private func authenticate(_ value: Selection, key: Data) throws {
        guard try SecurityKeyring.open(value.authentication, key: key, aad: aad(value)).isEmpty else { throw Failure.invalid }
    }
    private func aad(_ value: Selection) -> Data {
        var bytes = Data("sulat.generation-selector/1/\(value.libraryID.uuidString)/\(value.generationID.uuidString)/\(value.keyID.uuidString)/\(value.phase.rawValue)/".utf8)
        for id in value.retiringIDs.sorted(by: { $0.uuidString < $1.uuidString }) { bytes.append(contentsOf: id.uuidString.utf8); bytes.append(0) }
        return bytes
    }
    private func locked<T>(_ operation: () async throws -> T) async throws -> T {
        guard root.standardizedFileURL.path == root.resolvingSymlinksInPath().path else { throw Failure.invalid }
        let descriptor = Darwin.open(root.appendingPathComponent(".generation-lock").path, O_RDWR | O_CREAT | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw Failure.invalid }
        defer { Darwin.close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw Failure.busy }
        defer { _ = flock(descriptor, LOCK_UN) }
        return try await operation()
    }
}
