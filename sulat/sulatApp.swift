import SwiftUI

@main
struct sulatApp: App {
    @UIApplicationDelegateAdaptor(ReflectionAppDelegate.self) private var appDelegate
    @State private var reminders: ReminderCoordinator
    @State private var preferences: AppPreferences
    @State private var journal: JournalSession
    init() {
        AttachmentWorkingFiles.clear()
        ProtectedEditingFiles.clearAtLaunch()
        try? JournalTransferFiles.clearAtLaunch()
        var directory = URL.applicationSupportDirectory.appendingPathComponent("SulatLibrary", isDirectory: true)
        var service = (Bundle.main.bundleIdentifier ?? "khenshi.sulat") + ".journal"
        var defaults = UserDefaults.standard
        #if DEBUG
        var clearTestReminders = false
        var openTestReminder = false
        #endif
        var automaticSetup = true
        var reminderPrefix = ReminderPlan.productionPrefix
        var reminderAdapter: any ReminderAdapter = NativeReminderAdapter()
        #if DEBUG
        // Only a validated UUID creates an isolated test namespace. Never route test traffic to the owner's library.
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--sulat-test-library"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1),
           let id = UUID(uuidString: ProcessInfo.processInfo.arguments[index + 1]) {
            automaticSetup = !ProcessInfo.processInfo.arguments.contains("--sulat-test-legacy-enrollment")
            UIApplication.shared.isIdleTimerDisabled = true
            directory = URL.applicationSupportDirectory.appendingPathComponent("SulatUITests/" + id.uuidString, isDirectory: true)
            service += ".tests." + id.uuidString
            defaults = UserDefaults(suiteName: service)!
            reminderPrefix = "sulat.reflections.tests." + id.uuidString + "."
            openTestReminder = ProcessInfo.processInfo.arguments.contains("--sulat-test-open-reminder")
            clearTestReminders = ProcessInfo.processInfo.arguments.contains("--sulat-test-clear-reminders")
            if !ProcessInfo.processInfo.arguments.contains("--sulat-test-native-notifications") && !clearTestReminders {
                let adapter = TestReminderAdapter(defaults: defaults)
                if ProcessInfo.processInfo.arguments.contains("--sulat-test-notification-denied") { adapter.authorization = .denied }
                reminderAdapter = adapter
            }
        }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            automaticSetup = false
            let id = UUID().uuidString
            directory = URL.applicationSupportDirectory.appendingPathComponent("SulatUnitTests/" + id, isDirectory: true)
            service = "khenshi.sulat.unit." + id
            defaults = UserDefaults(suiteName: service)!
            reminderPrefix = "sulat.reflections.unit." + id + "."
            reminderAdapter = TestReminderAdapter()
        }
        #endif
        _reminders = State(initialValue: ReminderCoordinator(adapter: reminderAdapter, prefix: reminderPrefix))
        let preferences = AppPreferences(defaults: defaults)
        #if DEBUG
        if clearTestReminders { preferences.resetReminders() }
        #endif
        _preferences = State(initialValue: preferences)
        #if DEBUG
        if openTestReminder, preferences.reminders.enabled, let slot = preferences.reminders.slots.first(where: \.enabled), let weekday = slot.weekdays.sorted().first {
            ReflectionTapInbox.shared.identifier = reminderPrefix + slot.id.uuidString + "." + String(weekday)
        }
        #endif
        var testKeys: (any JournalKeyAccess)?
        #if DEBUG && targetEnvironment(simulator)
        if service.hasPrefix("khenshi.sulat.journal.tests."), ProcessInfo.processInfo.arguments.contains("--sulat-test-security-fake") {
            testKeys = SimulatorJournalKeys(service: service)
        }
        #endif
        _journal = State(initialValue: JournalSession(directory: directory, service: service, keys: testKeys, coldLaunch: true, automaticSetup: automaticSetup))
    }
    var body: some Scene {
        WindowGroup {
            ContentView().modifier(ReflectionLifecycle()).modifier(CaptureLifecycle()).modifier(JournalSecurityLifecycle())
                .environment(preferences).environment(journal).environment(reminders)
                .task { await journal.start() }
                .modifier(JournalPrivacyCover())
        }
    }
}

struct JournalPrivacyCover: ViewModifier {
    var locked = false
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content.overlay {
            if phase != .active || locked {
                Rectangle().fill(.background).ignoresSafeArea()
                    .overlay { Label("Sulat", systemImage: "book.closed").font(.title) }
                    .accessibilityElement(children: .ignore).accessibilityLabel("Sulat privacy cover")
            }
        }
    }
}
