import CryptoKit
import Foundation
import Security
import SwiftData
import Testing
@testable import sulat

@MainActor struct JournalStorageTests {
    @Test func automaticEncryptionSurvivesRelaunchAndMissingKeyNeverReenrolls() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.automatic." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let vault = JournalVault(directory: root, service: service)
        try vault.enrollOnDevice() // Simulate interruption after manifest commit, before opening the store.
        let id = try #require(try vault.manifest()).keyID
        #expect(throws: (any Error).self) { try vault.enrollOnDevice() }
        let session = JournalSession(directory: root, service: service, automaticSetup: true)
        await session.start()
        #expect(session.status == .ready && session.recoveryDeferred && session.recoveryCode == nil)
        #expect(try vault.manifest()?.keyID == id)
        var entry = JournalEntry(); entry.body = "SYNTHETIC_AUTOMATIC_SECRET_867"
        _ = try session.save(entry, draft: false)
        let restarted = JournalSession(directory: root, service: service, automaticSetup: true)
        await restarted.start()
        #expect(restarted.status == .ready && restarted.active.contains { $0.body == entry.body })
        let manifest = try Data(contentsOf: root.appendingPathComponent("vault.json"))
        #expect(try vault.manifest()?.wrappedKey.isEmpty == true)
        #expect(throws: (any Error).self) { try vault.recover(code: SecurityKeyring.newRecoveryCode()) }
        let keyStore = DeviceKeyStore(service: service)
        try keyStore.remove(id)
        let unavailable = JournalSession(directory: root, service: service, automaticSetup: true)
        await unavailable.start()
        #expect(unavailable.status == .recovery && unavailable.recoveryDeferred && unavailable.active.isEmpty)
        #expect(try Data(contentsOf: root.appendingPathComponent("vault.json")) == manifest)
        #expect(try vault.manifest()?.keyID == id)
    }

    @Test func automaticSetupPreservesExistingUnverifiedRecovery() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.legacy.setup." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let vault = JournalVault(directory: root, service: service)
        let code = try vault.enroll()
        let original = try Data(contentsOf: root.appendingPathComponent("vault.json"))
        let session = JournalSession(directory: root, service: service, automaticSetup: true)
        await session.start()
        #expect(session.status == .verification)
        #expect(try Data(contentsOf: root.appendingPathComponent("vault.json")) == original)
        await session.recover(code)
        #expect(session.status == .ready && !session.recoveryDeferred)
    }

    @Test func deferredRecoveryUpgradeRequiresAuthenticationAndEnablesRecoverableBackup() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.deferred.upgrade." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let vault = JournalVault(directory: root, service: service)
        let session = JournalSession(directory: root, service: service, automaticSetup: true)
        await session.start()
        #expect(session.status == .ready && session.recoveryDeferred)
        var entry = JournalEntry(); entry.body = "Synthetic deferred recovery entry"
        _ = try session.save(entry, draft: false)
        let (id, key) = try vault.unlock()
        let keys = SyntheticJournalKeys()
        try await keys.insert(key.withUnsafeBytes { Data($0) }, id: id, access: .unlocked)
        let storage = JournalSecurityStorage(directory: root, service: service, keys: keys, ownershipKeys: keys)
        let target = root.appendingPathComponent("synthetic-backup")
        await #expect(throws: (any Error).self) { try await storage.createBackup(at: target) }
        let manifest = try Data(contentsOf: root.appendingPathComponent("vault.json"))
        let code = SecurityKeyring.newRecoveryCode()
        keys.deny(true)
        await #expect(throws: (any Error).self) { try await storage.upgradeWithNewCode(code, policy: JournalSecurityPolicy()) }
        #expect(try storage.publisher.currentBytes() == nil)
        #expect(try Data(contentsOf: root.appendingPathComponent("vault.json")) == manifest)
        keys.deny(false)
        try await storage.upgradeWithNewCode(code, policy: JournalSecurityPolicy())
        let opened = try #require(try await storage.load(interaction: false))
        #expect(try opened.ring.recover(code: code).ordinary == opened.ordinaryKey)
        #expect(try JournalRepository(url: opened.directory.appendingPathComponent("journal.store"), keyID: opened.ring.ordinaryID,
                                    key: SymmetricKey(data: opened.ordinaryKey), allowsSave: false).documents().contains(.entry(try #require(session.active.first))))
        _ = try await storage.createBackup(at: target)
        let backup = try JournalBackupPackage.validate(target, code: code, staging: root.appendingPathComponent("validated-backup"))
        #expect(backup.snapshot.documents.contains { if case .entry(let value) = $0 { return value.body == entry.body }; return false })
        #expect(!keys.contains(id))
    }

    @Test func diskCRUDLabelsAndCiphertextPrivacy() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store")
        let key = SymmetricKey(size: .bits256), keyID = UUID()
        var entry = JournalEntry(); entry.title = "SYNTHETIC_PRIVATE_TITLE_781"; entry.body = "SYNTHETIC_PRIVATE_BODY_891"
        let label = JournalLabel(name: "SYNTHETIC_PRIVATE_LABEL_677", isTag: true)
        entry.tagIDs = [label.id]
        let repository = try JournalRepository(url: url, keyID: keyID, key: key)
        try repository.save(entry)
        try repository.saveCatalog(JournalCatalog(labels: [label]), updating: [entry])
        let reopened = try JournalRepository(url: url, keyID: keyID, key: key)
        #expect(try reopened.documents().count == 2)
        entry.draft = false; entry.favorite = true
        try reopened.save(entry)
        let third = try JournalRepository(url: url, keyID: keyID, key: key)
        let documents = try third.documents()
        #expect(documents.contains { if case .entry(let value) = $0 { return value == entry }; return false })
        entry.deletedAt = Date(); try third.save(entry)
        #expect(try third.documents().contains { if case .entry(let value) = $0 { return value.deletedAt != nil }; return false })
        for file in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            let bytes = try Data(contentsOf: file)
            for secret in [entry.title, entry.body, label.name] { #expect(bytes.range(of: Data(secret.utf8)) == nil) }
        }
        let wrong = try JournalRepository(url: url, keyID: keyID, key: SymmetricKey(size: .bits256))
        #expect(throws: (any Error).self) { try wrong.documents() }
        #expect(throws: (any Error).self) { try third.save(JournalEntry(draft: false)) }
    }

    @Test func failedReadOnlySaveRetainsPriorRevision() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        var entry = JournalEntry(); entry.body = "synthetic prior revision"
        try JournalRepository(url: url, keyID: keyID, key: key).save(entry)
        let readOnly = try JournalRepository(url: url, keyID: keyID, key: key, allowsSave: false)
        var changed = entry; changed.body = "synthetic unsaved revision"
        #expect(throws: (any Error).self) { try readOnly.save(changed) }
        let values = try JournalRepository(url: url, keyID: keyID, key: key).documents()
        #expect(values.contains { if case .entry(let value) = $0 { return value == entry }; return false })
    }

    @Test func duplicateIdentityFailsWithoutDiscard() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try JournalRepository(url: root.appendingPathComponent("journal.store"), keyID: UUID(), key: SymmetricKey(size: .bits256))
        let id = UUID(), context = ModelContext(repository.container)
        context.insert(JournalSchemaV1.Envelope(id: id, keyID: UUID(), encrypted: Data()))
        context.insert(JournalSchemaV1.Envelope(id: id, keyID: UUID(), encrypted: Data()))
        try context.save()
        #expect(throws: (any Error).self) { try repository.documents() }
        #expect(try context.fetchCount(FetchDescriptor<JournalSchemaV1.Envelope>()) == 2)
    }

    @Test func recoveryEnrollmentInterruptionAndMissingKey() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.vault." + UUID().uuidString
        let vault = JournalVault(directory: root, service: service)
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let code = try vault.enroll()
        let initial = try Data(contentsOf: root.appendingPathComponent("vault.json"))
        #expect(throws: (any Error).self) { try vault.enroll() }
        #expect(throws: (any Error).self) { try vault.unlock() }
        #expect(throws: (any Error).self) { try vault.recover(code: Data(repeating: 0, count: 32).base64EncodedString()) }
        #expect(try Data(contentsOf: root.appendingPathComponent("vault.json")) == initial)
        let recovered = try JournalVault(directory: root, service: service).recover(code: code)
        var entry = JournalEntry(); entry.body = "synthetic recovery fixture"
        try JournalRepository(url: vault.storeURL, keyID: recovered.0, key: recovered.1).save(entry)
        try vault.activateRecoveredKey(recovered)
        let keyMatches = try vault.unlock().1.withUnsafeBytes { Data($0) } == recovered.1.withUnsafeBytes { Data($0) }
        #expect(keyMatches)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
        #expect(throws: JournalVault.Failure.missingKey) { try vault.unlock() }
        let restored = try vault.recover(code: code)
        #expect(try JournalRepository(url: vault.storeURL, keyID: restored.0, key: restored.1).documents().count == 1)
        try vault.activateRecoveredKey(restored)
        #expect(try Data(contentsOf: root.appendingPathComponent("vault.json")).range(of: Data(code.utf8)) == nil)
    }

    @Test func sessionDraftCommitDuplicateUnlinkAndDelete() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.session." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let session = JournalSession(directory: root, service: service)
        await session.start(); #expect(session.status == .enrollment)
        session.enroll(); await session.recover(try #require(session.recoveryCode))
        #expect(session.status == .ready)
        try session.addLabel("Synthetic tag", isTag: true)
        let label = try #require(session.catalog.labels.first)
        var entry = JournalEntry(); entry.body = "synthetic draft"; entry.tagIDs = [label.id]
        entry = try session.save(entry, draft: true)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.active.first?.draft == true)
        entry = try reopened.save(entry, draft: false)
        try reopened.duplicate(entry)
        #expect(Set(reopened.active.map(\.id)).count == 2)
        try reopened.removeLabel(label)
        #expect(reopened.active.allSatisfy { $0.tagIDs.isEmpty })
        for value in reopened.active { try reopened.delete(value) }
        let final = JournalSession(directory: root, service: service); await final.start()
        #expect(final.active.isEmpty); #expect(final.entries.count == 2)
    }

    @Test func dateGroupingUsesStoredZoneAcrossDST() throws {
        var entry = JournalEntry()
        entry.timeZoneID = "America/Los_Angeles"
        entry.eventDate = try #require(ISO8601DateFormatter().date(from: "2026-03-08T09:30:00Z"))
        let before = entry.day
        entry.eventDate = entry.eventDate.addingTimeInterval(3600)
        #expect(entry.day == before)
        entry.timeZoneID = "Asia/Manila"
        #expect(entry.day != before)
    }
}

// Test-only next-schema candidate exercises migration from the exact production v1 disk schema.
// This is not a second production schema and never opens the owner's library.
enum JournalNextSchemaProbe: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { [Envelope.self] }
    @Model final class Envelope {
        var id: UUID
        var keyID: UUID
        var encrypted: Data
        var futureMarker: String?
        init(id: UUID, keyID: UUID, encrypted: Data) { self.id = id; self.keyID = keyID; self.encrypted = encrypted }
    }
}
enum JournalProbeMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [JournalSchemaV1.self, JournalNextSchemaProbe.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: JournalSchemaV1.self, toVersion: JournalNextSchemaProbe.self)] }
}
extension JournalStorageTests {
    @Test func productionV1FixtureMigratesWithoutChangingCiphertext() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        var entry = JournalEntry(); entry.body = "synthetic production v1 migration"
        try JournalRepository(url: url, keyID: keyID, key: key).save(entry)
        let container = try LocalStore.open(schema: Schema(versionedSchema: JournalNextSchemaProbe.self), migrationPlan: JournalProbeMigration.self, at: url)
        let row = try #require(container.mainContext.fetch(FetchDescriptor<JournalNextSchemaProbe.Envelope>()).first)
        #expect(row.id == entry.id); #expect(row.keyID == keyID); #expect(row.futureMarker == nil)
        let cipher = try JSONDecoder().decode(EncryptedJournalPayload.self, from: row.encrypted)
        let data = try JournalCipher.open(cipher, entryID: entry.id, keyID: keyID, key: key)
        let document = try JSONDecoder().decode(JournalDocument.self, from: data)
        #expect({ if case .entry(let value) = document { return value == entry }; return false }())
    }
}
extension JournalStorageTests {
    @Test func combinedQueryExcludesDeletedAndUnmatchedEntries() {
        let category = UUID(), tag = UUID(), now = Date()
        var entry = JournalEntry(); entry.body = "Synthetic café memory"; entry.favorite = true
        entry.categoryID = category; entry.tagIDs = [tag]; entry.eventDate = now
        let query = JournalQuery(text: "cafe", favoritesOnly: true, categoryID: category, tagID: tag, interval: now.addingTimeInterval(-1)...now.addingTimeInterval(1))
        #expect(query.includes(entry))
        var value = entry; value.favorite = false; #expect(!query.includes(value))
        value = entry; value.categoryID = nil; #expect(!query.includes(value))
        value = entry; value.tagIDs = []; #expect(!query.includes(value))
        value = entry; value.deletedAt = now; #expect(!query.includes(value))
        value = entry; value.eventDate = now.addingTimeInterval(2); #expect(!query.includes(value))
    }
    @Test func thousandRecordBatchRead() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let repository = try JournalRepository(url: url, keyID: keyID, key: key)
        let context = ModelContext(repository.container); context.autosaveEnabled = false
        for _ in 0..<1000 {
            var entry = JournalEntry(); entry.body = String(repeating: "synthetic text ", count: 80)
            let bytes = try JSONEncoder().encode(JournalDocument.entry(entry))
            let cipher = try JournalCipher.seal(bytes, entryID: entry.id, keyID: keyID, key: key)
            context.insert(JournalSchemaV1.Envelope(id: entry.id, keyID: keyID, encrypted: try JSONEncoder().encode(cipher)))
        }
        try context.save()
        let start = ContinuousClock.now
        let documents = try repository.documents()
        let elapsed = start.duration(to: .now)
        #expect(documents.count == 1000)
        print("M2 synthetic 1000-record decode duration: \(elapsed)")
    }
    @Test func cancelledAutosaveCannotCommitStaleRevision() async {
        let saver = DraftAutosave(wait: { await Task.yield() })
        var saved = 0
        saver.schedule { saved = 1 }
        saver.cancel()
        for _ in 0..<10 { await Task.yield() }
        #expect(saved == 0)
        saver.schedule { saved = 2 }
        for _ in 0..<100 where saved == 0 { await Task.yield() }
        #expect(saved == 2)
    }
}

@MainActor struct JournalDeviceProtectionTests {
    @Test func productionStoreAndSidecarsHaveCompleteProtection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let vault = JournalVault(directory: root, service: "sulat.tests.protection." + UUID().uuidString)
        _ = try vault.enroll()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try JournalRepository(url: vault.storeURL, keyID: UUID(), key: SymmetricKey(size: .bits256))
        var entry = JournalEntry(); entry.body = "synthetic protection fixture"
        try repository.save(entry)
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        #expect(files.contains { $0.lastPathComponent == "journal.store" })
        for file in files {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect((attributes[.protectionKey] as? String) == FileProtectionType.complete.rawValue)
        }
        #expect(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup != true)
    }
}
extension JournalStorageTests {
    @Test func missingEstablishedDatabaseCannotBecomeEmptyLibrary() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let vault = JournalVault(directory: root, service: "sulat.tests.missing." + UUID().uuidString)
        _ = try vault.enroll()
        try Data("synthetic store sentinel".utf8).write(to: vault.storeURL)
        try vault.markLibraryCreated()
        try FileManager.default.removeItem(at: vault.storeURL)
        #expect(throws: JournalVault.Failure.incompleteLibrary) { try vault.manifest() }
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("vault.json").path))
        #expect(!FileManager.default.fileExists(atPath: vault.storeURL.path))
    }
}
extension JournalStorageTests {
    @Test func authenticWrapperForWrongLibraryCannotReplaceDeviceKey() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.wrapper." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let session = JournalSession(directory: root, service: service)
        await session.start(); session.enroll()
        await session.recover(try #require(session.recoveryCode))
        var entry = JournalEntry(); entry.body = "synthetic protected original"
        _ = try session.save(entry, draft: false)
        let vault = JournalVault(directory: root, service: service)
        let loadedManifest = try vault.manifest()
        let original = try #require(loadedManifest)
        let originalKey = try vault.unlock().1.withUnsafeBytes { Data($0) }
        let wrongKey = SymmetricKey(size: .bits256), wrongRecovery = SymmetricKey(size: .bits256)
        let aad = Data("sulat.vault/1/\(original.keyID.uuidString)".utf8)
        let wrapper = try #require(AES.GCM.seal(wrongKey.withUnsafeBytes { Data($0) }, using: wrongRecovery, authenticating: aad).combined)
        let altered = JournalVault.Manifest(version: 1, keyID: original.keyID, wrappedKey: wrapper, verified: true, libraryCreated: true)
        let manifestURL = root.appendingPathComponent("vault.json")
        try JSONEncoder().encode(altered).write(to: manifestURL)
        let attempt = JournalSession(directory: root, service: service)
        await attempt.recover(wrongRecovery.withUnsafeBytes { Data($0).base64EncodedString() })
        #expect(attempt.status == .failed)
        let keyUnchanged = try vault.unlock().1.withUnsafeBytes { Data($0) } == originalKey
        #expect(keyUnchanged)
        try JSONEncoder().encode(original).write(to: manifestURL)
        await attempt.start()
        #expect(attempt.active.first?.body == entry.body)
    }
}
extension JournalStorageTests {
    @Test func setupInterruptedBeforeCodeDisplayCanRestartWithoutDeletingWrapper() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let vault = JournalVault(directory: root, service: "sulat.tests.pending." + UUID().uuidString)
        let oldCode = try vault.enroll()
        let oldWrapper = try Data(contentsOf: root.appendingPathComponent("vault.json"))
        let newCode = try vault.restartUnverifiedEnrollment()
        #expect(newCode != oldCode)
        #expect(throws: (any Error).self) { try vault.recover(code: oldCode) }
        _ = try vault.recover(code: newCode)
        let archives = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("pending-wrapper-") }
        #expect(archives.count == 1)
        #expect(try Data(contentsOf: #require(archives.first)) == oldWrapper)
        try Data("synthetic database sentinel".utf8).write(to: vault.storeURL)
        #expect(throws: (any Error).self) { try vault.restartUnverifiedEnrollment() }
        #expect(try Data(contentsOf: vault.storeURL) == Data("synthetic database sentinel".utf8))
    }
}
