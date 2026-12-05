import Foundation
import Testing
@testable import sulat

@MainActor struct CaptureRouteTests {
    @Test func onlyCanonicalPublicActionsAreAccepted() throws {
        #expect(CaptureAction.parse(try #require(URL(string: "sulat://capture/v1/write"))) == .write)
        #expect(CaptureAction.parse(try #require(URL(string: "sulat://capture/v1/emotion"))) == .emotion(nil))
        for level in 1...5 { #expect(CaptureAction.parse(CaptureAction.emotion(level).url()) == .emotion(level)) }
        for text in ["sulat://capture/v1/write?level=1", "sulat://capture/v1/emotion?level=0", "sulat://capture/v1/emotion?level=6", "sulat://capture/v1/emotion?level=01", "sulat://capture/v1/emotion?level=1&level=2", "sulat://capture/v1/emotion?level=1&authenticated=true", "sulat://capture/v1/emotion?level=%31", "sulat://capture/v1/emotion?%6cevel=1", "sulat://capture/v1/emotion?level=", "sulat://capture/v1/write#private", "sulat://user@capture/v1/write", "sulat://capture:80/v1/write", "sulat://capture/v1/%77rite", "sulat://capture/v1/write/", "sulat://capture/v2/write", "sulat://private/v1/write", "https://capture/v1/write", "sulat://capture/v1/write?test-library=" + UUID().uuidString, "sulat://capture/v1/write?" + String(repeating: "x", count: 256)] {
            #expect(CaptureAction.parse(try #require(URL(string: text))) == nil)
        }
        let validation = CaptureAction.write.url(scheme: "sulat-m8-validation")
        #expect(CaptureAction.parse(try #require(URL(string: "sulat://%63apture/v1/write"))) == nil)
        // iOS 17 removes an empty port before delivering URL; validate the canonical form the app receives.
        let emptyPort = try #require(URL(string: "sulat://capture:/v1/write"))
        #expect(CaptureAction.parse(emptyPort) == (emptyPort.absoluteString == "sulat://capture/v1/write" ? .write : nil))
        #expect(CaptureAction.parse(validation) == nil)
        #expect(CaptureAction.parse(validation, scheme: "sulat-m8-validation") == .write)
    }
    @Test func queueCoalescesWithoutReplacingExpiresAndRevokes() async throws {
        let session = try await CapturePresentationTests.readySession().0
        var now = ContinuousClock().now
        let inbox = CaptureInbox(now: { now })
        #expect(inbox.enqueue(.write)); let id = inbox.pending?.id
        #expect(inbox.enqueue(.write) && inbox.pending?.id == id)
        #expect(!inbox.enqueue(.emotion(3)) && inbox.pending?.id == id && inbox.notice != nil)
        now = now.advanced(by: .seconds(120)); inbox.expire(); #expect(inbox.pending == nil)
        #expect(inbox.enqueue(.emotion(5))); inbox.presentIfIdle(in: session, sceneActive: true, onboardingComplete: true, reflectionOpen: false, modalOpen: false)
        #expect(inbox.active?.action == .emotion(5) && inbox.pending == nil)
        #expect(!inbox.enqueue(.write))
        let activeID = inbox.active!.id
        inbox.finish(id: UUID()); #expect(inbox.active?.id == activeID)
        inbox.finish(id: activeID); #expect(inbox.active == nil)
        #expect(inbox.enqueue(.write)); inbox.presentIfIdle(in: session, sceneActive: true, onboardingComplete: true, reflectionOpen: false, modalOpen: false)
        inbox.finish(id: activeID); #expect(inbox.active?.action == .write)
        inbox.revoke(); #expect(inbox.active == nil && inbox.pending == nil && inbox.notice == nil)
    }
    @Test func invalidTypedEmotionCannotReachPresentation() {
        let inbox = CaptureInbox()
        for level in [Int.min, 0, 6, Int.max] {
            #expect(!inbox.enqueue(.emotion(level)))
            #expect(inbox.pending == nil && inbox.active == nil && inbox.notice != nil)
        }
    }
    @Test func cancelledIntentsDoNotQueueARequest() async {
        let inbox = CaptureInbox.shared
        inbox.revoke()
        defer { inbox.revoke() }
        let write = Task { _ = try await WriteInSulatIntent().perform() }
        write.cancel()
        await #expect(throws: CancellationError.self) { try await write.value }
        #expect(inbox.pending == nil && inbox.active == nil)
        let emotion = Task { _ = try await ChooseEmotionInSulatIntent().perform() }
        emotion.cancel()
        await #expect(throws: CancellationError.self) { try await emotion.value }
        #expect(inbox.pending == nil && inbox.active == nil)
    }
}
