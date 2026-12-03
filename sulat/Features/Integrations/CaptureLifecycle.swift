import SwiftUI

/// Native modal ownership includes Files, attachment import and sheets owned by child views.
@MainActor private final class CaptureWindow {
    weak var window: UIWindow?
    var hasModal: Bool { window?.rootViewController?.presentedViewController != nil }
}
private struct CaptureWindowProbe: UIViewRepresentable {
    let owner: CaptureWindow
    final class Probe: UIView {
        var owner: CaptureWindow?
        override func didMoveToWindow() { super.didMoveToWindow(); owner?.window = window }
    }
    func makeUIView(context: Context) -> Probe { let view = Probe(); view.owner = owner; return view }
    func updateUIView(_ uiView: Probe, context: Context) { owner.window = uiView.window }
}

struct CaptureLifecycle: ViewModifier {
    private struct PollKey: Hashable { let request: UUID?; let active: Bool }
    @Environment(JournalSession.self) private var journal
    @Environment(AppPreferences.self) private var preferences
    @Environment(ReminderCoordinator.self) private var reminders
    @Environment(\.scenePhase) private var phase
    @State private var window = CaptureWindow()
    private var inbox: CaptureInbox { .shared }
    func body(content: Content) -> some View {
        let presentedID = inbox.active?.id
        content
            .background { CaptureWindowProbe(owner: window).frame(width: 0, height: 0).accessibilityHidden(true) }
            .onOpenURL { url in
                guard let action = CaptureAction.parse(url) else { inbox.notice = "This Sulat capture link is not supported."; return }
                inbox.enqueue(action)
            }
            .task(id: PollKey(request: inbox.pending?.id, active: phase == .active)) {
                // Poll only while a bounded request waits for a child/native modal to close.
                while inbox.pending != nil && !Task.isCancelled {
                    presentIfIdle()
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .sulatSecurityRevoked)) { notification in
                // Closing a selected protected child must not cancel a request waiting on the root journal.
                if let source = notification.object as? JournalSession, source === journal { inbox.revoke() }
            }
            .onChange(of: phase) { _, value in if value == .background { inbox.revoke() } }
            // clearSession posts revocation synchronously. A delayed epoch onChange could erase a new return URL.
            .onChange(of: journal.status) { _, value in
                if value == .failed || value == .deletion || (value == .locked && journal.problem != nil) { inbox.revoke() }
            }
            .sheet(item: Binding(get: { inbox.active }, set: { if $0 == nil, let presentedID { inbox.finish(id: presentedID) } })) { request in
                CaptureSheet(request: request, epoch: journal.accessEpoch)
                    .modifier(JournalAppearance(theme: preferences.theme))
                    .preferredColorScheme(preferences.appearance.colorScheme)
                    .modifier(JournalPrivacyCover(locked: journal.status != .ready))
                    .onDisappear { inbox.finish(id: request.id) }
            }
            .safeAreaInset(edge: .top) {
                if inbox.pending != nil {
                    HStack {
                        Text(inbox.waitingReason).font(.callout).accessibilityIdentifier("captureWaiting")
                        Button("Cancel capture") { inbox.revoke() }.frame(minWidth: 44, minHeight: 44)
                    }.padding().background(.background)
                } else if let notice = inbox.notice {
                    HStack {
                        Text(notice).font(.callout)
                        Button("Dismiss") { inbox.notice = nil }.frame(minWidth: 44, minHeight: 44)
                    }.padding().background(.background)
                }
            }
    }
    private func presentIfIdle() {
        inbox.presentIfIdle(in: journal, sceneActive: phase == .active,
                            onboardingComplete: preferences.completedOnboarding,
                            reflectionOpen: reminders.hasOpenReflection,
                            modalOpen: window.window == nil || window.hasModal)
    }
}

private struct CaptureSheet: View {
    let request: CaptureInbox.Request
    let epoch: UInt64
    @Environment(JournalSession.self) private var journal
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @State private var capture = EmotionCapture()
    @State private var selected: Int?
    @State private var failure: String?
    @State private var editing = false
    @State private var writeEntry = JournalEntry()
    init(request: CaptureInbox.Request, epoch: UInt64) {
        self.request = request; self.epoch = epoch
        if case .emotion(let level) = request.action { _selected = State(initialValue: level) }
    }
    var body: some View {
        NavigationStack {
            if request.action == .write { JournalEditorView(entry: writeEntry) }
            else if editing, let saved = capture.saved { JournalEditorView(entry: saved) }
            else {
                Form {
                    if capture.saved != nil {
                        Section {
                            Label("Emotion saved", systemImage: "checkmark.circle")
                            Text("Your entry is in Journal. You can add words now or edit it later.")
                            Button("Add words") { editing = true }.accessibilityIdentifier("captureAddWords")
                        }.listRowBackground(palette.surface.color)
                    } else {
                        Section("How do you feel?") {
                            EmotionScale(selected: selected, identifier: "captureEmotion") { selected = $0; journal.noteInteraction() }
                                .disabled(capture.confirmedAt != nil)
                            if let selected { Text(MoodCheckIn.levels[selected - 1]) }
                            Text("Confirm to save a text-free entry at the time of confirmation.")
                        }.listRowBackground(palette.surface.color)
                        if let failure { Section { Text(failure).foregroundStyle(palette.secondary.color) }.listRowBackground(palette.surface.color) }
                        Section {
                            if selected != nil {
                                Button(failure == nil ? "Save emotion" : "Retry saving") { confirm() }
                                    .accessibilityIdentifier("captureConfirm")
                            } else { Text("Choose an emotion to continue.") }
                        }.listRowBackground(palette.surface.color)
                    }
                }
                .scrollContentBackground(.hidden).background(palette.background.color)
                .navigationTitle("Emotion").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(capture.saved == nil ? "Cancel" : "Done") {
                            CaptureInbox.shared.finish(id: request.id)
                            dismiss()
                        }.accessibilityIdentifier("captureClose")
                    }
                }
            }
        }
    }
    private func confirm() {
        guard let selected, phase == .active, journal.status == .ready, epoch == journal.accessEpoch,
              CaptureInbox.shared.active?.id == request.id, !journal.securityOperationActive else { return }
        journal.noteInteraction()
        do { _ = try capture.confirm(level: selected, in: journal); failure = nil }
        catch { failure = "Saving could not finish. Your selection is preserved. Retry to save the same entry." }
    }
}
