import CryptoKit
import Foundation
import Testing
@testable import sulat

@MainActor struct M7BackupTests {
    private func fixture() async throws -> (JournalBackupPackage.Snapshot, String, URL) {
        let (storage, _, code, _, entry) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        try await storage.protection(entryID: entry.id, protect: true)
        let opened = try #require(try await storage.load(interaction: false))
        let material = try opened.ring.recover(code: code)
        let store = AttachmentStore(directory: opened.directory, keyID: opened.ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
        let root = URL.temporaryDirectory.appendingPathComponent("sulat-backup-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let input = root.appendingPathComponent("input.bin"); try Data(repeating: 73, count: 1024 * 1024 + 17).write(to: input)
        var ordinary = JournalEntry(); ordinary.body = "Synthetic Unicode: こんにちは 🌱\nSecond line"; ordinary.draft = false
        var attachment = try await store.importFile(input, entryID: ordinary.id, kind: .document, name: "Synthetic.bin", type: "public.data")
        attachment.deletedAt = Date(); ordinary.attachments = [attachment]
        var mood = MoodCheckIn(level: 3); mood.entryID = ordinary.id
        let repository = try JournalRepository(url: opened.directory.appendingPathComponent("journal.store"), keyID: opened.ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
        try repository.saveDocuments([.entry(ordinary), .mood(mood)])
        let snapshot = try JournalBackupPackage.Snapshot(ring: opened.ring, material: material, documents: repository.documents(), mediaRoot: opened.directory)
        return (snapshot, code, root)
    }
    @Test func codeAndLogicalPackageRestoreWithoutDeviceKeysAndPreserveTombstonedMedia() async throws {
        let (snapshot, code, root) = try await fixture()
        let package = root.appendingPathComponent("Journal.sulatbackup")
        _ = try await JournalBackground.run { try JournalBackupPackage.create(snapshot, directory: package) }
        let staged = root.appendingPathComponent("restored")
        let validated = try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: staged) }
        #expect(Dictionary(uniqueKeysWithValues: validated.snapshot.documents.map { ($0.id, $0) }) == Dictionary(uniqueKeysWithValues: snapshot.documents.map { ($0.id, $0) }))
        #expect(validated.snapshot.material.ordinary == snapshot.material.ordinary)
        #expect(validated.objectCount >= 1)
        let header = try Data(contentsOf: package.appendingPathComponent("header.json"))
        #expect(header.range(of: Data(code.utf8)) == nil)
        for secret in ["Synthetic legacy content", "Synthetic Unicode"] {
            for kind in JournalBackupPackage.Kind.allCases {
                for file in try FileManager.default.contentsOfDirectory(at: package.appendingPathComponent(kind.rawValue), includingPropertiesForKeys: nil) {
                    #expect(try Data(contentsOf: file).range(of: Data(secret.utf8)) == nil)
                }
            }
        }
        // No device-key accessor is supplied to the validator: only serialized content and its separate code.
    }
    @Test func wrongCodeTamperedInventoryMissingRecordExtraFileAndSymlinkAreRejected() async throws {
        let (snapshot, code, root) = try await fixture()
        let package = root.appendingPathComponent("Journal.sulatbackup")
        _ = try await JournalBackground.run { try JournalBackupPackage.create(snapshot, directory: package) }
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.validate(package, code: SecurityKeyring.newRecoveryCode(), staging: root.appendingPathComponent(UUID().uuidString)) } }
        let inventory = package.appendingPathComponent("inventory"), original = try Data(contentsOf: inventory)
        var corrupt = original; corrupt[corrupt.count - 1] ^= 1; try corrupt.write(to: inventory)
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: root.appendingPathComponent(UUID().uuidString)) } }
        try original.write(to: inventory)
        let extra = package.appendingPathComponent("unexpected"); try Data([1]).write(to: extra)
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: root.appendingPathComponent(UUID().uuidString)) } }
        try FileManager.default.removeItem(at: extra)
        let records = package.appendingPathComponent("records"), file = try #require(try FileManager.default.contentsOfDirectory(at: records, includingPropertiesForKeys: nil).first)
        let originalRecord = try Data(contentsOf: file); try FileManager.default.removeItem(at: file)
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: root.appendingPathComponent(UUID().uuidString)) } }
        let outside = root.appendingPathComponent("preserve"); try originalRecord.write(to: outside)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: outside)
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: root.appendingPathComponent(UUID().uuidString)) } }
        #expect(try Data(contentsOf: outside) == originalRecord)
    }
    @Test func unsupportedHeaderAndOversizedExistingEntryFailWithoutPartialBackup() async throws {
        let (snapshot, code, root) = try await fixture()
        let package = root.appendingPathComponent("Journal.sulatbackup")
        _ = try await JournalBackground.run { try JournalBackupPackage.create(snapshot, directory: package) }
        let headerURL = package.appendingPathComponent("header.json")
        var header = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: headerURL)) as? [String: Any])
        header["version"] = 999; try JSONSerialization.data(withJSONObject: header).write(to: headerURL)
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: root.appendingPathComponent(UUID().uuidString)) } }
        var large = JournalEntry(); large.body = String(repeating: "x", count: JournalBackupPackage.maximumRecord + 1)
        let oversized = JournalBackupPackage.Snapshot(ring: snapshot.ring, material: snapshot.material, documents: [.entry(large)], mediaRoot: snapshot.mediaRoot)
        let rejected = root.appendingPathComponent("Oversized.sulatbackup")
        await #expect(throws: (any Error).self) { try await JournalBackground.run { try JournalBackupPackage.create(oversized, directory: rejected) } }
        #expect(!FileManager.default.fileExists(atPath: rejected.path))
        #expect(large.body.utf8.count == JournalBackupPackage.maximumRecord + 1)
    }
    @Test func opaqueMediaBytesAndAllAttachmentKindsSurviveCodeOnlyBackup() async throws {
        let material = SecurityKeyring.Material(), code = SecurityKeyring.newRecoveryCode()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: material)
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let media = AttachmentStore(directory: root, keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
        var entry = JournalEntry(); entry.draft = false
        let source = root.appendingPathComponent("Synthetic.data"), bytes = Data("Opaque media codec fixture — not a native format decoder test".utf8)
        try bytes.write(to: source)
        for kind in JournalAttachment.Kind.allCases {
            if kind == .link { entry.attachments.append(JournalAttachment(kind: .link, name: "Synthetic link", type: "public.url", url: URL(string: "https://example.invalid"))) }
            else { entry.attachments.append(try await media.importFile(source, entryID: entry.id, kind: kind, name: "Synthetic.data", type: "public.data")) }
        }
        let snapshot = JournalBackupPackage.Snapshot(ring: ring, material: material, documents: [.entry(entry)], mediaRoot: root)
        let package = root.appendingPathComponent("AllKinds.sulatbackup")
        _ = try await JournalBackground.run { try JournalBackupPackage.create(snapshot, directory: package) }
        let validated = try await JournalBackground.run { try JournalBackupPackage.validate(package, code: code, staging: root.appendingPathComponent("validated")) }
        let restored = try #require(validated.snapshot.documents.compactMap { if case .entry(let e) = $0 { return e }; return nil }.first)
        #expect(restored == entry && Set(restored.attachments.map(\.kind)) == Set(JournalAttachment.Kind.allCases))
        let reopened = AttachmentStore(directory: validated.snapshot.mediaRoot, keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
        for attachment in restored.attachments where attachment.kind != .link {
            let file = try await reopened.preview(attachment)
            #expect(try Data(contentsOf: file) == bytes)
            await reopened.removePreview(file)
        }
    }

}
