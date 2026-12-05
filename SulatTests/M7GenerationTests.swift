import CryptoKit
import Foundation
import Testing
@testable import sulat

@MainActor struct M7GenerationTests {
    // SwiftData can retain open SQLite descriptors after scope exit; leave tiny synthetic stores in tmp until process cleanup.
    private func root() throws -> URL {
        let url = URL.temporaryDirectory.appendingPathComponent("sulat-generation-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func values() -> [JournalDocument] {
        var entry = JournalEntry(); entry.body = "SYNTHETIC_GENERATION_SECRET"; entry.tagIDs = [UUID(), UUID()]
        var deleted = JournalEntry(); deleted.deletedAt = Date()
        return [.entry(entry), .entry(deleted), .catalog(JournalCatalog())]
    }
    @Test func oldRepositoryRekeysIntoRecoverableIsolatedGeneration() throws {
        let root = try root()
        let vault = JournalVault(directory: root.appendingPathComponent("legacy"), service: "sulat.generation.test." + UUID().uuidString)
        let code = try vault.enroll()
        let (oldID, oldKey) = try vault.recover(code: code)
        let original = values()
        let source = try JournalRepository(url: vault.storeURL, keyID: oldID, key: oldKey)
        try source.saveDocuments(original)
        let originalManifest = try Data(contentsOf: vault.directory.appendingPathComponent("vault.json"))
        let material = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: material)
        let target = root.appendingPathComponent("replacement")
        try JournalGenerationStage.prepare(documents: source.documents(), directory: target, ring: ring, ordinaryKey: material.ordinary)
        let recovered = try ring.recover(code: code)
        let actual = try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: recovered.ordinary)
        #expect(Set(actual.map(\.id)) == Set(original.map(\.id)))
        #expect(try source.documents().contains(original[0]))
        #expect(try Data(contentsOf: vault.directory.appendingPathComponent("vault.json")) == originalManifest)
        #expect(try vault.recover(code: code).0 == oldID)
        #expect(throws: (any Error).self) {
            try JournalRepository(url: target.appendingPathComponent("journal.store"), keyID: oldID, key: oldKey, allowsSave: false).documents()
        }
        #expect(throws: (any Error).self) {
            try JournalGenerationStage.prepare(documents: [], directory: target, ring: ring, ordinaryKey: material.ordinary)
        }
        for file in try FileManager.default.contentsOfDirectory(at: target, includingPropertiesForKeys: nil) {
            #expect(try Data(contentsOf: file).range(of: Data("SYNTHETIC_GENERATION_SECRET".utf8)) == nil)
        }
    }

    @Test func everyInterruptionPreservesSourceAndRequiresCompletedSnapshot() throws {
        let root = try root()
        let key = SymmetricKey(size: .bits256), id = UUID(), original = values()
        let source = try JournalRepository(url: root.appendingPathComponent("old.store"), keyID: id, key: key)
        try source.saveDocuments(original)
        let sourceDigest = try source.encryptedSnapshotDigest()
        for point in JournalGenerationStage.Checkpoint.allCases {
            let material = SecurityKeyring.Material()
            let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
            let target = root.appendingPathComponent(UUID().uuidString)
            #expect(throws: POSIXError.self) {
                try JournalGenerationStage.prepare(documents: source.documents(), directory: target, ring: ring, ordinaryKey: material.ordinary) {
                    if $0 == point { throw POSIXError(.ENOSPC) }
                }
            }
            #expect(try source.encryptedSnapshotDigest() == sourceDigest)
            #expect(try source.documents().count == original.count)
            if point == .completionWritten {
                #expect(try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary).count == original.count)
            } else {
                #expect(throws: (any Error).self) { try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary) }
            }
        }
    }

    @Test func authenticatedCompletionRejectsValidRowReplacementAndWrongGeneration() throws {
        let root = try root()
        let material = SecurityKeyring.Material(), original = values()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
        let target = root.appendingPathComponent("replacement")
        try JournalGenerationStage.prepare(documents: original, directory: target, ring: ring, ordinaryKey: material.ordinary)
        #expect(throws: (any Error).self) { try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: UUID(), ordinaryKey: material.ordinary) }
        guard case .entry(var entry) = original[0] else { return }
        entry.body = "synthetic later revision"
        try JournalRepository(url: target.appendingPathComponent("journal.store"), keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary)).save(entry)
        #expect(throws: (any Error).self) { try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary) }
    }

    @Test func refusesSymlinkDestinationAndMissingOrTamperedCompletion() throws {
        let root = try root()
        let material = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
        let target = root.appendingPathComponent("replacement"), alias = root.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: root)
        #expect(throws: (any Error).self) {
            try JournalGenerationStage.prepare(documents: values(), directory: alias.appendingPathComponent("forbidden"), ring: ring, ordinaryKey: material.ordinary)
        }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("forbidden").path))
        try JournalGenerationStage.prepare(documents: values(), directory: target, ring: ring, ordinaryKey: material.ordinary)
        let marker = target.appendingPathComponent("complete"), original = try Data(contentsOf: marker)
        var corrupted = original; corrupted[corrupted.count - 1] ^= 1
        try corrupted.write(to: marker)
        #expect(throws: (any Error).self) { try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary) }
        try FileManager.default.removeItem(at: marker)
        #expect(throws: (any Error).self) { try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary) }
    }
}
