import SwiftUI
import UserNotifications

@MainActor @Observable final class ReflectionTapInbox {
    static let shared = ReflectionTapInbox()
    var identifier: String?
}
@MainActor final class ReflectionAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([])
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let identifier = response.actionIdentifier == UNNotificationDefaultActionIdentifier ? response.notification.request.identifier : nil
        // iOS 17 performs UIKit snapshot work in this completion; finish on the main actor.
        Task { @MainActor in
            if let identifier { ReflectionTapInbox.shared.identifier = identifier }
            completionHandler()
        }
    }
}
struct ReflectionLifecycle: ViewModifier {
    @Environment(JournalSession.self) private var journal
    @Environment(AppPreferences.self) private var preferences
    @Environment(ReminderCoordinator.self) private var reminders
    @Environment(\.scenePhase) private var phase
    @State private var inbox = ReflectionTapInbox.shared
    func body(content: Content) -> some View {
        content
            .onAppear { preferences.applyPrivacyReset(journal.privacyReset); reconcile() }
            .onChange(of: preferences.reminders) { _, _ in reconcile() }
            .onChange(of: preferences.personalizeReflections) { _, _ in reconcile() }
            .onChange(of: preferences.reflectionCleanupPending) { _, _ in cleanup() }
            .onChange(of: journal.revision) { _, _ in reconcile() }
            .onChange(of: journal.status) { _, _ in reconcile() }
            .onChange(of: journal.privacyReset) { _, value in preferences.applyPrivacyReset(value); reconcile() }
            .onChange(of: journal.restoreRevision) { _, _ in preferences.resetReminders(); preferences.allowMaps = false; preferences.personalizeReflections = false; preferences.reflectionCleanupPending = true; reconcile() }
            .onChange(of: journal.recoveryRevision) { _, _ in preferences.personalizeReflections = false; preferences.reflectionCleanupPending = true; reconcile() }
            .onChange(of: phase) { _, value in if value == .active { reconcile() } }
            .onChange(of: inbox.identifier) { _, _ in route() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in reconcile() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in reconcile() }
    }
    private func cleanup() {
        guard preferences.reflectionCleanupPending, journal.status == .ready, phase == .active else { return }
        do { try journal.saveReflectionState(ReflectionState()); preferences.reflectionCleanupPending = false }
        catch { /* Consent stays off and the persisted latch is retried at the next foreground/ready transition. */ }
    }
    private func reconcile() { cleanup(); reminders.reconcile(preferences.reminders); route() }
    private func route() {
        if let identifier = inbox.identifier { reminders.receive(identifier); inbox.identifier = nil }
    }
}
