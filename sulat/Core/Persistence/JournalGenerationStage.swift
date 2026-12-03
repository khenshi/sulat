import CryptoKit
import Darwin
import Foundation

/// Builds an isolated replacement. It never selects an active library, deletes a source or retires keys.
@MainActor enum JournalGenerationStage {
    enum Checkpoint: CaseIterable { case directoryCreated, recordsSaved, recordsVerified, completionWritten }
    enum Failure: Error { case invalidDestination, incomplete, mismatchedSnapshot }
    private struct Completion: Codable, Sendable {
        let version: Int
        let libraryID: UUID
        let generationID: UUID
        let keyID: UUID
        let count: Int
        let digest: Data
        let mediaDigest: Data
        let retentionDigest: Data?
        var privacy: JournalPrivacyReset?
    }

    static func prepare(documents: [JournalDocument], directory: URL, ring: SecurityKeyring, ordinaryKey: Data, mediaSource: URL? = nil, protectedKey: Data? = nil,
                        checkpoint: (Checkpoint) throws -> Void = { _ in }) throws {
        try ring.verify(ordinaryKey: ordinaryKey)
        try JournalLibrary.validate(documents)
        // The caller supplies a new child of an owned staging root. Existing generations are never overwritten.
        let parent = directory.deletingLastPathComponent()
        guard directory.isFileURL,
              parent.standardizedFileURL.path == parent.resolvingSymlinksInPath().path,
              directory.standardizedFileURL.path == directory.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        guard mkdir(directory.path, 0o700) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path)
        try checkpoint(.directoryCreated)
        if let mediaSource { try copyMedia(from: mediaSource, to: directory) }
        try JSONEncoder().encode(ring).write(to: directory.appendingPathComponent("keyring.json"), options: [.atomic, .completeFileProtection])
        let url = directory.appendingPathComponent("journal.store")
        let writer = try JournalRepository(url: url, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey))
        try writer.saveDocuments(documents)
        try checkpoint(.recordsSaved)
        let reader = try JournalRepository(url: url, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey), allowsSave: false)
        let reopened = try reader.documents()
        try JournalLibrary.validate(reopened)
        guard ordered(reopened) == ordered(documents) else { throw Failure.mismatchedSnapshot }
        try validateMedia(reopened, directory: directory, ring: ring, ordinaryKey: ordinaryKey, protectedKey: protectedKey)
        let completion = try Completion(version: 2, libraryID: ring.libraryID, generationID: ring.generationID,
                                        keyID: ring.ordinaryID, count: reopened.count, digest: reader.encryptedSnapshotDigest(), mediaDigest: mediaDigest(directory), retentionDigest: nil)
        try checkpoint(.recordsVerified)
        try persist(completion, directory: directory, ring: ring, ordinaryKey: ordinaryKey)
        _ = try verify(directory: directory, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: ordinaryKey, protectedKey: protectedKey)
        try checkpoint(.completionWritten)
    }

    static func verify(directory: URL, libraryID: UUID, generationID: UUID, ordinaryKey: Data, protectedKey: Data? = nil, maintenanceKey: Data? = nil) throws -> [JournalDocument] {
        guard directory.standardizedFileURL.path == directory.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        let ring = try JSONDecoder().decode(SecurityKeyring.self, from: readMetadata(directory.appendingPathComponent("keyring.json")))
        guard ring.libraryID == libraryID, ring.generationID == generationID else { throw Failure.incomplete }
        try ring.verify(ordinaryKey: ordinaryKey)
        let bytes = try SecurityKeyring.open(readMetadata(directory.appendingPathComponent("complete")), key: ordinaryKey, aad: aad(ring))
        let completion = try JSONDecoder().decode(Completion.self, from: bytes)
        guard completion.version == 2, completion.libraryID == libraryID, completion.generationID == generationID,
              completion.keyID == ring.ordinaryID else { throw Failure.incomplete }
        let url = directory.appendingPathComponent("journal.store")
        for suffix in ["", "-wal", "-shm"] {
            let file = URL(fileURLWithPath: url.path + suffix)
            guard file.standardizedFileURL.path == file.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        }
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure.incomplete }
        let reader = try JournalRepository(url: url, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey), allowsSave: false)
        let documents = try reader.documents()
        try JournalLibrary.validate(documents)
        guard documents.count == completion.count, try reader.encryptedSnapshotDigest() == completion.digest else { throw Failure.mismatchedSnapshot }
        try verifyRetention(completion, directory: directory, ring: ring, maintenanceKey: maintenanceKey)
        guard try mediaDigest(directory) == completion.mediaDigest else { throw Failure.mismatchedSnapshot }
        try validateMedia(documents, directory: directory, ring: ring, ordinaryKey: ordinaryKey, protectedKey: protectedKey)
        return documents
    }

    static func prepareAsync(documents: [JournalDocument], directory: URL, ring: SecurityKeyring, ordinaryKey: Data,
                             mediaSource: URL? = nil, protectedKey: Data? = nil,
                             checkpoint: (Checkpoint) throws -> Void = { _ in }) async throws {
        try Task.checkCancellation(); try ring.verify(ordinaryKey: ordinaryKey); try JournalLibrary.validate(documents)
        let parent = directory.deletingLastPathComponent()
        guard directory.isFileURL, parent.standardizedFileURL.path == parent.resolvingSymlinksInPath().path,
              directory.standardizedFileURL.path == directory.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        guard mkdir(directory.path, 0o700) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path)
        try checkpoint(.directoryCreated)
        if let mediaSource { try await JournalBackground.run { try copyMedia(from: mediaSource, to: directory) } }
        try JSONEncoder().encode(ring).write(to: directory.appendingPathComponent("keyring.json"), options: [.atomic, .completeFileProtection])
        let url = directory.appendingPathComponent("journal.store")
        let writer = try JournalRepository(url: url, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey))
        for offset in stride(from: 0, to: documents.count, by: 100) {
            try Task.checkCancellation()
            try writer.saveDocuments(Array(documents[offset..<min(offset + 100, documents.count)]))
            await Task.yield()
        }
        // Empty libraries still need a durable SQLite store.
        if documents.isEmpty { try writer.saveDocuments([]) }
        try checkpoint(.recordsSaved)
        let reader = try JournalRepository(url: url, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey), allowsSave: false)
        let reopened = try await reader.loadDocuments()
        try JournalLibrary.validate(reopened)
        guard ordered(reopened) == ordered(documents) else { throw Failure.mismatchedSnapshot }
        let digest = try await reader.loadEncryptedSnapshotDigest()
        let media = try await JournalBackground.run {
            try validateMedia(reopened, directory: directory, ring: ring, ordinaryKey: ordinaryKey, protectedKey: protectedKey)
            return try mediaDigest(directory)
        }
        let completion = Completion(version: 2, libraryID: ring.libraryID, generationID: ring.generationID, keyID: ring.ordinaryID,
                                    count: reopened.count, digest: digest, mediaDigest: media, retentionDigest: nil)
        try checkpoint(.recordsVerified)
        try await JournalBackground.run { try persist(completion, directory: directory, ring: ring, ordinaryKey: ordinaryKey) }
        _ = try await verifyAsync(directory: directory, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: ordinaryKey, protectedKey: protectedKey)
        try checkpoint(.completionWritten)
    }
    static func verifyAsync(directory: URL, libraryID: UUID, generationID: UUID, ordinaryKey: Data, protectedKey: Data? = nil, maintenanceKey: Data? = nil) async throws -> [JournalDocument] {
        try Task.checkCancellation()
        guard directory.standardizedFileURL.path == directory.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        let ring = try JSONDecoder().decode(SecurityKeyring.self, from: readMetadata(directory.appendingPathComponent("keyring.json")))
        guard ring.libraryID == libraryID, ring.generationID == generationID else { throw Failure.incomplete }
        try ring.verify(ordinaryKey: ordinaryKey)
        let bytes = try SecurityKeyring.open(readMetadata(directory.appendingPathComponent("complete")), key: ordinaryKey, aad: aad(ring))
        let completion = try JSONDecoder().decode(Completion.self, from: bytes)
        guard completion.version == 2, completion.libraryID == libraryID, completion.generationID == generationID,
              completion.keyID == ring.ordinaryID else { throw Failure.incomplete }
        let url = directory.appendingPathComponent("journal.store")
        for suffix in ["", "-wal", "-shm"] {
            let file = URL(fileURLWithPath: url.path + suffix)
            guard file.standardizedFileURL.path == file.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        }
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure.incomplete }
        let reader = try JournalRepository(url: url, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey), allowsSave: false)
        let documents = try await reader.loadDocuments()
        try JournalLibrary.validate(documents)
        guard documents.count == completion.count, try await reader.loadEncryptedSnapshotDigest() == completion.digest else { throw Failure.mismatchedSnapshot }
        let media = try await JournalBackground.run {
            try validateMedia(documents, directory: directory, ring: ring, ordinaryKey: ordinaryKey, protectedKey: protectedKey)
            return try mediaDigest(directory)
        }
        try verifyRetention(completion, directory: directory, ring: ring, maintenanceKey: maintenanceKey)
        guard media == completion.mediaDigest else { throw Failure.mismatchedSnapshot }
        return documents
    }

    static func readRetention(_ directory: URL) throws -> Data? {
        let descriptor = Darwin.open(directory.appendingPathComponent("retention.json").path, O_RDONLY | O_NOFOLLOW)
        if descriptor < 0 { guard errno == ENOENT else { throw Failure.incomplete }; return nil }
        defer { Darwin.close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0, info.st_size <= 1024 * 1024 else { throw Failure.incomplete }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        let bytes = try handle.read(upToCount: Int(info.st_size) + 1) ?? Data()
        guard bytes.count == info.st_size else { throw Failure.incomplete }
        return bytes
    }
    static func attachRetention(_ contents: JournalRetainedKeys.Contents, directory: URL, ring: SecurityKeyring, material: SecurityKeyring.Material) throws {
        let data = try JournalRetainedKeys.seal(contents, ring: ring, maintenance: material.maintenance)
        _ = try JournalRetainedKeys.open(data, ring: ring, maintenance: material.maintenance)
        let bytes = try SecurityKeyring.open(readMetadata(directory.appendingPathComponent("complete")), key: material.ordinary, aad: aad(ring))
        let old = try JSONDecoder().decode(Completion.self, from: bytes)
        guard old.libraryID == ring.libraryID, old.generationID == ring.generationID, old.keyID == ring.ordinaryID else { throw Failure.incomplete }
        try data.write(to: directory.appendingPathComponent("retention.json"), options: [.atomic, .completeFileProtection])
        let handle = try FileHandle(forWritingTo: directory.appendingPathComponent("retention.json")); defer { try? handle.close() }
        try handle.synchronize()
        let next = Completion(version: old.version, libraryID: old.libraryID, generationID: old.generationID, keyID: old.keyID,
                              count: old.count, digest: old.digest, mediaDigest: old.mediaDigest, retentionDigest: Data(SHA256.hash(data: data)), privacy: old.privacy)
        try persist(next, directory: directory, ring: ring, ordinaryKey: material.ordinary)
    }
    private static func verifyRetention(_ completion: Completion, directory: URL, ring: SecurityKeyring, maintenanceKey: Data?) throws {
        let data = try readRetention(directory)
        if let expected = completion.retentionDigest {
            guard let data, let maintenanceKey, Data(SHA256.hash(data: data)) == expected else { throw Failure.incomplete }
            _ = try JournalRetainedKeys.open(data, ring: ring, maintenance: maintenanceKey)
        } else { guard data == nil else { throw Failure.incomplete } }
    }
    static func privacy(directory: URL, ring: SecurityKeyring, ordinaryKey: Data) throws -> JournalPrivacyReset {
        let bytes = try SecurityKeyring.open(readMetadata(directory.appendingPathComponent("complete")), key: ordinaryKey, aad: aad(ring))
        let completion = try JSONDecoder().decode(Completion.self, from: bytes)
        guard completion.version == 2, completion.libraryID == ring.libraryID, completion.generationID == ring.generationID, completion.keyID == ring.ordinaryID else { throw Failure.incomplete }
        return completion.privacy ?? JournalPrivacyReset()
    }
    static func attachPrivacy(_ privacy: JournalPrivacyReset, directory: URL, ring: SecurityKeyring, ordinaryKey: Data) throws {
        let bytes = try SecurityKeyring.open(readMetadata(directory.appendingPathComponent("complete")), key: ordinaryKey, aad: aad(ring))
        var completion = try JSONDecoder().decode(Completion.self, from: bytes)
        guard completion.libraryID == ring.libraryID, completion.generationID == ring.generationID, completion.keyID == ring.ordinaryID else { throw Failure.incomplete }
        completion.privacy = privacy
        try persist(completion, directory: directory, ring: ring, ordinaryKey: ordinaryKey)
    }
    static func retainedContents(directory: URL, ring: SecurityKeyring, material: SecurityKeyring.Material) throws -> JournalRetainedKeys.Contents? {
        let completionBytes = try SecurityKeyring.open(readMetadata(directory.appendingPathComponent("complete")), key: material.ordinary, aad: aad(ring))
        let completion = try JSONDecoder().decode(Completion.self, from: completionBytes)
        guard completion.version == 2, completion.libraryID == ring.libraryID, completion.generationID == ring.generationID, completion.keyID == ring.ordinaryID else { throw Failure.incomplete }
        try verifyRetention(completion, directory: directory, ring: ring, maintenanceKey: material.maintenance)
        guard let bytes = try readRetention(directory) else { return nil }
        return try JournalRetainedKeys.open(bytes, ring: ring, maintenance: material.maintenance)
    }
    static func validateActive(directory: URL, ring: SecurityKeyring, material: SecurityKeyring.Material) async throws -> [JournalDocument] {
        try ring.verify(ordinaryKey: material.ordinary)
        let reader = try JournalRepository(url: directory.appendingPathComponent("journal.store"), keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary), allowsSave: false)
        let documents = try await reader.loadDocuments()
        try JournalLibrary.validate(documents)
        try await JournalBackground.run {
            try validateMedia(documents, directory: directory, ring: ring, ordinaryKey: material.ordinary, protectedKey: material.protected)
        }
        _ = try retainedContents(directory: directory, ring: ring, material: material)
        return documents
    }

    nonisolated private static func persist(_ completion: Completion, directory: URL, ring: SecurityKeyring, ordinaryKey: Data) throws {
        // Flush the saved database and WAL before the authenticated completion marker.
        for name in ["keyring.json", "journal.store", "journal.store-wal", "journal.store-shm"] {
            let file = directory.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: file.path) {
                let handle = try FileHandle(forWritingTo: file)
                defer { try? handle.close() }
                try handle.synchronize()
            }
        }
        let marker = try SecurityKeyring.seal(JSONEncoder().encode(completion), key: ordinaryKey, aad: aad(ring))
        let markerURL = directory.appendingPathComponent("complete")
        try marker.write(to: markerURL, options: [.atomic, .completeFileProtection])
        let handle = try FileHandle(forWritingTo: markerURL)
        defer { try? handle.close() }
        try handle.synchronize()
        try synchronize(directory); try synchronize(directory.deletingLastPathComponent())
    }

    nonisolated private static let mediaPaths = ["attachments/objects", "protected/attachments/objects"]
    nonisolated static func copyMedia(from source: URL, to destination: URL) throws {
        guard source.standardizedFileURL.path == source.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
        for relative in mediaPaths {
            let input = source.appendingPathComponent(relative), output = destination.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: input.path) else { continue }
            guard input.standardizedFileURL.path == input.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            for file in try FileManager.default.contentsOfDirectory(at: input, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) {
                try Task.checkCancellation()
                let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard UUID(uuidString: file.lastPathComponent)?.uuidString == file.lastPathComponent,
                      values.isRegularFile == true, values.isSymbolicLink != true else { throw Failure.incomplete }
                let target = output.appendingPathComponent(file.lastPathComponent)
                try FileManager.default.copyItem(at: file, to: target)
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
                let handle = try FileHandle(forWritingTo: target); defer { try? handle.close() }
                try handle.synchronize()
            }
            try synchronize(output); try synchronize(output.deletingLastPathComponent())
            if relative.hasPrefix("protected/") { try synchronize(destination.appendingPathComponent("protected")) }
        }
    }
    nonisolated private static func mediaDigest(_ directory: URL) throws -> Data {
        var hash = SHA256(); hash.update(data: Data("sulat.generation-media/1/".utf8))
        var seen: Set<UUID> = []
        for relative in mediaPaths {
            let folder = directory.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            guard folder.standardizedFileURL.path == folder.resolvingSymlinksInPath().path else { throw Failure.invalidDestination }
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard let id = UUID(uuidString: file.lastPathComponent), id.uuidString == file.lastPathComponent, seen.insert(id).inserted else { throw Failure.incomplete }
                let descriptor = Darwin.open(file.path, O_RDONLY | O_NOFOLLOW)
                guard descriptor >= 0 else { throw Failure.incomplete }
                defer { Darwin.close(descriptor) }
                var info = stat()
                guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                      info.st_size >= 0, info.st_size <= JournalAttachment.maximumBytes + 4096 else { throw Failure.incomplete }
                hash.update(data: Data((relative + "/" + file.lastPathComponent).utf8)); hash.update(data: Data([0]))
                var size = UInt64(info.st_size).bigEndian; hash.update(data: withUnsafeBytes(of: &size) { Data($0) })
                let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
                var remaining = Int(info.st_size)
                while remaining > 0 {
                    try Task.checkCancellation()
                    guard let bytes = try handle.read(upToCount: min(1024 * 1024, remaining)), !bytes.isEmpty else { throw Failure.incomplete }
                    hash.update(data: bytes); remaining -= bytes.count
                }
                guard try handle.read(upToCount: 1)?.isEmpty != false else { throw Failure.incomplete }
            }
        }
        return Data(hash.finalize())
    }
    nonisolated private static func validateMedia(_ documents: [JournalDocument], directory: URL, ring: SecurityKeyring, ordinaryKey: Data, protectedKey: Data?) throws {
        try JournalMediaSnapshot.validate(documents, ring: ring, ordinaryKey: ordinaryKey, protectedKey: protectedKey, root: directory)
    }

    private static func ordered(_ values: [JournalDocument]) -> [JournalDocument] { values.sorted { $0.id.uuidString < $1.id.uuidString } }
    nonisolated private static func aad(_ ring: SecurityKeyring) -> Data {
        Data("sulat.generation-completion/1/\(ring.libraryID.uuidString)/\(ring.generationID.uuidString)/\(ring.ordinaryID.uuidString)".utf8)
    }
    static func readMetadata(_ url: URL) throws -> Data {
        let descriptor = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw Failure.incomplete }
        defer { Darwin.close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= 65_536, info.st_size >= 0 else { throw Failure.incomplete }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        let bytes = try handle.read(upToCount: 65_537) ?? Data()
        guard bytes.count <= 65_536 else { throw Failure.incomplete }
        return bytes
    }
    nonisolated static func synchronize(_ url: URL) throws {
        let descriptor = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { Darwin.close(descriptor) }
        guard fsync(descriptor) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
