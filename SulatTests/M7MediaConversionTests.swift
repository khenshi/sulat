import CryptoKit
import Foundation
import Testing
@testable import sulat

struct M7MediaConversionTests {
    private func root() throws -> URL {
        let value = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: value, withIntermediateDirectories: true)
        return value
    }
    private func store(_ root: URL) -> AttachmentStore { AttachmentStore(directory: root, keyID: UUID(), key: SymmetricKey(size: .bits256)) }
    private func objects(_ root: URL) throws -> [String: Data] {
        let folder = root.appendingPathComponent("attachments/objects")
        guard FileManager.default.fileExists(atPath: folder.path) else { return [:] }
        return try Dictionary(uniqueKeysWithValues: FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).map { ($0.lastPathComponent, try Data(contentsOf: $0)) })
    }
    @Test func conversionRejectsReusedReceiptKeyOrIdentityBeforeWriting() async throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID(), key = SymmetricKey(size: .bits256)
        let source = AttachmentStore(directory: root.appendingPathComponent("original"), keyID: id, key: key)
        for (destinationID, destinationKey) in [(UUID(), key), (id, SymmetricKey(size: .bits256))] {
            let path = root.appendingPathComponent(UUID().uuidString)
            let destination = AttachmentStore(directory: path, keyID: destinationID, key: destinationKey)
            await #expect(throws: (any Error).self) { try await source.reencryptAttachments(of: JournalEntry(), into: destination) }
            #expect(!FileManager.default.fileExists(atPath: path.path))
        }
    }
    @Test func conversionRekeysEveryMediaKindAndThumbnailWithoutChangingMetadataOrSource() async throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let originalRoot = root.appendingPathComponent("original"), replacementRoot = root.appendingPathComponent("replacement")
        let domain = SecurityKeyring.Material(), libraryID = UUID(), protectedID = UUID()
        let source = AttachmentStore(directory: originalRoot, keyID: UUID(), key: SymmetricKey(data: domain.ordinary))
        let destination = AttachmentStore(directory: replacementRoot, keyID: protectedID, key: SymmetricKey(data: domain.protected))
        let file = root.appendingPathComponent("synthetic.bin"), bytes = Data(repeating: 83, count: 1024 * 1024 + 17)
        try bytes.write(to: file)
        var entry = JournalEntry(); entry.body = "Synthetic private entry"
        for kind in JournalAttachment.Kind.allCases where kind != .link {
            var attachment = try await source.importFile(file, entryID: entry.id, kind: kind, name: "Synthetic.bin", type: "public.data")
            let thumb = try await source.importFile(file, entryID: entry.id, kind: .photo, name: "Synthetic.jpg", type: "public.jpeg")
            attachment.thumbnail = AttachmentThumbnail(id: thumb.objectID!, key: thumb.key!, size: thumb.size)
            if kind == .audio { attachment.deletedAt = Date() }
            entry.attachments.append(attachment)
        }
        entry.attachments.append(JournalAttachment(kind: .link, name: "Synthetic link", type: "public.url", url: URL(string: "https://example.com")))
        let before = try objects(originalRoot)
        let converted = try await source.reencryptAttachments(of: entry, into: destination)
        #expect(try objects(originalRoot) == before)
        for folder in [originalRoot, replacementRoot] {
            #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("attachments/previews").path))
        }
        var normalized = converted
        for index in entry.attachments.indices {
            let old = entry.attachments[index], fresh = converted.attachments[index]
            if old.kind == .link { #expect(fresh == old); continue }
            #expect(old.objectID != fresh.objectID && old.key != fresh.key)
            #expect(old.thumbnail?.id != fresh.thumbnail?.id && old.thumbnail?.key != fresh.thumbnail?.key)
            let preview = try await destination.preview(fresh)
            #expect(try Data(contentsOf: preview) == bytes)
            await destination.removePreview(preview)
            let thumb = try #require(fresh.thumbnail)
            let thumbPreview = try await destination.preview(thumb.descriptor)
            #expect(try Data(contentsOf: thumbPreview) == bytes)
            await destination.removePreview(thumbPreview)
            var wrong = fresh; wrong.key = old.key
            await #expect(throws: (any Error).self) { try await destination.preview(wrong) }
            normalized.attachments[index].objectID = old.objectID
            normalized.attachments[index].key = old.key
            normalized.attachments[index].thumbnail = old.thumbnail
        }
        #expect(normalized == entry)
        let bundle = try SealedJournalEntry.seal(ProtectedEntryValue(entry: converted, moods: [], labels: [], vocabulary: []), libraryID: libraryID, protectedKeyID: protectedID, protectedKey: domain.protected)
        let opened = try bundle.open(expectedEntryID: entry.id, libraryID: libraryID, protectedKeyID: protectedID, protectedKey: domain.protected)
        #expect(opened.entry == converted)
        #expect(throws: (any Error).self) { try bundle.open(expectedEntryID: entry.id, libraryID: libraryID, protectedKeyID: protectedID, protectedKey: domain.ordinary) }
        let encoded = try JSONEncoder().encode(bundle)
        for attachment in converted.attachments where attachment.kind != .link {
            #expect(encoded.range(of: Data(attachment.objectID!.uuidString.utf8)) == nil)
            #expect(encoded.range(of: Data(attachment.key!.base64EncodedString().utf8)) == nil)
        }
        let ordinaryReader = AttachmentStore(directory: replacementRoot, keyID: protectedID, key: SymmetricKey(data: domain.ordinary))
        await #expect(throws: (any Error).self) { try await ordinaryReader.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [.entry(converted)])) }
        #expect(try await destination.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [.entry(converted)])) == .settled)
    }

    @Test func everyDestinationFailurePreservesSourceAndReceiptsPermitSafeRetry() async throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let originalRoot = root.appendingPathComponent("original"), source = store(originalRoot)
        let file = root.appendingPathComponent("synthetic.bin"); try Data(repeating: 7, count: 1024 * 1024 + 17).write(to: file)
        var entry = JournalEntry()
        entry.attachments = [try await source.importFile(file, entryID: entry.id, kind: .document, name: "Synthetic.bin", type: "public.data")]
        let before = try objects(originalRoot)
        for point in [AttachmentStore.Checkpoint.beforeReceipt, .afterReceipt, .afterChunk, .beforePublish, .afterPublish] {
            let destinationRoot = root.appendingPathComponent(UUID().uuidString), keyID = UUID(), key = SymmetricKey(size: .bits256)
            let broken = AttachmentStore(directory: destinationRoot, keyID: keyID, key: key) { if $0 == point { throw POSIXError(.ENOSPC) } }
            await #expect(throws: POSIXError.self) { try await source.reencryptAttachments(of: entry, into: broken) }
            #expect(try objects(originalRoot) == before)
            let retry = AttachmentStore(directory: destinationRoot, keyID: keyID, key: key)
            #expect(try await retry.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [])) == .settled)
            #expect(try objects(destinationRoot).isEmpty)
            let converted = try await source.reencryptAttachments(of: entry, into: retry)
            let preview = try await retry.preview(converted.attachments[0]); await retry.removePreview(preview)
            #expect(try objects(originalRoot) == before)
        }
    }

    @Test func thumbnailFailureRetainsSourceAndLeavesOnlyReceiptBackedDestinationObjects() async throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let originalRoot = root.appendingPathComponent("original"), replacementRoot = root.appendingPathComponent("replacement")
        let source = store(originalRoot), destination = store(replacementRoot)
        let file = root.appendingPathComponent("synthetic.bin"); try Data([1, 2, 3]).write(to: file)
        var entry = JournalEntry()
        var attachment = try await source.importFile(file, entryID: entry.id, kind: .document, name: "Synthetic.bin", type: "public.data")
        let thumb = try await source.importFile(file, entryID: entry.id, kind: .photo, name: "Synthetic.jpg", type: "public.jpeg")
        attachment.thumbnail = AttachmentThumbnail(id: thumb.objectID!, key: Data(repeating: 0, count: 32), size: thumb.size)
        entry.attachments = [attachment]
        let before = try objects(originalRoot)
        await #expect(throws: (any Error).self) { try await source.reencryptAttachments(of: entry, into: destination) }
        #expect(try objects(originalRoot) == before)
        #expect(try objects(replacementRoot).count == 1)
        #expect(try await destination.reconcile(ownership: AttachmentOwnership.ordinaryLibrary(documents: [])) == .settled)
        #expect(try objects(replacementRoot).isEmpty)
        entry.attachments[0].thumbnail = AttachmentThumbnail(id: thumb.objectID!, key: thumb.key!, size: thumb.size)
        let retry = try await source.reencryptAttachments(of: entry, into: destination)
        _ = try await destination.preview(retry.attachments[0])
        _ = try await destination.preview(try #require(retry.attachments[0].thumbnail).descriptor)
        #expect(try objects(originalRoot) == before)
    }

    @Test func corruptTerminalAndCancellationCannotPublishSuccessfulConversion() async throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let originalRoot = root.appendingPathComponent("original"), source = store(originalRoot)
        let file = root.appendingPathComponent("empty.bin"); try Data().write(to: file)
        var entry = JournalEntry()
        entry.attachments = [try await source.importFile(file, entryID: entry.id, kind: .document, name: "Empty.bin", type: "public.data")]
        let path = originalRoot.appendingPathComponent("attachments/objects/" + entry.attachments[0].objectID!.uuidString)
        let original = try Data(contentsOf: path)
        var tampered = original; tampered[tampered.count - 1] ^= 1
        for bytes in [tampered, Data(original.dropLast()), original + Data([0])] {
            try bytes.write(to: path)
            let destinationRoot = root.appendingPathComponent(UUID().uuidString), destination = store(destinationRoot)
            await #expect(throws: (any Error).self) { try await source.reencryptAttachments(of: entry, into: destination) }
            #expect(try objects(destinationRoot).isEmpty)
        }
        try original.write(to: path)
        let destinationRoot = root.appendingPathComponent(UUID().uuidString), destination = store(destinationRoot)
        let snapshot = entry
        let task = Task { try Task.checkCancellation(); return try await source.reencryptAttachments(of: snapshot, into: destination) }
        task.cancel()
        do { _ = try await task.value; Issue.record("Cancelled conversion must not succeed") } catch is CancellationError {} catch { Issue.record("Expected cancellation") }
        #expect(try objects(destinationRoot).isEmpty)
        await #expect(throws: (any Error).self) { try await source.reencryptAttachments(of: entry, into: source) }
        #expect(try Data(contentsOf: path) == original)
    }
}
