import Darwin
import Foundation

/// A warm process never unlinks a SwiftData store. Deletion resumes only before any store opens next launch.
@MainActor final class JournalDeletion {
    enum Failure: Error { case invalid }
    struct Marker: Codable { let version: Int; let keyID: UUID; let authentication: Data }
    let root: URL
    let service: String
    let keys: any JournalKeyAccess
    let proofKeys: any JournalKeyAccess
    init(root: URL, service: String, keys: any JournalKeyAccess, proofKeys: (any JournalKeyAccess)? = nil) {
        self.root = root; self.service = service; self.keys = keys
        self.proofKeys = proofKeys ?? DeviceKeyStore(service: service + ".ownership.delete")
    }
    var markerURL: URL { root.deletingLastPathComponent().appendingPathComponent("." + root.lastPathComponent + ".sulat-deletion.json") }
    func isPending() throws -> Bool {
        var info = stat()
        if lstat(markerURL.path, &info) != 0 { guard errno == ENOENT else { throw Failure.invalid }; return false }
        guard info.st_mode & S_IFMT == S_IFREG else { throw Failure.invalid }; return true
    }
    private var stableRootPath: String {
        // Resolve the surviving parent, not the disappearing library: /var aliases can change after removal.
        root.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent(root.lastPathComponent).path
    }
    private func aad(version: Int, path: String) -> Data { Data(("sulat.local-deletion/\(version)/" + service + "/" + path).utf8) }
    func request() async throws {
        let old = try? marker()
        let id = UUID(), bytes = SecurityKeyring.Material().maintenance
        try await proofKeys.insert(bytes, id: id, access: .passcode)
        var saved = false
        defer { if !saved { try? proofKeys.remove(id) } }
        let proof = try await proofKeys.read(id, reason: "Authorize deletion of all local Sulat journals after restart", interaction: true)
        try Task.checkCancellation(); guard proof == bytes else { throw Failure.invalid }
        let marker = try Marker(version: 2, keyID: id, authentication: SecurityKeyring.seal(Data(), key: bytes, aad: aad(version: 2, path: stableRootPath)))
        // This fixed sibling marker survives removal of the journal directory itself.
        let temporary = markerURL.deletingLastPathComponent().appendingPathComponent(".deletion-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try JSONEncoder().encode(marker).write(to: temporary, options: [.atomic, .completeFileProtection])
        let handle = try FileHandle(forWritingTo: temporary); defer { try? handle.close() }; try handle.synchronize()
        guard Darwin.rename(temporary.path, markerURL.path) == 0 else { throw Failure.invalid }
        try JournalGenerationStage.synchronize(root.deletingLastPathComponent()); saved = true
        if let old { try? proofKeys.remove(old.keyID) }
    }
    private func marker() throws -> Marker {
        guard try isPending() else { throw Failure.invalid }
        let value = try JSONDecoder().decode(Marker.self, from: JournalGenerationStage.readMetadata(markerURL))
        guard [1, 2].contains(value.version), value.authentication.count == 28 else { throw Failure.invalid }; return value
    }
    private func authenticate(_ reason: String) async throws -> Marker {
        let marker = try marker()
        let proof = try await proofKeys.read(marker.keyID, reason: reason, interaction: true)
        try Task.checkCancellation()
        let paths = marker.version == 2 ? [stableRootPath] : [stableRootPath, root.standardizedFileURL.path, root.path]
        guard paths.contains(where: { (try? SecurityKeyring.open(marker.authentication, key: proof, aad: aad(version: marker.version, path: $0))) == Data() }) else { throw Failure.invalid }
        return marker
    }
    func cancel() async throws {
        let marker = try await authenticate("Cancel the pending local journal deletion")
        try FileManager.default.removeItem(at: markerURL); try JournalGenerationStage.synchronize(root.deletingLastPathComponent())
        try proofKeys.remove(marker.keyID)
    }
    /// The caller must establish cold-process ownership before invoking this method.
    func finishAtColdLaunch() async throws {
        let marker = try await authenticate("Permanently delete the previously confirmed local journals")
        guard root.isFileURL else { throw Failure.invalid }
        var info = stat()
        if lstat(root.path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFDIR else { throw Failure.invalid }
        } else { guard errno == ENOENT else { throw Failure.invalid } }
        let folder = root
        try await JournalBackground.run {
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        }
        try await keys.removeAll()
        try FileManager.default.removeItem(at: markerURL); try JournalGenerationStage.synchronize(root.deletingLastPathComponent())
        try proofKeys.remove(marker.keyID)
    }
}
