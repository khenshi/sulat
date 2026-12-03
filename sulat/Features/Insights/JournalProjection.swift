import SwiftUI
import Observation

private struct MemoryEditorActionKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable (JournalEntry) -> Void = { _ in }
}
extension EnvironmentValues {
    var editMemoryEntry: @MainActor @Sendable (JournalEntry) -> Void {
        get { self[MemoryEditorActionKey.self] }
        set { self[MemoryEditorActionKey.self] = newValue }
    }
}

struct ProjectionKey: Equatable, Sendable {
    let revision: Int
    let period: JournalPeriod
    let today: JournalDay
    let zone: String
    let ready: Bool
    let active: Bool
    let includeFuture: Bool
}
@MainActor @Observable final class JournalProjection {
    private(set) var report: AnalyticsReport?
    private(set) var key: ProjectionKey?
    private var generation = 0
    private let compute: @Sendable (AnalyticsInput, ProjectionKey) async throws -> AnalyticsReport
    init(compute: @escaping @Sendable (AnalyticsInput, ProjectionKey) async throws -> AnalyticsReport = { input, key in
        try AnalyticsReport.build(input, period: key.period, today: key.today, includeFuture: key.includeFuture)
    }) { self.compute = compute }
    func clear() { generation += 1; report = nil; key = nil }
    func refresh(input: AnalyticsInput, key: ProjectionKey) async {
        generation += 1; let token = generation
        self.key = nil; report = nil
        guard key.ready && key.active else { return }
        let compute = self.compute
        let worker = Task.detached(priority: .userInitiated) { try await compute(input, key) }
        do {
            let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled, generation == token else { return }
            report = result; self.key = key
        } catch { if generation == token { self.key = nil; report = nil } }
    }
}

struct JournalProjectionView<Content: View>: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.scenePhase) private var phase
    @State private var projection = JournalProjection()
    @State private var editing: JournalEntry?
    @State private var zoneRevision = 0
    let period: (JournalDay) -> JournalPeriod
    var includeFuture = false
    @ViewBuilder let content: (AnalyticsReport) -> Content
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { clock in
            let zone = TimeZone.current
            let today = JournalDay(clock.date, zone: zone)
            let key = ProjectionKey(revision: journal.revision + zoneRevision, period: period(today), today: today,
                                    zone: zone.identifier, ready: journal.status == .ready, active: phase == .active, includeFuture: includeFuture)
            Group {
                if journal.status != .ready { JournalGateView() }
                else if let report = projection.report, projection.key == key { content(report) }
                else { ProgressView("Preparing your journal view…").frame(maxWidth: .infinity, minHeight: 100) }
            }
            .task(id: key) { await projection.refresh(input: journal.analyticsInput(), key: key) }
        }
        .environment(\.editMemoryEntry, { editing = $0 })
        // Keep presentation alive when refreshed results replace their source rows.
        .sheet(item: $editing) { entry in NavigationStack { JournalEditorView(entry: entry) }.modifier(JournalPrivacyCover()) }
        .onChange(of: journal.status) { _, value in if value != .ready { editing = nil } }
        .onChange(of: phase) { _, value in if value != .active { projection.clear() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in zoneRevision += 1 }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in zoneRevision += 1 }
    }
}

struct MemoryEntryRow: View {
    let entryID: UUID
    var detail: String?
    @Environment(JournalSession.self) private var journal
    @Environment(\.journalPalette) private var palette
    @Environment(\.editMemoryEntry) private var edit
    var body: some View {
        if journal.status == .ready, let entry = journal.entries.first(where: { $0.id == entryID && $0.deletedAt == nil }) {
            Button { edit(entry) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title(entry)).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(JournalDay(entry.eventDate, zone: TimeZone(identifier: entry.timeZoneID) ?? .gmt).label)
                        .font(.footnote).foregroundStyle(palette.secondary.color)
                    if let detail { Text(detail).font(.footnote).foregroundStyle(palette.secondary.color).fixedSize(horizontal: false, vertical: true) }
                    if entry.draft { Text("Previously saved emotion in an unfinished entry").font(.footnote).foregroundStyle(palette.secondary.color) }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.vertical, 8).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("memoryEntry-" + entryID.uuidString)
        }
    }
    private func title(_ entry: JournalEntry) -> String {
        if !entry.isEmpty { return entry.displayTitle }
        if let mood = journal.mood(for: entry.id) { return MoodCheckIn.levels[mood.level - 1] }
        return entry.activeAttachments.isEmpty ? "Untitled entry" : "Entry with attachments"
    }
}
enum EntryCollection {
    case all, favorites, milestones, rated, emotion(String), activity(String), day(JournalDay), place(String)
    func ids(_ report: AnalyticsReport) -> [UUID] {
        let entries: [AnalyticsEntry]
        var moods: [AnalyticsMood] = []
        switch self {
        case .all: entries = report.selected
        case .favorites: entries = report.selected.filter(\.favorite)
        case .milestones: entries = report.selected.filter(\.milestone)
        case .place(let key): entries = report.selected.filter { $0.location.map(PlaceGroup.key) == key }
        case .day(let day): entries = report.selected.filter { $0.day == day }; moods = report.moods.filter { $0.day == day }
        case .rated: entries = []; moods = report.moods
        case .emotion(let id): entries = []; moods = report.moods.filter { $0.emotions.contains(id) }
        case .activity(let id): entries = []; moods = report.moods.filter { $0.activities.contains(id) }
        }
        var seen: Set<UUID> = []
        return (entries.map(\.id) + moods.sorted { $0.day > $1.day }.map(\.entryID)).filter { seen.insert($0).inserted }
    }
}
struct AnalyticsEntryList: View {
    let title: String
    let period: JournalPeriod
    var selection: EntryCollection = .all
    var includeFuture = false
    @Environment(\.journalPalette) private var palette
    @State private var limit = 50
    var body: some View {
        JournalProjectionView(period: { _ in period }, includeFuture: includeFuture) { report in
            let ids = selection.ids(report)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if ids.isEmpty { Text("No entries in this view.") }
                    ForEach(Array(ids.prefix(limit)), id: \.self) { MemoryEntryRow(entryID: $0); Divider().accessibilityHidden(true) }
                    if ids.count > limit { Button("Show more entries") { limit += 50 }.frame(minHeight: 44) }
                }.padding(24)
            }.background(palette.background.color)
        }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}
