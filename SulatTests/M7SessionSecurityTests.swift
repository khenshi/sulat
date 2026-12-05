import Foundation
import Testing
@testable import sulat

@MainActor struct M7SessionSecurityTests {
    @Test func ordinaryUnlockCannotOpenProtectedEntryAndSelectedEditorUsesIndependentGrant() async throws {
        let (storage, keys, code, _, entry) = try await M7StorageControllerTests.fixture()
        var policy = JournalSecurityPolicy(); policy.appLock = true
        try await storage.upgrade(code: code, policy: policy)
        try await storage.protection(entryID: entry.id, protect: true)
        let ring = try #require(try storage.publisher.keyring())
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start()
        #expect(session.status == .locked && session.entries.isEmpty)
        session.unlock(); await session.waitForUnlock()
        #expect(session.status == .ready && session.entries.isEmpty && session.moods.isEmpty)
        #expect(!keys.authenticatedIDs.contains(ring.protectedID))
        #expect(session.reflectionInput().entries.isEmpty)
        session.openProtectedEntry(entry.id); await session.waitForProtectedEntry()
        let child = try #require(session.protectedChild)
        #expect(child.isProtectedEditing && child.entries.first?.body == entry.body)
        #expect(keys.authenticatedIDs.filter { $0 == ring.protectedID }.count == 1)
        var changed = try #require(child.entries.first); changed.body = "Synthetic changed private text"
        _ = try child.saveEntry(changed, emotion: nil, draft: false)
        #expect(session.entries.isEmpty && session.reflectionInput().entries.isEmpty)
        #expect(try JSONEncoder().encode(session.sealedEntries).range(of: Data(changed.body.utf8)) == nil)
        session.closeProtectedEntry()
        #expect(child.status == .locked && child.entries.isEmpty)
        #expect(throws: (any Error).self) { try child.save(changed, draft: false) }
        session.openProtectedEntry(entry.id); await session.waitForProtectedEntry()
        #expect(session.protectedChild?.entries.first?.body == changed.body)
        #expect(keys.authenticatedIDs.filter { $0 == ring.protectedID }.count == 2)
        session.lock()
        #expect(session.status == .locked && session.protectedChild == nil && session.sealedEntries.isEmpty)
    }
    @Test func monotonicIdleAndProtectedExpiryRevokeActualSessionAccess() async throws {
        let (storage, keys, code, _, entry) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        try await storage.protection(entryID: entry.id, protect: true)
        var instant = ContinuousClock().now
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys, now: { instant })
        await session.start(); session.openProtectedEntry(entry.id); await session.waitForProtectedEntry()
        let child = try #require(session.protectedChild)
        instant = instant.advanced(by: .seconds(61)); session.checkIdle()
        #expect(session.status == .ready && session.protectedChild == nil && child.status == .locked)
        var policy = JournalSecurityPolicy(); policy.appLock = true
        try await storage.updatePolicy(policy)
        session.lock(); await session.start(); session.unlock(); await session.waitForUnlock()
        instant = instant.advanced(by: .seconds(30)); session.noteInteraction()
        instant = instant.advanced(by: .seconds(59)); session.checkIdle()
        #expect(session.status == .ready)
        instant = instant.advanced(by: .seconds(1)); session.checkIdle()
        #expect(session.status == .locked && session.entries.isEmpty)
    }
    @Test func lateNativeCompletionAfterBackgroundCannotReopenJournal() async throws {
        let (storage, keys, code, _, _) = try await M7StorageControllerTests.fixture()
        var policy = JournalSecurityPolicy(); policy.appLock = true
        try await storage.upgrade(code: code, policy: policy)
        let ring = try #require(try storage.publisher.keyring())
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start(); keys.holdRead(ring.ordinaryID); session.unlock()
        for _ in 0..<1000 { if keys.hasWaitingRead { break }; await Task.yield() }
        #expect(keys.hasWaitingRead)
        session.lock(); keys.releaseReads()
        await session.waitForUnlock()
        #expect(session.status == .locked && session.entries.isEmpty && session.protectedChild == nil)
    }
    @Test func lateNativeTransferCallbackCannotReopenRevokedSession() async throws {
        let (storage, keys, _, _, _) = try await M7StorageControllerTests.fixture()
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start()
        let folder = try JournalTransferFiles.create(), token = session.accessEpoch
        session.transferDirectory = folder; session.transferURL = folder.appendingPathComponent("Synthetic.txt")
        try Data("Synthetic".utf8).write(to: session.transferURL!)
        session.securityOperationActive = true; session.ownershipPurpose = .backup
        let request = session.authorization.begin(.backup); #expect(session.authorization.complete(request, seconds: 60))
        session.lock()
        session.finishFileTransfer(.success(folder), token: token)
        session.receivedBackup(.success(folder), token: token)
        for _ in 0..<10 { await Task.yield() }
        #expect(session.status == .locked && session.ownershipPresentation == nil && session.entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }
    @Test func lostSelectorCannotFallBackToLegacyAndConsentResetSurvivesColdOpen() async throws {
        let (storage, keys, code, _, _) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start()
        #expect(session.status == .ready && session.privacyReset.personalization != nil)
        let suite = "sulat.privacy.synthetic." + UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults); preferences.personalizeReflections = true
        preferences.applyPrivacyReset(session.privacyReset)
        #expect(!preferences.personalizeReflections && preferences.reflectionCleanupPending)
        preferences.personalizeReflections = true; preferences.applyPrivacyReset(session.privacyReset)
        #expect(preferences.personalizeReflections)
        session.lock()
        try FileManager.default.removeItem(at: storage.directory.appendingPathComponent("active.json"))
        await session.start()
        #expect(session.status == .failed && session.entries.isEmpty)
    }

    @Test func onlyOpaqueOrdinaryEditorIdentitySurvivesLockUntilAuthorizedReopen() async throws {
        let (storage, keys, code, _, entry) = try await M7StorageControllerTests.fixture()
        var policy = JournalSecurityPolicy(); policy.appLock = true
        try await storage.upgrade(code: code, policy: policy)
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start(); session.unlock(); await session.waitForUnlock()
        let owner = UUID(); session.ordinaryEditorOpened(entry.id, owner: owner)
        session.lock(); session.ordinaryEditorClosed(owner: owner)
        #expect(session.entries.isEmpty && session.pendingOrdinaryEditorID == entry.id && session.resumedOrdinaryEditorID == nil)
        await session.start(); #expect(session.status == .locked && session.resumedOrdinaryEditorID == nil)
        session.unlock(); await session.waitForUnlock()
        #expect(session.resumedOrdinaryEditorID == entry.id)
        session.ordinaryEditorClosed(owner: owner); session.resumedOrdinaryEditorClosed()
        #expect(session.pendingOrdinaryEditorID == nil)
    }
    @Test func importCallbackRemainsValidAcrossNativeSheetDismissalButCannotReplay() async throws {
        let session = JournalSession(directory: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString), service: "synthetic")
        session.requestBackupImport()
        let request = try #require(session.importRequestID), token = session.accessEpoch
        session.ownershipPresentation = nil; session.ownershipSheetDidDismiss()
        let source = URL.temporaryDirectory.appendingPathComponent("Synthetic.sulatbackup")
        session.receivedBackup(.success(source), token: token, requestID: request)
        for _ in 0..<10 { await Task.yield() }
        #expect(session.ownershipPresentation == .restoreCredentials && session.restoreSource == source)
        session.receivedBackup(.success(source.appendingPathComponent("unexpected")), token: token, requestID: request)
        #expect(session.restoreSource == source)
        session.lock(); session.receivedBackup(.success(source), token: token, requestID: request)
        #expect(session.ownershipPresentation == nil)
    }

}
