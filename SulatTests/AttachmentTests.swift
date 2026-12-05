import CryptoKit
import Foundation
import Security
import Darwin
import SwiftData
import Testing
@testable import sulat

struct AttachmentTests {
    private func fixture(size: Int = 2 * 1024 * 1024 + 17) throws -> (URL, URL, AttachmentStore, UUID, SymmetricKey) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("Synthetic.txt")
        try Data(repeating: 71, count: size).write(to: source)
        let keyID = UUID(), key = SymmetricKey(size: .bits256)
        return (root, source, AttachmentStore(directory: root, keyID: keyID, key: key), keyID, key)
    }
    @Test func orderingReplacementAndLimitsPreservePriorValues() throws {
        var entry = JournalEntry()
        for index in 0..<20 {
            try entry.attach(JournalAttachment(kind: .link, name: "Synthetic \(index)", type: "public.url", url: URL(string: "https://example.com/\(index)")))
        }
        let prior = entry
        let extra = JournalAttachment(kind: .link, name: "Synthetic replacement", type: "public.url", url: URL(string: "https://example.com/replacement"))
        #expect(throws: (any Error).self) { try entry.attach(extra) }
        #expect(entry == prior)
        let original = entry.activeAttachments[3]
        try entry.attach(extra, replacing: original.id)
        #expect(entry.activeAttachments.count == 20 && entry.activeAttachments[3].id == extra.id)
        #expect(entry.attachments.first(where: { $0.id == original.id })?.deletedAt != nil)
        entry.moveAttachment(extra.id, by: -1)
        #expect(entry.activeAttachments[2].id == extra.id)
        entry.removeAttachment(extra.id)
        #expect(entry.activeAttachments.count == 19 && entry.attachments.count == 21)
        #expect(entry.eventDate == prior.eventDate && entry.createdAt == prior.createdAt)
    }
    @Test func managedDirectorySymlinksCannotRedirectWrites() async throws {
        let (root, source, store, _, _) = try fixture(size: 32)
        defer { try? FileManager.default.removeItem(at: root) }
        let outside = root.appendingPathComponent("Preserve")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data([7]).write(to: outside.appendingPathComponent("Keep.txt"))
        let managed = root.appendingPathComponent("attachments")
        try FileManager.default.createDirectory(at: managed, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: managed.appendingPathComponent("objects"), withDestinationURL: outside)
        await #expect(throws: (any Error).self) { try await store.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.data") }
        #expect(try FileManager.default.contentsOfDirectory(atPath: outside.path) == ["Keep.txt"])
    }
    @Test func chunkedRoundTripAndAuthenticatedCompleteness() async throws {
        let (root, source, store, _, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let attachment = try await store.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.plain-text")
        let preview = try await store.preview(attachment)
        #expect(try Data(contentsOf: preview) == Data(contentsOf: source))
        let object = root.appendingPathComponent("attachments/objects/" + attachment.objectID!.uuidString)
        let original = try Data(contentsOf: object)
        #expect(original.range(of: Data(repeating: 71, count: 100)) == nil)
        for changed in [Data(original.dropLast()), original + Data([1]), Data(original.prefix(56))] {
            try changed.write(to: object)
            await #expect(throws: (any Error).self) { try await store.preview(attachment) }
        }
        let headerSize = 56, chunkLength = 1024 * 1024 + 28
        var swapped = original
        swapped.replaceSubrange(headerSize..<(headerSize + chunkLength), with: original[(headerSize + chunkLength)..<(headerSize + 2 * chunkLength)])
        swapped.replaceSubrange((headerSize + chunkLength)..<(headerSize + 2 * chunkLength), with: original[headerSize..<(headerSize + chunkLength)])
        try swapped.write(to: object)
        await #expect(throws: (any Error).self) { try await store.preview(attachment) }
        var alteredHeader = original; alteredHeader[0] ^= 1; try alteredHeader.write(to: object)
        await #expect(throws: (any Error).self) { try await store.preview(attachment) }
        var changed = original; changed[80] ^= 1; try changed.write(to: object)
        await #expect(throws: (any Error).self) { try await store.preview(attachment) }
        try original.write(to: object)
        var wrong = attachment; wrong.key = Data(repeating: 0, count: 32)
        await #expect(throws: (any Error).self) { try await store.preview(wrong) }
        wrong = attachment; wrong.kind = .photo
        await #expect(throws: (any Error).self) { try await store.preview(wrong) }
        wrong = attachment; wrong.size += 1
        await #expect(throws: (any Error).self) { try await store.preview(wrong) }
    }
    @Test func recoveryRetainsCommittedAndTombstonedObjectsButCleansProvenOrphans() async throws {
        let (root, source, store, keyID, key) = try fixture(size: 0); defer { try? FileManager.default.removeItem(at: root) }
        var entry = JournalEntry()
        let first = try await store.importFile(source, entryID: entry.id, kind: .document, name: "Empty.txt", type: "public.plain-text")
        let orphan = try await store.importFile(source, entryID: UUID(), kind: .document, name: "Orphan.txt", type: "public.plain-text")
        var removed = first; removed.deletedAt = Date(); entry.attachments = [removed]; entry.deletedAt = Date()
        let reopened = AttachmentStore(directory: root, keyID: keyID, key: key)
        try await reopened.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [.entry(entry)])); try await reopened.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [.entry(entry)]))
        let preview = try await reopened.preview(first)
        #expect(try Data(contentsOf: preview).isEmpty)
        await #expect(throws: (any Error).self) { try await reopened.preview(orphan) }
        #expect(FileManager.default.fileExists(atPath: source.path))
    }
    @Test func oversizeAndUnsafeDescriptorsFail() async throws {
        let (root, source, store, _, _) = try fixture(size: 0); defer { try? FileManager.default.removeItem(at: root) }
        let handle = try FileHandle(forWritingTo: source); try handle.truncate(atOffset: UInt64(JournalAttachment.maximumBytes + 1)); try handle.close()
        await #expect(throws: (any Error).self) { try await store.importFile(source, entryID: UUID(), kind: .document, name: "Large.txt", type: "public.data") }
        for url in ["file:///etc/passwd", "javascript:alert(1)", "https://user:secret@example.com", "https://"] {
            let item = JournalAttachment(kind: .link, name: "Synthetic", type: "public.url", url: URL(string: url))
            #expect(throws: (any Error).self) { try item.validate() }
        }
        var valid = JournalAttachment(kind: .link, name: "Synthetic", type: "public.url", url: URL(string: "https://example.com"))
        try valid.validate(); valid.version = 9
        #expect(throws: (any Error).self) { try valid.validate() }
    }
    @Test func cancellationCannotPublishAPartialObject() async throws {
        let (root, source, store, _, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let work = Task { try Task.checkCancellation(); return try await store.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.data") }
        work.cancel()
        do { _ = try await work.value; Issue.record("Cancelled work must not succeed") } catch is CancellationError {} catch { Issue.record("Expected cancellation") }
        #expect(FileManager.default.fileExists(atPath: source.path))
    }
    @Test func interruptedFileOperationsReconcileWithoutChangingTheSource() async throws {
        for point in [AttachmentStore.Checkpoint.beforeReceipt, .afterReceipt, .afterChunk, .beforePublish, .afterPublish] {
            let (root, source, _, keyID, key) = try fixture()
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AttachmentStore(directory: root, keyID: keyID, key: key) { current in
                if current == point { throw CocoaError(.fileWriteOutOfSpace) }
            }
            await #expect(throws: (any Error).self) { try await store.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.data") }
            let operations = root.appendingPathComponent("attachments/operations")
            if FileManager.default.fileExists(atPath: operations.path), let receipt = try FileManager.default.contentsOfDirectory(at: operations, includingPropertiesForKeys: nil).first {
                let operationID = try #require(UUID(uuidString: receipt.lastPathComponent))
                let payload = try JSONDecoder().decode(EncryptedJournalPayload.self, from: Data(contentsOf: receipt))
                let bytes = try AES.GCM.open(AES.GCM.SealedBox(combined: payload.ciphertext), using: key, authenticating: Data("sulat.attachment-operation/1/\(operationID.uuidString)/\(keyID.uuidString)".utf8))
                let operation = try JSONDecoder().decode([String: String].self, from: bytes)
                let objectID = try #require(operation["objectID"])
                let staging = root.appendingPathComponent("attachments/staging")
                try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                try Data([1, 2]).write(to: staging.appendingPathComponent(objectID))
            }
            let reopened = AttachmentStore(directory: root, keyID: keyID, key: key)
            try await reopened.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [])); try await reopened.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: []))
            let objects = root.appendingPathComponent("attachments/objects")
            if FileManager.default.fileExists(atPath: objects.path) {
                #expect(try FileManager.default.contentsOfDirectory(atPath: objects.path).isEmpty)
            }
            #expect(try Data(contentsOf: source).count == 2 * 1024 * 1024 + 17)
        }
    }
    @Test func hundredMiBStreamingRoundTrip() async throws {
        let (root, source, store, _, _) = try fixture(size: 0)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = try FileHandle(forWritingTo: source)
        for _ in 0..<100 { try autoreleasepool { try output.write(contentsOf: Data(repeating: 93, count: 1024 * 1024)) } }
        try output.close()
        var usage = rusage(); getrusage(RUSAGE_SELF, &usage)
        let before = usage.ru_maxrss, start = Date()
        let value = try await store.importFile(source, entryID: UUID(), kind: .document, name: "Large.bin", type: "public.data")
        let preview = try await store.preview(value)
        #expect(try preview.resourceValues(forKeys: [.fileSizeKey]).fileSize == JournalAttachment.maximumBytes)
        getrusage(RUSAGE_SELF, &usage)
        print("M4 synthetic 100MiB round trip seconds: \(Date().timeIntervalSince(start)); process max RSS before/after bytes: \(before)/\(usage.ru_maxrss)")
    }
    @Test @MainActor func databaseFailurePreservesPriorEntryAndCleansOnlyUncommittedMediaOnReopen() async throws {
        let (root, source, store, keyID, key) = try fixture(size: 32)
        defer { try? FileManager.default.removeItem(at: root) }
        let database = root.appendingPathComponent("journal.store")
        var prior = JournalEntry(); prior.body = "Synthetic prior revision"; prior.draft = false
        do { let writable = try JournalRepository(url: database, keyID: keyID, key: key); try writable.save(prior) }
        let media = try await store.importFile(source, entryID: prior.id, kind: .document, name: "Synthetic.txt", type: "public.data")
        var changed = prior; changed.attachments = [media]
        let readOnly = try JournalRepository(url: database, keyID: keyID, key: key, allowsSave: false)
        #expect(throws: (any Error).self) { try readOnly.save(changed) }
        let documents = try readOnly.documents()
        let entries = documents.compactMap { value -> JournalEntry? in if case .entry(let entry) = value { return entry }; return nil }
        #expect(entries == [prior])
        try await store.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: documents))
        await #expect(throws: (any Error).self) { try await store.preview(media) }
    }
    @Test @MainActor func attachmentOnlyEntryReopensDuplicatesAndRetainsRemovedFiles() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.m4." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let session = JournalSession(directory: root, service: service)
        await session.start(); session.enroll(); await session.recover(try #require(session.recoveryCode))
        #expect(session.status == .ready)
        let store = try #require(session.attachmentStore)
        var phantom = JournalEntry()
        var missing = JournalAttachment(kind: .document, name: "Missing.txt", type: "public.data")
        missing.objectID = UUID(); missing.key = Data(repeating: 7, count: 32); missing.size = 10
        phantom.attachments = [missing]
        #expect(throws: (any Error).self) { try session.saveEntry(phantom, emotion: nil, draft: false) }
        #expect(session.active.isEmpty)
        let source = root.appendingPathComponent("Synthetic.txt"); try Data("Synthetic private attachment".utf8).write(to: source)
        var entry = JournalEntry()
        let attachment = try await store.importFile(source, entryID: entry.id, kind: .document, name: "Synthetic confidential name.txt", type: "public.plain-text")
        entry.attachments = [attachment]
        entry = try session.saveEntry(entry, emotion: nil, draft: false)
        try await session.duplicateWithAttachments(entry)
        let copy = try #require(session.active.first(where: { $0.id != entry.id }))
        #expect(copy.activeAttachments[0].objectID != attachment.objectID)
        #expect(copy.activeAttachments[0].key != attachment.key)
        var invalid = entry; invalid.attachments[0].deletedAt = Date()
        #expect(throws: (any Error).self) { try session.saveEntry(invalid, emotion: nil, draft: false) }
        #expect(session.entries.first(where: { $0.id == entry.id })?.activeAttachments.count == 1)
        try session.delete(entry)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready && reopened.active.count == 1)
        let preview = try await #require(reopened.attachmentStore).preview(copy.activeAttachments[0])
        #expect(try String(contentsOf: preview, encoding: .utf8) == "Synthetic private attachment")
        let query = JournalQuery(attachmentKind: .document)
        #expect(query.includes(copy))
        #expect(!JournalQuery(attachmentKind: .photo).includes(copy))
        let db = try Data(contentsOf: root.appendingPathComponent("journal.store"))
        #expect(db.range(of: Data("Synthetic confidential name".utf8)) == nil)
    }
}
