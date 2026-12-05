import Foundation
import Testing
@testable import sulat

@MainActor struct CapturePresentationTests {
    static func readySession(appLock: Bool = false) async throws -> (JournalSession, SyntheticJournalKeys) {
        let (storage, keys, code, _, _) = try await M7StorageControllerTests.fixture()
        var policy = JournalSecurityPolicy(); policy.appLock = appLock
        try await storage.upgrade(code: code, policy: policy)
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start()
        if appLock { session.unlock(); await session.waitForUnlock() }
        try #require(session.status == .ready)
        return (session, keys)
    }
    private func offer(_ inbox: CaptureInbox, to session: JournalSession,
                       active: Bool = true, onboarding: Bool = true,
                       reflection: Bool = false, modal: Bool = false) {
        inbox.presentIfIdle(in: session, sceneActive: active, onboardingComplete: onboarding,
                            reflectionOpen: reflection, modalOpen: modal)
    }
    @Test func incompleteOrUnavailableJournalAndNativeScreensCannotPresentOrWrite() async throws {
        let (session, _) = try await Self.readySession()
        let entries = session.entries, moods = session.moods
        for status: JournalSession.Status in [.loading, .enrollment, .verification, .recovery, .locked, .pending, .deletion, .failed] {
            session.status = status
            let inbox = CaptureInbox(); inbox.enqueue(.emotion(4)); offer(inbox, to: session)
            #expect(inbox.active == nil)
        }
        session.status = .ready
        let inbox = CaptureInbox(); inbox.enqueue(.emotion(4))
        offer(inbox, to: session, active: false); #expect(inbox.active == nil)
        offer(inbox, to: session, onboarding: false); #expect(inbox.active == nil)
        offer(inbox, to: session, reflection: true); #expect(inbox.active == nil)
        // Native recording/import/preview/Files/share sheets use this same UIKit modal boundary.
        offer(inbox, to: session, modal: true); #expect(inbox.active == nil)
        offer(inbox, to: session)
        #expect(inbox.active?.action == .emotion(4))
        #expect(session.entries == entries && session.moods == moods)
    }
    @Test func editingAndEveryOwnershipPresentationPreserveOneWaitingRequest() async throws {
        let (session, _) = try await Self.readySession()
        let inbox = CaptureInbox(); inbox.enqueue(.write)
        let request = inbox.pending?.id
        let owner = UUID()
        session.ordinaryEditorOpened(UUID(), owner: owner)
        offer(inbox, to: session); #expect(inbox.active == nil && inbox.pending?.id == request)
        session.ordinaryEditorClosed(owner: owner)
        session.resumedOrdinaryEditorID = UUID()
        offer(inbox, to: session); #expect(inbox.active == nil)
        session.resumedOrdinaryEditorID = nil
        session.securityOperationActive = true
        offer(inbox, to: session); #expect(inbox.active == nil)
        session.securityOperationActive = false
        session.ownershipSheetVisible = true
        offer(inbox, to: session); #expect(inbox.active == nil)
        session.ownershipSheetVisible = false
        for presentation: JournalOwnershipPresentation in [.importBackup, .exportFile, .restoreCredentials, .restoreConfirmation, .retainedJournals, .exportChoices, .shareFile] {
            session.ownershipPresentation = presentation
            offer(inbox, to: session)
            #expect(inbox.active == nil && inbox.pending?.id == request)
        }
        session.ownershipPresentation = nil
        offer(inbox, to: session)
        #expect(inbox.active?.id == request)
    }
    @Test func protectedAuthenticationAndSelectedChildMustFinishFirst() async throws {
        let (storage, keys, code, _, entry) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        try await storage.protection(entryID: entry.id, protect: true)
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start()
        let inbox = CaptureInbox(); inbox.enqueue(.emotion(nil))
        session.openProtectedEntry(entry.id)
        #expect(session.isProtectedAuthenticationPending)
        offer(inbox, to: session); #expect(inbox.active == nil)
        await session.waitForProtectedEntry()
        try #require(session.protectedChild != nil)
        offer(inbox, to: session); #expect(inbox.active == nil)
        session.closeProtectedEntry()
        offer(inbox, to: session); #expect(inbox.active?.action == .emotion(nil))
    }
    @Test func deniedOrRevokedAppGrantCannotPresentAndExpiredRequestsDoNotReplay() async throws {
        let (session, keys) = try await Self.readySession(appLock: true)
        let inbox = CaptureInbox(); inbox.enqueue(.write)
        session.authorization.revoke()
        offer(inbox, to: session); #expect(inbox.active == nil)
        keys.deny(true); session.unlock(); await session.waitForUnlock()
        #expect(session.status == .locked)
        offer(inbox, to: session); #expect(inbox.active == nil)
        keys.deny(false); session.unlock(); await session.waitForUnlock()
        offer(inbox, to: session); #expect(inbox.active?.action == .write)
        var instant = ContinuousClock().now
        let waiting = CaptureInbox(now: { instant }); waiting.enqueue(.emotion(1))
        offer(waiting, to: session, modal: true)
        instant = instant.advanced(by: .seconds(120))
        offer(waiting, to: session)
        #expect(waiting.pending == nil && waiting.active == nil)
    }
}
