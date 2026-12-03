import Foundation
import Observation

@MainActor @Observable final class CaptureInbox {
    static let shared = CaptureInbox()
    struct Request: Identifiable, Equatable {
        let id = UUID()
        let action: CaptureAction
        let expires: ContinuousClock.Instant
    }
    private(set) var pending: Request?
    private(set) var active: Request?
    var notice: String?
    var waitingReason = "Waiting for the current screen."
    private let now: @MainActor () -> ContinuousClock.Instant
    init(now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock().now }) { self.now = now }
    @discardableResult func enqueue(_ action: CaptureAction) -> Bool {
        expire()
        if case .emotion(let level) = action, let level, !(1...5).contains(level) {
            notice = "This Sulat capture action is not supported."
            return false
        }
        if let existing = active ?? pending {
            if existing.action == action { return true }
            notice = "Finish the current capture first. The additional action was not queued."
            return false
        }
        pending = Request(action: action, expires: now().advanced(by: .seconds(120))); return true
    }
    func expire() { if let pending, pending.expires <= now() { self.pending = nil } }
    func presentIfIdle(in journal: JournalSession, sceneActive: Bool, onboardingComplete: Bool,
                       reflectionOpen: Bool, modalOpen: Bool) {
        expire()
        guard pending != nil, active == nil else { return }
        let reason: String?
        if !sceneActive { reason = "Capture is waiting for Sulat to become active." }
        else if !onboardingComplete || journal.status != .ready { reason = "Capture is waiting for journal access." }
        else if journal.securityOperationActive || journal.ownershipPresentation != nil || journal.ownershipSheetVisible { reason = "Capture is waiting for the security or data operation." }
        else if journal.pendingOrdinaryEditorID != nil || journal.resumedOrdinaryEditorID != nil { reason = "Capture is waiting for the journal editor to close." }
        else if journal.protectedChild != nil || journal.isProtectedAuthenticationPending { reason = "Capture is waiting for protected editing to finish." }
        else if reflectionOpen { reason = "Capture is waiting for the reflection to close." }
        else if modalOpen { reason = "Capture is waiting for the open sheet to close." }
        else if journal.securityPolicy?.appLock == true && !journal.authorization.permits(.app) { reason = "Capture is waiting for journal authorization." }
        else { reason = nil }
        if let reason { if waitingReason != reason { waitingReason = reason }; return }
        active = pending; pending = nil
    }
    func finish(id: UUID) { if active?.id == id { active = nil } }
    func revoke() { pending = nil; active = nil; notice = nil }
}
