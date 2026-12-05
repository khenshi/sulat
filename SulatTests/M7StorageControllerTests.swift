import CryptoKit
import Foundation
import Security
import Testing
@testable import sulat

final class SyntheticJournalKeys: JournalKeyAccess, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UUID: (Data, DeviceKeyStore.Access)] = [:]
    private var denied = false
    private var failingRetirement: UUID?
    private var accesses: [UUID] = []
    private var heldID: UUID?
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func holdRead(_ id: UUID) { lock.withLock { heldID = id } }
    var hasWaitingRead: Bool { lock.withLock { !waiters.isEmpty } }
    func releaseReads() {
        let pending = lock.withLock { let value = waiters; waiters = []; heldID = nil; return value }
        for waiter in pending { waiter.resume() }
    }
    func deny(_ value: Bool) { lock.withLock { denied = value } }
    func failRetirement(_ value: UUID?) { lock.withLock { failingRetirement = value } }
    func identities() throws -> Set<UUID> { lock.withLock { Set(values.keys) } }
    func contains(_ id: UUID) -> Bool { lock.withLock { values[id] != nil } }
    var authenticatedIDs: [UUID] { lock.withLock { accesses } }
    func insert(_ bytes: Data, id: UUID, access: DeviceKeyStore.Access) async throws {
        try lock.withLock {
            guard values[id] == nil else { throw DeviceKeyStore.Failure.keychain(errSecDuplicateItem) }
            values[id] = (bytes, access)
        }
    }
    func read(_ id: UUID, reason: String, interaction: Bool) async throws -> Data {
        try Task.checkCancellation()
        let bytes = try lock.withLock {
            guard let value = values[id] else { throw DeviceKeyStore.Failure.keychain(errSecItemNotFound) }
            if value.1 != .unlocked {
                guard interaction else { throw DeviceKeyStore.Failure.keychain(errSecInteractionNotAllowed) }
                guard !denied else { throw DeviceKeyStore.Failure.keychain(errSecAuthFailed) }
                accesses.append(id)
            }
            return value.0
        }
        if lock.withLock({ heldID == id }) {
            await withCheckedContinuation { continuation in lock.withLock { waiters.append(continuation) } }
        }
        // Deliberately permit a late result in this test double to verify session epoch rejection.
        return bytes
    }
    func remove(_ id: UUID) throws {
        try lock.withLock {
            guard failingRetirement != id else { throw DeviceKeyStore.Failure.keychain(errSecNotAvailable) }
            values.removeValue(forKey: id)
        }
    }
}

@MainActor struct M7StorageControllerTests {
    static func fixture() async throws -> (JournalSecurityStorage, SyntheticJournalKeys, String, UUID, JournalEntry) {
        let root = URL.temporaryDirectory.appendingPathComponent("sulat-security-controller-" + UUID().uuidString)
        let vault = JournalVault(directory: root, service: "sulat.synthetic." + UUID().uuidString)
        let code = try vault.enroll(), (oldID, oldKey) = try vault.recover(code: code)
        var entry = JournalEntry(); entry.body = "Synthetic legacy content"; entry.draft = false
        let repository = try JournalRepository(url: vault.storeURL, keyID: oldID, key: oldKey)
        try repository.save(entry)
        var manifest = try #require(try vault.manifest()); manifest.verified = true; manifest.libraryCreated = true
        try JSONEncoder().encode(manifest).write(to: root.appendingPathComponent("vault.json"))
        let keys = SyntheticJournalKeys()
        try await keys.insert(oldKey.withUnsafeBytes { Data($0) }, id: oldID, access: .unlocked)
        return (JournalSecurityStorage(directory: root, service: vault.service, keys: keys), keys, code, oldID, entry)
    }
    @Test func upgradeLocksActualOrdinaryKeyAndProtectionRotatesItWithoutRecoverySecret() async throws {
        let (storage, keys, code, oldID, entry) = try await Self.fixture()
        var policy = JournalSecurityPolicy(); policy.appLock = true
        try await storage.upgrade(code: code, policy: policy)
        #expect(!keys.contains(oldID))
        await #expect(throws: (any Error).self) { try await storage.load(interaction: false) }
        let opened = try #require(try await storage.load(interaction: true))
        #expect(opened.ring.policy.appLock)
        #expect(try opened.ring.recover(code: code).ordinary == opened.ordinaryKey)
        #expect(keys.authenticatedIDs.contains(opened.ring.maintenanceID) && keys.authenticatedIDs.contains(opened.ring.ordinaryID))
        try await storage.protection(entryID: entry.id, protect: true)
        #expect(!keys.contains(opened.ring.ordinaryID))
        let protected = try #require(try await storage.load(interaction: true))
        let documents = try JournalRepository(url: protected.directory.appendingPathComponent("journal.store"), keyID: protected.ring.ordinaryID, key: SymmetricKey(data: protected.ordinaryKey), allowsSave: false).documents()
        #expect(documents.contains { if case .sealed(let s) = $0 { return s.id == entry.id }; return false })
        #expect(!documents.contains { if case .entry = $0 { return true }; return false })
        try await storage.protection(entryID: entry.id, protect: false)
        let restored = try #require(try await storage.load(interaction: true))
        #expect(try JournalRepository(url: restored.directory.appendingPathComponent("journal.store"), keyID: restored.ring.ordinaryID, key: SymmetricKey(data: restored.ordinaryKey), allowsSave: false).documents().contains(.entry(entry)))
    }
    @Test func deniedSetupAndWrongRecoveryCodeKeepLegacyAuthoritative() async throws {
        let (storage, keys, code, oldID, _) = try await Self.fixture()
        await #expect(throws: (any Error).self) { try await storage.upgrade(code: SecurityKeyring.newRecoveryCode(), policy: JournalSecurityPolicy()) }
        #expect(try storage.publisher.currentBytes() == nil && keys.contains(oldID))
        keys.deny(true)
        await #expect(throws: (any Error).self) { try await storage.upgrade(code: code, policy: JournalSecurityPolicy()) }
        #expect(try storage.publisher.currentBytes() == nil && keys.contains(oldID))
        keys.deny(false)
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        #expect(try await storage.load(interaction: false) != nil)
    }
    @Test func failedRetirementStaysPendingAndResumesForward() async throws {
        let (storage, keys, code, oldID, _) = try await Self.fixture()
        keys.failRetirement(oldID)
        await #expect(throws: (any Error).self) { try await storage.upgrade(code: code, policy: JournalSecurityPolicy()) }
        #expect(keys.contains(oldID))
        await #expect(throws: (any Error).self) { try await storage.load(interaction: false) }
        keys.failRetirement(nil)
        try await storage.resume()
        #expect(!keys.contains(oldID))
        #expect(try await storage.load(interaction: false) != nil)
    }
    @Test func recoveryRotationRetiresAllOldRootsAndOldCodeCannotOpenNewData() async throws {
        let (storage, keys, code, _, entry) = try await Self.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        try await storage.protection(entryID: entry.id, protect: true)
        let before = try #require(try await storage.load(interaction: false))
        let oldMaterial = try before.ring.recover(code: code)
        let newCode = SecurityKeyring.newRecoveryCode()
        var policy = before.ring.policy; policy.biometrics = true
        try await storage.rotateRecovery(newCode: newCode, policy: policy)
        let after = try #require(try await storage.load(interaction: false))
        for id in [before.ring.ordinaryID, before.ring.protectedID, before.ring.maintenanceID] { #expect(!keys.contains(id)) }
        #expect(throws: (any Error).self) { try after.ring.recover(code: code) }
        let fresh = try after.ring.recover(code: newCode)
        let documents = try JournalRepository(url: after.directory.appendingPathComponent("journal.store"), keyID: after.ring.ordinaryID, key: SymmetricKey(data: after.ordinaryKey), allowsSave: false).documents()
        let sealed = try #require(documents.compactMap { if case .sealed(let s) = $0 { return s }; return nil }.first)
        #expect(throws: (any Error).self) { try sealed.open(expectedEntryID: entry.id, libraryID: after.ring.libraryID, protectedKeyID: after.ring.protectedID, protectedKey: oldMaterial.protected) }
        #expect(try sealed.open(expectedEntryID: entry.id, libraryID: after.ring.libraryID, protectedKeyID: after.ring.protectedID, protectedKey: fresh.protected).entry.body == entry.body)
    }
    @Test func lostLegacyCodeCanRotateOnlyAfterOwnerAuthenticationAndRekeysMedia() async throws {
        let (old, keys, oldCode, oldID, original) = try await Self.fixture()
        let bytes = try await keys.read(oldID, reason: "Synthetic legacy fixture", interaction: false)
        let media = AttachmentStore(directory: old.directory, keyID: oldID, key: SymmetricKey(data: bytes))
        let file = old.directory.appendingPathComponent("Synthetic.input"), contents = Data("Synthetic original media".utf8)
        try contents.write(to: file)
        var entry = original; let prior = try await media.importFile(file, entryID: entry.id, kind: .document, name: "Synthetic.txt", type: "public.plain-text")
        entry.attachments = [prior]
        try JournalRepository(url: old.directory.appendingPathComponent("journal.store"), keyID: oldID, key: SymmetricKey(data: bytes)).saveDocuments([.entry(entry)])
        let proof = SyntheticJournalKeys()
        let controller = JournalSecurityStorage(directory: old.directory, service: "synthetic.legacy.recovery", keys: keys, ownershipKeys: proof)
        let newCode = SecurityKeyring.newRecoveryCode()
        proof.deny(true)
        await #expect(throws: (any Error).self) { try await controller.upgradeWithNewCode(newCode, policy: JournalSecurityPolicy()) }
        #expect(try controller.publisher.currentBytes() == nil && keys.contains(oldID))
        proof.deny(false)
        try await controller.upgradeWithNewCode(newCode, policy: JournalSecurityPolicy())
        let opened = try #require(try await controller.load(interaction: false)), material = try opened.ring.recover(code: newCode)
        #expect(!keys.contains(oldID))
        #expect(throws: (any Error).self) { try opened.ring.recover(code: oldCode) }
        let documents = try await JournalGenerationStage.validateActive(directory: opened.directory, ring: opened.ring, material: material)
        let restored = try #require(documents.compactMap { if case .entry(let e) = $0 { return e }; return nil }.first)
        let attachment = try #require(restored.attachments.first)
        #expect(restored.body == original.body && attachment.objectID != prior.objectID && attachment.key != prior.key)
        let preview = try await AttachmentStore(directory: opened.directory, keyID: opened.ring.ordinaryID, key: SymmetricKey(data: material.ordinary)).preview(attachment)
        #expect(try Data(contentsOf: preview) == contents)
    }

}
