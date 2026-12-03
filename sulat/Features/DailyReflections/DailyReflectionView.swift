import SwiftUI
import Observation

private struct ReflectionViewKey: Equatable, Sendable {
    let revision: Int, day: JournalDay, category: ReflectionCategory, personalized: Bool, rotation: Int, active: Bool
}
@MainActor @Observable private final class ReflectionPresentation {
    var message: ReflectionMessage?
    var key: ReflectionViewKey?
    var problem: String?
    private(set) var rotation = 0
    private var anotherRequested = false
    func requestAnother() { anotherRequested = true; rotation += 1 }
    func cancelAnother() { anotherRequested = false }
    func clear() { message = nil; key = nil }
    func refresh(key requested: ReflectionViewKey, journal: JournalSession, now: Date) async {
        clear(); problem = nil
        guard requested.active, journal.status == .ready else { return }
        let input = requested.personalized ? journal.reflectionInput() : ReflectionInput()
        let state = journal.reflectionState
        let another = anotherRequested
        let result = await Task.detached(priority: .userInitiated) {
            let context = ReflectionContext.build(input, now: now, day: requested.day)
            return ReflectionSelection.choose(category: requested.category, context: context, state: state,
                day: requested.day, personalized: requested.personalized, another: another)
        }.value
        guard !Task.isCancelled, journal.status == .ready, journal.revision == requested.revision, requested.rotation == rotation else { return }
        anotherRequested = false
        do {
            var updated = journal.reflectionState
            updated.record(result, at: now, day: requested.day)
            try journal.saveReflectionState(updated)
            message = result
        } catch {
            message = ReflectionCatalog.general(requested.category)
            problem = "A general reflection is shown. Your reflection history could not be saved; your journal is unchanged."
        }
        key = ReflectionViewKey(revision: journal.revision, day: requested.day, category: requested.category,
            personalized: requested.personalized, rotation: requested.rotation, active: requested.active)
    }
}
struct DailyReflectionView: View {
    @Environment(ReminderCoordinator.self) private var reminders
    @State private var owner = UUID()
    @Environment(JournalSession.self) private var journal
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    @Environment(\.scenePhase) private var phase
    @State private var category: ReflectionCategory
    @State private var presentation = ReflectionPresentation()
    @State private var writing: JournalEntry?
    init(category: ReflectionCategory = .current(at: Date())) { _category = State(initialValue: category) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { clock in
            let key = ReflectionViewKey(revision: journal.revision, day: JournalDay(clock.date, zone: .current), category: category,
                personalized: preferences.personalizeReflections && !preferences.reflectionCleanupPending, rotation: presentation.rotation, active: phase == .active)
            Group {
                if journal.status != .ready { JournalGateView() }
                else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            Menu {
                                Picker("Reflection type", selection: $category) {
                                    ForEach(ReflectionCategory.allCases) { Text($0.title).tag($0) }
                                }.pickerStyle(.inline)
                            } label: {
                                HStack {
                                    Text(category.title).fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down")
                                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }.accessibilityLabel("Reflection type").accessibilityValue(category.title).accessibilityIdentifier("reflectionType")
                            if presentation.key == key, let message = presentation.message {
                                Text(message.text).font(.body).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("reflectionText")
                                if category == .quotation { Text(message.attribution).font(.footnote).foregroundStyle(palette.secondary.color) }
                                Text(message.personalized ? "Personalized from your journal." : "Original reflection.")
                                    .font(.footnote).foregroundStyle(palette.secondary.color).accessibilityIdentifier("reflectionContext")
                                if let problem = presentation.problem { Text(problem).font(.footnote).foregroundStyle(palette.secondary.color) }
                                Button("Another") { presentation.requestAnother() }.accessibilityLabel("Another reflection").frame(minHeight: 44).accessibilityIdentifier("anotherReflection")
                                Button { writing = message.entry } label: { Text("Write about this").fixedSize(horizontal: false, vertical: true) }
                                    .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true)).accessibilityIdentifier("writeReflection")
                            } else { ProgressView("Preparing a reflection…") }
                        }.padding(24)
                    }.background(palette.background.color)
                }
            }.task(id: key) { await presentation.refresh(key: key, journal: journal, now: clock.date) }
        }
        .navigationTitle("Daily Reflections").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(JournalTemplate.builtIns.filter { ["Morning", "Evening", "Weekly"].contains($0.name) }) { template in
                        Button(template.name) { writing = template.entry() }
                    }
                } label: { Image(systemName: "book").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("Writing templates").disabled(journal.status != .ready)
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { ReflectionSettingsView() } label: { Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("Reflection settings").accessibilityIdentifier("dailyReflectionSettings")
            }
        }
        .toolbarBackground(palette.background.color, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
        .onAppear { reminders.reflectionOpened(owner) }
        .onDisappear { reminders.reflectionClosed(owner); presentation.cancelAnother() }
        .onChange(of: phase) { _, value in if value != .active { presentation.clear() } }
        .sheet(item: $writing) { entry in NavigationStack { JournalEditorView(entry: entry) }.modifier(JournalPrivacyCover()) }
    }
}
