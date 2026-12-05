import CryptoKit
import Foundation
import Testing
@testable import sulat

@MainActor struct M7RestoreTests {
    @Test func replaceRetainsPriorKeysAndRekeysEveryImportedDomain() async throws {
        let (source, _, code, _, entry) = try await M7StorageControllerTests.fixture()
        try await source.upgrade(code: code, policy: JournalSecurityPolicy())
        try await source.protection(entryID: entry.id, protect: true)
        let package = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sulatbackup")
        _ = try await source.createBackup(at: package)
        defer { try? FileManager.default.removeItem(at: package) }
        let (old, keys, oldCode, _, oldEntry) = try await M7StorageControllerTests.fixture()
        try await old.upgrade(code: oldCode, policy: JournalSecurityPolicy())
        let previous = try #require(try await old.load(interaction: false))
        let ownerKeys = SyntheticJournalKeys()
        let destination = JournalSecurityStorage(directory: old.directory, service: "synthetic.restore", keys: keys, ownershipKeys: ownerKeys)
        let stage = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let prepared = try await destination.prepareRestore(from: package, code: code, staging: stage)
        let newCode = SecurityKeyring.newRecoveryCode()
        try await destination.commitRestore(prepared, newCode: newCode)
        let opened = try #require(try await destination.load(interaction: true))
        #expect(opened.ring.policy.appLock && opened.ring.libraryID != previous.ring.libraryID)
        #expect(!keys.contains(previous.ring.ordinaryID) && !keys.contains(previous.ring.maintenanceID))
        #expect(throws: (any Error).self) { try opened.ring.recover(code: code) }
        let material = try opened.ring.recover(code: newCode)
        let docs = try await JournalGenerationStage.validateActive(directory: opened.directory, ring: opened.ring, material: material)
        let sealed = try #require(docs.compactMap { if case .sealed(let s) = $0 { return s }; return nil }.first)
        #expect(try sealed.open(expectedEntryID: entry.id, libraryID: opened.ring.libraryID, protectedKeyID: opened.ring.protectedID, protectedKey: material.protected).entry.body == entry.body)
        let archives = try await destination.retainedArchives()
        #expect(archives.count == 1)
        let retained = try await destination.prepareRetained(try #require(archives.first))
        #expect(retained.backup.snapshot.documents.contains(.entry(oldEntry)))
        try await destination.updatePolicy(JournalSecurityPolicy())
        #expect(try await destination.retainedArchives() == archives)
        try await destination.rotateRecovery(newCode: SecurityKeyring.newRecoveryCode(), policy: JournalSecurityPolicy())
        #expect(try await destination.retainedArchives() == archives)
    }
    @Test func cancelledAndStaleRestoreDoNotReplaceCurrentJournal() async throws {
        let (source, _, code, _, _) = try await M7StorageControllerTests.fixture()
        try await source.upgrade(code: code, policy: JournalSecurityPolicy())
        let package = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sulatbackup")
        _ = try await source.createBackup(at: package)
        let (old, keys, oldCode, _, _) = try await M7StorageControllerTests.fixture()
        try await old.upgrade(code: oldCode, policy: JournalSecurityPolicy())
        let ownership = SyntheticJournalKeys()
        let destination = JournalSecurityStorage(directory: old.directory, service: "synthetic.restore", keys: keys, ownershipKeys: ownership)
        let previous = try old.publisher.currentBytes()
        ownership.deny(true)
        await #expect(throws: (any Error).self) { try await destination.prepareRestore(from: package, code: code, staging: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)) }
        #expect(try old.publisher.currentBytes() == previous)
        ownership.deny(false)
        let prepared = try await destination.prepareRestore(from: package, code: code, staging: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        destination.cancel()
        await #expect(throws: (any Error).self) { try await destination.commitRestore(prepared, newCode: SecurityKeyring.newRecoveryCode()) }
        #expect(try old.publisher.currentBytes() == previous)
    }
}
