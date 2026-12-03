import CryptoKit
import Foundation
import Darwin

private final class AttachmentStoreAccess: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true
    func revoke() { lock.withLock { active = false } }
    func check() throws { guard lock.withLock({ active }) else { throw AttachmentStore.Failure.unavailable } }
}

/// Immutable objects are durable before a database transaction can reference them.
actor AttachmentStore {
    enum Failure: Error { case invalid, tooLarge, unavailable }
    enum Checkpoint: Sendable { case beforeReceipt, afterReceipt, afterChunk, beforePublish, afterPublish }
    private let checkpoint: @Sendable (Checkpoint) throws -> Void
    private let root: URL
    private let journalKey: SymmetricKey
    private let journalKeyID: UUID
    private let chunkSize = 1024 * 1024
    private let access = AttachmentStoreAccess()
    nonisolated func revoke() { access.revoke() }
    init(directory: URL, keyID: UUID, key: SymmetricKey, checkpoint: @escaping @Sendable (Checkpoint) throws -> Void = { _ in }) {
        self.checkpoint = checkpoint
        root = directory.resolvingSymlinksInPath().appendingPathComponent("attachments", isDirectory: true)
        journalKey = key; journalKeyID = keyID
    }
    private struct Operation: Codable { let id: UUID; let entryID: UUID; let objectID: UUID }
    private func directory(_ name: String, cache: Bool = false) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        guard root.resolvingSymlinksInPath().path == root.standardizedFileURL.path,
              url.resolvingSymlinksInPath().path == url.standardizedFileURL.path else { throw Failure.invalid }
        let existed = FileManager.default.fileExists(atPath: url.path)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        var mutable = url; var values = URLResourceValues(); values.isExcludedFromBackup = cache
        try mutable.setResourceValues(values)
        if !existed {
            try synchronizeDirectory(url); try synchronizeDirectory(root); try synchronizeDirectory(root.deletingLastPathComponent())
        }
        return url
    }
    private func synchronizeDirectory(_ url: URL) throws {
        let descriptor = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { Darwin.close(descriptor) }
        guard fsync(descriptor) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
    private func object(_ id: UUID) throws -> URL { try directory("objects").appendingPathComponent(id.uuidString) }
    nonisolated private func integer<T: FixedWidthInteger>(_ value: T) -> Data {
        var big = value.bigEndian; return withUnsafeBytes(of: &big) { Data($0) }
    }
    nonisolated private func header(_ id: UUID, size: Int) -> Data {
        Data("SLATMED1".utf8) + Data(id.uuidString.utf8) + integer(UInt64(size)) + integer(UInt32(chunkSize))
    }
    nonisolated private func authentication(_ header: Data, kind: JournalAttachment.Kind, index: UInt32) -> Data {
        let representation = Data(kind.rawValue.utf8)
        // Kind is authenticated from the encrypted descriptor, never exposed in the file header.
        return Data("sulat.attachment/1".utf8) + header + representation + Data(repeating: 0, count: 16 - representation.count) + integer(index)
    }
    private func receipt(_ operation: Operation) throws {
        let box = try AES.GCM.seal(JSONEncoder().encode(operation), using: journalKey, authenticating: operationAAD(operation.id))
        let payload = EncryptedJournalPayload(formatVersion: 1, entryID: operation.id, keyID: journalKeyID, ciphertext: box.combined!)
        let url = try directory("operations").appendingPathComponent(operation.id.uuidString)
        try JSONEncoder().encode(payload).write(to: url, options: [.atomic, .completeFileProtection])
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }; try handle.synchronize()
        try synchronizeDirectory(url.deletingLastPathComponent())
    }
    private func operationAAD(_ id: UUID) -> Data {
        Data("sulat.attachment-operation/1/\(id.uuidString)/\(journalKeyID.uuidString)".utf8)
    }
    func importFile(_ source: URL, entryID: UUID, kind: JournalAttachment.Kind, name: String, type: String) throws -> JournalAttachment {
        try access.check(); try Task.checkCancellation()
        guard source.isFileURL else { throw Failure.invalid }
        let scopedAccess = source.startAccessingSecurityScopedResource()
        defer { if scopedAccess { source.stopAccessingSecurityScopedResource() } }
        let info = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize, size >= 0 else { throw Failure.invalid }
        guard size <= JournalAttachment.maximumBytes else { throw Failure.tooLarge }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        return try writeObject(size: size, entryID: entryID, kind: kind, name: name, type: type,
                               chunk: { amount, _ in try self.read(input, count: amount) },
                               finish: { guard try input.read(upToCount: 1)?.isEmpty != false else { throw Failure.invalid } })
    }
    /// Only a caller holding the authorized descriptors can convert an entry. The source is never mutated.
    /// Destination receipts need a distinct key/namespace (protected-domain for protection conversion).
    /// Publication requires a separate complete-library mutation barrier; this returns an inactive replacement only.
    func reencryptAttachments(of entry: JournalEntry, into destination: AttachmentStore) async throws -> JournalEntry {
        guard root.standardizedFileURL != destination.root.standardizedFileURL,
              journalKeyID != destination.journalKeyID,
              journalKey.withUnsafeBytes({ Data($0) }) != destination.journalKey.withUnsafeBytes({ Data($0) }) else { throw Failure.invalid }
        var replacement = entry
        var items: [JournalAttachment] = []
        for attachment in entry.attachments {
            try access.check(); try Task.checkCancellation()
            try attachment.validate()
            guard attachment.kind != .link else { items.append(attachment); continue }
            var converted = attachment
            let fresh = try await destination.importEncryptedFile(try object(attachment.objectID!), descriptor: attachment, entryID: entry.id)
            converted.objectID = fresh.objectID; converted.key = fresh.key
            if let thumbnail = attachment.thumbnail {
                let freshThumbnail = try await destination.importEncryptedFile(try object(thumbnail.id), descriptor: thumbnail.descriptor, entryID: entry.id)
                converted.thumbnail = AttachmentThumbnail(id: freshThumbnail.objectID!, key: freshThumbnail.key!, size: thumbnail.size)
            }
            try access.check(); try Task.checkCancellation()
            try converted.validate(); items.append(converted)
        }
        try access.check(); try Task.checkCancellation()
        if entry.attachmentItems != nil { replacement.attachments = items }
        return replacement
    }
    private func importEncryptedFile(_ source: URL, descriptor: JournalAttachment, entryID: UUID) throws -> JournalAttachment {
        try access.check(); try Task.checkCancellation(); try descriptor.validate()
        guard let oldID = descriptor.objectID, let oldKey = descriptor.key,
              try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]).isRegularFile == true,
              try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw Failure.invalid }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let prefix = header(oldID, size: descriptor.size), key = SymmetricKey(data: oldKey)
        guard try read(input, count: prefix.count) == prefix else { throw Failure.invalid }
        let chunks = UInt32((descriptor.size + chunkSize - 1) / chunkSize)
        return try writeObject(size: descriptor.size, entryID: entryID, kind: descriptor.kind, name: descriptor.name, type: descriptor.type,
                               chunk: { amount, index in
            let box = try AES.GCM.SealedBox(combined: self.read(input, count: amount + 28))
            return try AES.GCM.open(box, using: key, authenticating: self.authentication(prefix, kind: descriptor.kind, index: index))
        }, finish: {
            let terminal = try AES.GCM.SealedBox(combined: self.read(input, count: 28))
            guard try AES.GCM.open(terminal, using: key, authenticating: self.authentication(prefix, kind: descriptor.kind, index: chunks)).isEmpty,
                  try input.read(upToCount: 1)?.isEmpty != false else { throw Failure.invalid }
        })
    }
    private func writeObject(size: Int, entryID: UUID, kind: JournalAttachment.Kind, name: String, type: String,
                             chunk: (Int, UInt32) throws -> Data, finish: () throws -> Void) throws -> JournalAttachment {
        let id = UUID(), key = SymmetricKey(size: .bits256)
        let operation = Operation(id: UUID(), entryID: entryID, objectID: id)
        try checkpoint(.beforeReceipt)
        try receipt(operation)
        try checkpoint(.afterReceipt)
        let staging = try directory("staging").appendingPathComponent(id.uuidString)
        let final = try object(id)
        defer { try? FileManager.default.removeItem(at: staging) }
        guard FileManager.default.createFile(atPath: staging.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete]) else { throw Failure.unavailable }
        let output = try FileHandle(forWritingTo: staging)
        defer { try? output.close() }
        let prefix = header(id, size: size)
        try output.write(contentsOf: prefix)
        var remaining = size, index: UInt32 = 0
        while remaining > 0 {
            try access.check(); try Task.checkCancellation()
            let amount = min(chunkSize, remaining)
            try autoreleasepool {
                let data = try chunk(amount, index)
                guard data.count == amount else { throw Failure.invalid }
                let box = try AES.GCM.seal(data, using: key, authenticating: authentication(prefix, kind: kind, index: index))
                try output.write(contentsOf: box.combined!)
            }
            remaining -= amount; index += 1
            try checkpoint(.afterChunk)
        }
        try finish()
        try output.write(contentsOf: AES.GCM.seal(Data(), using: key, authenticating: authentication(prefix, kind: kind, index: index)).combined!)
        try output.synchronize(); try output.close()
        try access.check(); try Task.checkCancellation()
        try checkpoint(.beforePublish)
        try FileManager.default.moveItem(at: staging, to: final)
        try synchronizeDirectory(final.deletingLastPathComponent())
        try checkpoint(.afterPublish)
        var result = JournalAttachment(kind: kind, name: String(name.prefix(240)), type: type)
        result.size = size; result.objectID = id; result.key = key.withUnsafeBytes { Data($0) }
        try result.validate(); try access.check(); try Task.checkCancellation()
        return result
    }
    nonisolated func validatePublication(_ attachment: JournalAttachment) throws {
        try access.check(); try attachment.validate()
        var values = [attachment]
        if let thumbnail = attachment.thumbnail { values.append(thumbnail.descriptor) }
        let objects = root.appendingPathComponent("objects", isDirectory: true)
        for value in values where value.kind != .link {
            guard let id = value.objectID,
                  root.resolvingSymlinksInPath().path == root.standardizedFileURL.path,
                  objects.resolvingSymlinksInPath().path == objects.standardizedFileURL.path else { throw Failure.invalid }
            let url = objects.appendingPathComponent(id.uuidString)
            let attributes = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            let chunks = (value.size + 1024 * 1024 - 1) / (1024 * 1024)
            let expected = 56 + value.size + 28 * (chunks + 1)
            guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
                  attributes.fileSize == expected else { throw Failure.unavailable }
        }
    }
    /// Authenticates immutable ciphertext without creating any plaintext working file.
    nonisolated func validateContents(_ attachment: JournalAttachment) throws {
        try validatePublication(attachment)
        for descriptor in [attachment] + [attachment.thumbnail?.descriptor].compactMap({ $0 }) where descriptor.kind != .link {
            guard let id = descriptor.objectID, let bytes = descriptor.key else { throw Failure.invalid }
            let input = try FileHandle(forReadingFrom: root.appendingPathComponent("objects").appendingPathComponent(id.uuidString))
            defer { try? input.close() }
            let prefix = header(id, size: descriptor.size), key = SymmetricKey(data: bytes)
            guard try read(input, count: prefix.count) == prefix else { throw Failure.invalid }
            var remaining = descriptor.size, index: UInt32 = 0
            while remaining > 0 {
                try access.check(); try Task.checkCancellation()
                let amount = min(chunkSize, remaining)
                try autoreleasepool {
                    _ = try AES.GCM.open(AES.GCM.SealedBox(combined: read(input, count: amount + 28)), using: key,
                                         authenticating: authentication(prefix, kind: descriptor.kind, index: index))
                }
                remaining -= amount; index += 1
            }
            guard try AES.GCM.open(AES.GCM.SealedBox(combined: read(input, count: 28)), using: key,
                                  authenticating: authentication(prefix, kind: descriptor.kind, index: index)).isEmpty,
                  try input.read(upToCount: 1)?.isEmpty != false else { throw Failure.invalid }
        }
    }
    nonisolated private func read(_ handle: FileHandle, count: Int) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let next = try handle.read(upToCount: count - data.count), !next.isEmpty else { throw Failure.invalid }
            data.append(next)
        }
        return data
    }
    func preview(_ attachment: JournalAttachment) throws -> URL {
        try access.check(); try attachment.validate()
        guard let id = attachment.objectID, let bytes = attachment.key else { throw Failure.invalid }
        let source = try object(id)
        guard try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw Failure.invalid }
        let key = SymmetricKey(data: bytes)
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let prefix = header(id, size: attachment.size)
        guard try read(input, count: prefix.count) == prefix else { throw Failure.invalid }
        let folder = try directory("previews", cache: true).appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        // The extension aids native decoders; filenames never contain the user's original name.
        let ext = (attachment.name as NSString).pathExtension.filter { $0.isASCII && $0.isLetter || $0.isNumber }
        let target = folder.appendingPathComponent("preview").appendingPathExtension(String(ext.prefix(12)))
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: folder) } }
        guard FileManager.default.createFile(atPath: target.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete]) else { throw Failure.unavailable }
        let output = try FileHandle(forWritingTo: target)
        defer { try? output.close() }
        var remaining = attachment.size, index: UInt32 = 0
        while remaining > 0 {
            try access.check(); try Task.checkCancellation()
            let amount = min(chunkSize, remaining)
            try autoreleasepool {
                let sealed = try AES.GCM.SealedBox(combined: read(input, count: amount + 28))
                let data = try AES.GCM.open(sealed, using: key, authenticating: authentication(prefix, kind: attachment.kind, index: index))
                try output.write(contentsOf: data)
            }
            remaining -= amount; index += 1
        }
        let terminal = try AES.GCM.SealedBox(combined: read(input, count: 28))
        guard try AES.GCM.open(terminal, using: key, authenticating: authentication(prefix, kind: attachment.kind, index: index)).isEmpty,
              try input.read(upToCount: 1)?.isEmpty != false else { throw Failure.invalid }
        try output.synchronize(); try access.check(); try Task.checkCancellation(); complete = true
        return target
    }
    func removePreview(_ url: URL) {
        let previews = root.appendingPathComponent("previews", isDirectory: true)
        let folder = url.deletingLastPathComponent()
        guard folder.deletingLastPathComponent().standardizedFileURL == previews.standardizedFileURL else { return }
        try? FileManager.default.removeItem(at: folder)
    }
    func diskUsage() throws -> Int64 {
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files {
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values.isRegularFile == true { total += Int64(values.fileSize ?? 0) }
        }
        return total
    }
    func clearPreviews() throws {
        let folder = try directory("previews", cache: true)
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) { try FileManager.default.removeItem(at: file) }
    }
    /// Only a valid encrypted receipt proves that an object belongs to an uncommitted operation.
    enum Reconciliation: Equatable, Sendable { case settled, deferred }
    @discardableResult func reconcile(ownership: AttachmentOwnership) throws -> Reconciliation {
        try access.check(); try clearPreviews()
        // Unknown protected ownership cannot turn a valid encrypted receipt into proof of an orphan.
        guard ownership.isComplete else { return .deferred }
        let operations = try directory("operations")
        for url in try FileManager.default.contentsOfDirectory(at: operations, includingPropertiesForKeys: nil) {
            try access.check()
            guard let id = UUID(uuidString: url.lastPathComponent) else { throw Failure.invalid }
            let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
                  (attributes.fileSize ?? Int.max) <= 65536 else { throw Failure.invalid }
            let payload = try JSONDecoder().decode(EncryptedJournalPayload.self, from: Data(contentsOf: url))
            guard payload.formatVersion == 1, payload.entryID == id, payload.keyID == journalKeyID else { throw Failure.invalid }
            let data = try AES.GCM.open(AES.GCM.SealedBox(combined: payload.ciphertext), using: journalKey, authenticating: operationAAD(id))
            let operation = try JSONDecoder().decode(Operation.self, from: data)
            guard operation.id == id else { throw Failure.invalid }
            if let owner = ownership.owner(of: operation.objectID), owner != operation.entryID { throw Failure.invalid }
            if ownership.owner(of: operation.objectID) == nil {
                let orphan = try object(operation.objectID)
                if FileManager.default.fileExists(atPath: orphan.path) { try FileManager.default.removeItem(at: orphan) }
            }
            let stage = try directory("staging").appendingPathComponent(operation.objectID.uuidString)
            if FileManager.default.fileExists(atPath: stage.path) { try FileManager.default.removeItem(at: stage) }
            try FileManager.default.removeItem(at: url)
        }
        return .settled
    }
}
