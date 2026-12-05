import CryptoKit
import Foundation
import PDFKit
import UIKit
import Testing
@testable import sulat

@MainActor struct M7OwnershipTests {
    @Test func exportsPaginateUnicodeAndEscapeActiveMarkdownSyntax() async throws {
        var entry = JournalEntry(); entry.draft = false; entry.title = "Synthetic reflection 日本語"; entry.body = String(repeating: "Mahabang tala — 🌻\n", count: 900) + "![remote](https://invalid.example/x) <script>alert(1)</script>"
        entry.location = EntryLocation(label: "Private place")
        let value = ProtectedEntryValue(entry: entry, moods: [.init(level: 5, entryID: entry.id)], labels: [], vocabulary: [])
        let item = JournalReadableExport.Item(value: value, mediaRoot: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        for format in JournalAuthorization.Export.Format.allCases {
            let folder = try JournalTransferFiles.create(); defer { try? JournalTransferFiles.remove(folder) }
            let file = try await JournalReadableExport.create([item], options: .init(ids: [entry.id], format: format, revision: 0), directory: folder)
            #expect(FileManager.default.fileExists(atPath: file.path))
            if format == .pdf {
                let pdf = try #require(PDFDocument(url: file)); #expect(pdf.pageCount > 2)
                #expect(pdf.string?.contains("Synthetic reflection") == true)
            } else {
                let text = try String(contentsOf: file, encoding: .utf8)
                #expect(text.contains("日本語") && text.contains("Mahabang tala"))
                #expect(!text.contains("Private place"))
                if format == .markdown { #expect(!text.contains("![remote](") && !text.contains("<script>")) }
            }
        }
    }
    @Test func protectedExportRequiresFreshKeyReadAndDuplicateKeepsIndependentProtection() async throws {
        let (storage, keys, code, _, entry) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        try await storage.protection(entryID: entry.id, protect: true)
        let folder = try JournalTransferFiles.create(); defer { try? JournalTransferFiles.remove(folder) }
        keys.deny(true)
        await #expect(throws: (any Error).self) { try await storage.readableExport(.init(ids: [entry.id], format: .text, revision: 0), directory: folder) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        keys.deny(false)
        _ = try await storage.readableExport(.init(ids: [entry.id], format: .text, revision: 0), directory: folder)
        try await storage.duplicateProtected(entry.id)
        let opened = try #require(try await storage.load(interaction: false)), material = try opened.ring.recover(code: code)
        let docs = try await JournalGenerationStage.validateActive(directory: opened.directory, ring: opened.ring, material: material)
        let privateEntries = docs.compactMap { if case .sealed(let s) = $0 { return s }; return nil }
        #expect(privateEntries.count == 2 && Set(privateEntries.map(\.contentKeyID)).count == 2)
        #expect(!docs.contains { if case .entry = $0 { return true }; return false })
    }
    private func deletionCheckpoint(_ stage: String, _ operation: () async throws -> Void) async throws {
        do { try await operation() }
        catch { Issue.record("Synthetic deletion failed at: \(stage)"); throw error }
    }
    @Test func deletionRequiresAuthenticationAndDurableIntentBeforeColdRemoval() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent("sulat-deletion-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let data = root.appendingPathComponent("synthetic.ciphertext"); try Data([1, 2, 3]).write(to: data)
        let keys = SyntheticJournalKeys(), proof = SyntheticJournalKeys(), id = UUID()
        try await keys.insert(Data(repeating: 7, count: 32), id: id, access: .unlocked)
        let deletion = JournalDeletion(root: root, service: "synthetic.delete", keys: keys, proofKeys: proof)
        proof.deny(true)
        await #expect(throws: (any Error).self) { try await deletion.request() }
        #expect(try !deletion.isPending() && keys.contains(id) && FileManager.default.fileExists(atPath: data.path))
        proof.deny(false); try await deletionCheckpoint("request", { try await deletion.request() })
        #expect(try deletion.isPending() && keys.contains(id) && FileManager.default.fileExists(atPath: data.path))
        try await deletionCheckpoint("cancel", { try await deletion.cancel() })
        #expect(try !deletion.isPending() && keys.contains(id))
        try await deletionCheckpoint("second request", { try await deletion.request() }); keys.failRetirement(id)
        await #expect(throws: (any Error).self) { try await deletion.finishAtColdLaunch() }
        #expect(try deletion.isPending())
        keys.failRetirement(nil)
        try await deletionCheckpoint("resume after interrupted removal", { try await deletion.finishAtColdLaunch() })
        #expect(try !deletion.isPending() && !keys.contains(id) && !FileManager.default.fileExists(atPath: root.path))
    }
    @Test func revokedMediaActorCannotImportOrDecryptAndMissingRetainedCustodyBlocksMaintenance() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let source = root.appendingPathComponent("Synthetic.txt"); try Data("Synthetic media".utf8).write(to: source)
        let media = AttachmentStore(directory: root, keyID: UUID(), key: SymmetricKey(size: .bits256))
        let descriptor = try await media.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.plain-text")
        media.revoke()
        await #expect(throws: (any Error).self) { try await media.preview(descriptor) }
        await #expect(throws: (any Error).self) { try await media.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.plain-text") }
        let (storage, _, code, _, _) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        let opened = try #require(try await storage.load(interaction: false)), material = try opened.ring.recover(code: code)
        try JournalGenerationStage.attachRetention(.init(archives: [], keys: []), directory: opened.directory, ring: opened.ring, material: material)
        try FileManager.default.removeItem(at: opened.directory.appendingPathComponent("retention.json"))
        await #expect(throws: (any Error).self) { try await JournalGenerationStage.validateActive(directory: opened.directory, ring: opened.ring, material: material) }
        await #expect(throws: (any Error).self) { try await storage.updatePolicy(JournalSecurityPolicy()) }
    }
    @Test func noSpaceDuringStagingPreservesAuthoritativeSourceAndNativeKey() async throws {
        let (storage, keys, code, id, entry) = try await M7StorageControllerTests.fixture()
        let ringMaterial = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: ringMaterial)
        let parent = storage.directory.appendingPathComponent("generations")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        await #expect(throws: (any Error).self) {
            try await JournalGenerationStage.prepareAsync(documents: [.entry(entry)], directory: storage.publisher.directory(ring.generationID), ring: ring, ordinaryKey: ringMaterial.ordinary) { point in
                if point == .recordsSaved { throw POSIXError(.ENOSPC) }
            }
        }
        #expect(try storage.publisher.currentBytes() == nil && keys.contains(id))
        #expect(FileManager.default.fileExists(atPath: storage.directory.appendingPathComponent("journal.store").path))
    }

    @Test func originalCompanionReferencesResolveAndPDFIncludesBoundedImagePreview() async throws {
        let mediaRoot = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: mediaRoot, withIntermediateDirectories: false)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 32, height: 32)) }
        let bytes = try #require(image.jpegData(compressionQuality: 0.8)), input = mediaRoot.appendingPathComponent("Synthetic.jpg")
        try bytes.write(to: input)
        let media = AttachmentStore(directory: mediaRoot, keyID: UUID(), key: SymmetricKey(size: .bits256))
        var entry = JournalEntry(); entry.draft = false
        var photo = try await media.importFile(input, entryID: entry.id, kind: .photo, name: "Unsafe/filename.jpg", type: "public.jpeg")
        let thumbnail = try await media.importFile(input, entryID: entry.id, kind: .photo, name: "Thumbnail.jpg", type: "public.jpeg")
        photo.thumbnail = .init(id: thumbnail.objectID!, key: thumbnail.key!, size: bytes.count); entry.attachments = [photo]
        let item = JournalReadableExport.Item(value: .init(entry: entry, moods: [], labels: [], vocabulary: []), mediaRoot: mediaRoot)
        for format in JournalAuthorization.Export.Format.allCases {
            let folder = try JournalTransferFiles.create(); defer { try? JournalTransferFiles.remove(folder) }
            let output = try await JournalReadableExport.create([item], options: .init(ids: [entry.id], format: format, attachments: true, revision: 0), directory: folder)
            let originals = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil).filter { ["jpg", "jpeg"].contains($0.pathExtension) }
            let original = try #require(originals.first); #expect(originals.count == 1 && original.lastPathComponent != photo.name)
            #expect(try Data(contentsOf: original) == bytes)
            let document = output.appendingPathComponent("Journal." + (format == .text ? "txt" : format == .markdown ? "md" : "pdf"))
            if format == .pdf { #expect(PDFDocument(url: document)?.pageCount == 2) }
            else { #expect(try String(contentsOf: document, encoding: .utf8).contains(original.lastPathComponent)) }
        }
    }

    @Test func legacyDeletionMarkerRemainsRecoverableAfterItsDirectoryDisappears() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent("sulat-deletion-v1-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let keys = SyntheticJournalKeys(), proof = SyntheticJournalKeys(), id = UUID()
        try await keys.insert(Data(repeating: 9, count: 32), id: id, access: .unlocked)
        let deletion = JournalDeletion(root: root, service: "synthetic.legacy.delete", keys: keys, proofKeys: proof)
        try await deletion.request()
        let marker = try JSONDecoder().decode(JournalDeletion.Marker.self, from: Data(contentsOf: deletion.markerURL))
        let bytes = try await proof.read(marker.keyID, reason: "Synthetic compatibility fixture", interaction: true)
        let aad = Data(("sulat.local-deletion/1/synthetic.legacy.delete/" + root.standardizedFileURL.path).utf8)
        let legacy = try JournalDeletion.Marker(version: 1, keyID: marker.keyID, authentication: SecurityKeyring.seal(Data(), key: bytes, aad: aad))
        try JSONEncoder().encode(legacy).write(to: deletion.markerURL)
        keys.failRetirement(id)
        await #expect(throws: (any Error).self) { try await deletion.finishAtColdLaunch() }
        #expect(try deletion.isPending() && !FileManager.default.fileExists(atPath: root.path))
        keys.failRetirement(nil)
        // A new controller models the next cold process, without depending on a cached URL resolution.
        try await JournalDeletion(root: root, service: "synthetic.legacy.delete", keys: keys, proofKeys: proof).finishAtColdLaunch()
        #expect(try !deletion.isPending() && !keys.contains(id))
    }

}
