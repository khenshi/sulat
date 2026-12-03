import SwiftUI

private enum JournalTab: String, CaseIterable, Identifiable {
    case today = "Today", journal = "Journal", memories = "Memories", insights = "Insights"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .journal: "book.closed"
        case .memories: "photo.on.rectangle"
        case .insights: "chart.xyaxis.line"
        }
    }

}

struct AppTabs: View {
    let epoch: UInt64
    @Environment(\.scenePhase) private var phase
    @Environment(JournalSession.self) private var journal
    @Environment(AppPreferences.self) private var preferences
    @Environment(ReminderCoordinator.self) private var reminders
    @State private var showReflection = false
    @State private var selected = JournalTab.today
    var body: some View {
        TabView(selection: $selected) {
            ForEach(JournalTab.allCases) { tab in
                NavigationStack {
                    destination(tab)
                        .navigationTitle(tab.rawValue)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                NavigationLink {
                                    SettingsView()
                                } label: {
                                    Label("Settings", systemImage: "gearshape")
                                        .frame(minWidth: 44, minHeight: 44)
                                }
                                .accessibilityIdentifier("settings")
                            }
                        }
                }
                .tabItem { Label(tab.rawValue, systemImage: tab.symbol) }
                .tag(tab)
            }
        }
        .sheet(isPresented: Binding(get: { journal.protectedChild != nil }, set: { if !$0 { journal.closeProtectedEntry() } }), onDismiss: { journal.closeProtectedEntry() }) {
            if let child = journal.protectedChild { NavigationStack { ProtectedEntryEditorView() }.environment(child) }
        }
        .sheet(isPresented: Binding(get: { journal.resumedOrdinaryEditorID != nil && journal.status == .ready }, set: { if !$0 { journal.resumedOrdinaryEditorClosed(token: epoch) } }), onDismiss: {
            journal.resumedOrdinaryEditorClosed(token: epoch); openReflectionRoute()
        }) {
            if let id = journal.resumedOrdinaryEditorID, let entry = journal.entries.first(where: { $0.id == id && $0.deletedAt == nil }) {
                NavigationStack { JournalEditorView(entry: entry) }
            }
        }
        .onChange(of: reminders.canPresentRoute) { _, _ in openReflectionRoute() }
        .onChange(of: journal.isProtectedAuthenticationPending) { _, _ in openReflectionRoute() }
        .onChange(of: phase) { _, _ in openReflectionRoute() }
        .onChange(of: journal.status) { _, _ in openReflectionRoute() }
        .onChange(of: CaptureInbox.shared.pending?.id) { _, _ in openReflectionRoute() }
        .onChange(of: CaptureInbox.shared.active?.id) { _, _ in openReflectionRoute() }
        .onAppear { openReflectionRoute() }
        .sheet(isPresented: $showReflection, onDismiss: { reminders.consumeRoute() }) {
            let categories = preferences.reminders.slots.first { $0.id == reminders.routeSlot }?.categories
            NavigationStack {
                DailyReflectionView(category: routeCategory(categories))
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showReflection = false } } }
            }.modifier(JournalPrivacyCover())
        }
    }
    private func routeCategory(_ categories: Set<ReflectionCategory>?) -> ReflectionCategory {
        guard let choices = categories?.sorted(by: { $0.rawValue < $1.rawValue }), !choices.isEmpty else { return .current(at: Date()) }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return choices[max(0, day) % choices.count]
    }
    private func openReflectionRoute() {
        guard phase == .active, CaptureInbox.shared.pending == nil, CaptureInbox.shared.active == nil,
              reminders.canPresentRoute, journal.pendingOrdinaryEditorID == nil, journal.protectedChild == nil, !journal.isProtectedAuthenticationPending else { return }
        if reminders.hasOpenReflection && !showReflection { reminders.consumeRoute() }
        else if journal.status == .ready && !showReflection { showReflection = true }
    }
    @ViewBuilder private func destination(_ tab: JournalTab) -> some View {
        switch tab {
        case .today: JournalListView(today: true)
        case .journal: JournalListView(today: false)
        case .memories: MemoriesView()
        case .insights: InsightsView()
        }
    }

}

