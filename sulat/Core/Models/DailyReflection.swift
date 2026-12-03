import Foundation

enum ReflectionCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning, afternoon, evening, motivation, quotation, affirmation, weekly, milestone, reminder
    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: "Morning intentions"
        case .afternoon: "Afternoon encouragement"
        case .evening: "Evening reflection"
        case .motivation: "Motivation"
        case .quotation: "Original quotations"
        case .affirmation: "Affirmations"
        case .weekly: "Weekly reflection"
        case .milestone: "Milestone recognition"
        case .reminder: "Journal reminders"
        }
    }
    static func greeting(at date: Date) -> String {
        switch current(at: date) { case .morning: "Good morning"; case .afternoon: "Good afternoon"; default: "Good evening" }
    }
    static func current(at date: Date) -> Self {
        switch Calendar.current.component(.hour, from: date) { case 5..<12: .morning; case 12..<17: .afternoon; default: .evening }
    }
}
enum ReflectionCondition: Sendable { case general, gentle, appreciation, calm, rest, connection, milestone, weekly }
struct ReflectionMessage: Identifiable, Sendable {
    let id: UUID
    let category: ReflectionCategory
    let text: String
    let question: String
    let condition: ReflectionCondition
    var attribution: String { "Sulat original" }
    var personalized: Bool { condition != .general }
    var entry: JournalEntry {
        JournalTemplate(id: id, name: category.title, prompts: [GuidedPrompt(id: id, text: question)]).entry()
    }
}
struct ReflectionSeen: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    let messageID: UUID
    let category: ReflectionCategory
    let day: JournalDay
    let shownAt: Date
}
struct ReflectionState: Codable, Equatable, Sendable {
    static let id = UUID(uuidString: "9C2894B1-E88F-45CB-BDC2-899A60541351")!
    var version = 1
    var seen: [ReflectionSeen] = []
    func validate() throws {
        guard version == 1, seen.count <= 512, Set(seen.map(\.id)).count == seen.count,
              seen.allSatisfy({ $0.shownAt.timeIntervalSince1970.isFinite && $0.day == JournalDay($0.day.date, zone: .gmt) }) else { throw JournalLibrary.Failure.invalidData }
    }
    mutating func record(_ message: ReflectionMessage, at now: Date, day: JournalDay) {
        seen.removeAll { $0.day < day.adding(-59) }
        let latest = seen.last { $0.category == message.category && $0.day == day }
        if latest?.messageID != message.id { seen.append(ReflectionSeen(messageID: message.id, category: message.category, day: day, shownAt: now)) }
        if seen.count > 512 { seen.removeFirst(seen.count - 512) }
    }
}
struct ReflectionEntryFact: Sendable {
    let id: UUID, date: Date, day: JournalDay, draft: Bool, milestone: Bool
}
struct ReflectionMoodFact: Sendable {
    let id: UUID, parent: UUID, pending: Bool, date: Date, day: JournalDay, level: Int
    let tags: Set<String>
}
struct ReflectionInput: Sendable {
    var entries: [ReflectionEntryFact] = []
    var moods: [ReflectionMoodFact] = []
    var knownTags: Set<String> = []
}
struct ReflectionContext: Sendable {
    var level: Int?
    var tags: Set<String> = []
    var milestone = false
    var hasHistory = false
    static func build(_ input: ReflectionInput, now: Date, day: JournalDay) -> Self {
        let period = JournalPeriod.recent(7, today: day)
        let parents = Dictionary(input.entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let entries = parents.values.filter { !$0.draft && $0.date <= now && period.contains($0.day) }
        var seen: Set<UUID> = []
        let moods = input.moods.filter { mood in
            guard mood.date <= now, period.contains(mood.day), (1...5).contains(mood.level), seen.insert(mood.id).inserted,
                  let parent = parents[mood.parent] else { return false }
            return mood.pending ? parent.draft : !parent.draft
        }.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
        return Self(level: moods.first?.level, tags: (moods.first?.tags ?? []).intersection(input.knownTags),
                    milestone: entries.contains(where: \.milestone), hasHistory: !entries.isEmpty || !moods.isEmpty)
    }
    func permits(_ condition: ReflectionCondition) -> Bool {
        switch condition {
        case .general: true
        case .gentle: level.map { $0 <= 2 } ?? false
        case .appreciation: level.map { $0 >= 4 } ?? false
        case .calm: tags.contains("emotion.calm")
        case .rest: tags.contains("activity.rest")
        case .connection: tags.contains("activity.connection")
        case .milestone: milestone
        case .weekly: hasHistory
        }
    }
}
enum ReflectionSelection {
    static func choose(category: ReflectionCategory, context: ReflectionContext, state: ReflectionState, day: JournalDay, personalized: Bool, another: Bool) -> ReflectionMessage {
        let context = personalized ? context : ReflectionContext()
        let eligible = ReflectionCatalog.messages.filter { $0.category == category && context.permits($0.condition) }
        let latest = state.seen.last { $0.day == day && $0.category == category }
        if !another, let latest, let current = eligible.first(where: { $0.id == latest.messageID }) { return current }
        let pool = eligible.filter { !another || eligible.count == 1 || $0.id != latest?.messageID }
        let recent = state.seen.filter { JournalPeriod.recent(7, today: day).contains($0.day) }
        let unused = pool.filter { message in !recent.contains { $0.messageID == message.id } }
        let preferred = unused.filter(\.personalized)
        let candidates = !preferred.isEmpty ? preferred : !unused.isEmpty ? unused : pool
        // A stable day/type rotation avoids process-randomized Hasher and private-text seeds.
        if !unused.isEmpty {
            let ordinal = JournalDay.calendar.dateComponents([.day], from: JournalDay(year: 2000, month: 1, day: 1).date, to: day.date).day ?? 0
            return candidates[((ordinal % candidates.count) + candidates.count) % candidates.count]
        }
        return candidates.min { left, right in
            let lhs = recent.last { $0.messageID == left.id }?.shownAt ?? .distantPast
            let rhs = recent.last { $0.messageID == right.id }?.shownAt ?? .distantPast
            return lhs == rhs ? left.id.uuidString < right.id.uuidString : lhs < rhs
        }!
    }
}
