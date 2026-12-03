import SwiftUI
import Combine

struct JournalSecurityLifecycle: ViewModifier {
    @Environment(JournalSession.self) private var journal
    @Environment(\.scenePhase) private var phase
    @State private var authentication = JournalNativeAuthentication.shared
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    func body(content: Content) -> some View {
        content
            .background { JournalActivityMonitor(journal: journal).frame(width: 0, height: 0) }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidChangeNotification)) { _ in journal.noteInteraction() }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidChangeNotification)) { _ in journal.noteInteraction() }
            .onReceive(timer) { _ in journal.checkIdle() }
            .onChange(of: authentication.successRevision) { _, _ in journal.nativeAuthenticationDidSucceed(service: authentication.successfulService) }
            .onChange(of: phase) { _, value in
                if value == .background { journal.lock() }
                else if value == .active { Task { await journal.foreground() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in journal.lock() }
    }
}

extension Notification.Name {
    static let sulatSecurityRevoked = Notification.Name("sulat.security.revoked")
}
