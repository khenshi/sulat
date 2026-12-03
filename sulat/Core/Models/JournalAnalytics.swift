import Foundation

struct JournalDay: Codable, Hashable, Comparable, Sendable, Identifiable {
    let year: Int, month: Int, day: Int
    var id: String { String(format: "%04d-%02d-%02d", year, month, day) }
    static var calendar: Calendar { var value = Calendar(identifier: .gregorian); value.timeZone = .gmt; return value }
    init(year: Int, month: Int, day: Int) { self.year = year; self.month = month; self.day = day }
    init(_ date: Date, zone: TimeZone) {
        var calendar = Self.calendar; calendar.timeZone = zone
        let components = calendar.dateComponents([.era, .year, .month, .day], from: date)
        year = components.era == 0 ? 1 - (components.year ?? 1) : components.year ?? 1
        month = components.month ?? 1; day = components.day ?? 1
    }
    var date: Date {
        Self.calendar.date(from: DateComponents(era: year <= 0 ? 0 : 1, year: year <= 0 ? 1 - year : year, month: month, day: day, hour: 12)) ?? .distantPast
    }
    var monthStart: Self { Self(year: year, month: month, day: 1) }
    func adding(_ days: Int) -> Self { Self(Self.calendar.date(byAdding: .day, value: days, to: date) ?? date, zone: .gmt) }
    var nextMonth: Self { Self(Self.calendar.date(byAdding: .month, value: 1, to: monthStart.date) ?? date, zone: .gmt) }
    var label: String {
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted); style.calendar = Self.calendar; style.timeZone = .gmt
        return date.formatted(style)
    }
    static func < (lhs: Self, rhs: Self) -> Bool { (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day) }
}
struct JournalPeriod: Equatable, Sendable {
    let first: JournalDay, last: JournalDay
    func contains(_ day: JournalDay) -> Bool { first <= day && day <= last }
    static func recent(_ count: Int, today: JournalDay) -> Self { Self(first: today.adding(1 - count), last: today) }
    static func memories(year: Int, month: Int?) -> Self {
        let first = JournalDay(year: year, month: month ?? 1, day: 1)
        let next = month == nil ? JournalDay(year: year + 1, month: 1, day: 1) : first.nextMonth
        return Self(first: first, last: next.adding(-1))
    }
    var monthly: Bool { (JournalDay.calendar.dateComponents([.day], from: first.date, to: last.date).day ?? 0) >= 366 }
}
struct AnalyticsEntry: Sendable, Identifiable {
    let id: UUID
    let day: JournalDay
    let instant: Date
    let draft: Bool
    let deleted: Bool
    let favorite: Bool
    let milestone: Bool
    let location: EntryLocation?
    let photos: [JournalAttachment]
    init(_ value: JournalEntry) {
        id = value.id; instant = value.eventDate; day = JournalDay(value.eventDate, zone: TimeZone(identifier: value.timeZoneID) ?? .gmt)
        draft = value.draft; deleted = value.deletedAt != nil; favorite = value.favorite; milestone = value.milestone; location = value.location
        photos = value.activeAttachments.filter { $0.kind == .photo }
    }
}
struct AnalyticsMood: Sendable, Identifiable {
    let id: UUID
    let entryID: UUID
    let day: JournalDay
    let level: Int
    let emotions: Set<String>, activities: Set<String>
    let pending: Bool
}
struct AnalyticsInput: Sendable {
    var entries: [AnalyticsEntry]
    var moods: [MoodCheckIn]
    var allowed: Set<UUID>
    var privacyExclusions = false
}
struct AnalyticsDay: Sendable, Identifiable {
    let day: JournalDay
    let entryCount: Int
    let levels: [Int]
    var id: String { day.id }
    var mean: Double? { levels.isEmpty ? nil : Double(levels.reduce(0, +)) / Double(levels.count) }
}
struct AnalyticsTrend: Sendable, Identifiable {
    let day: JournalDay
    let mean: Double
    let observations: Int, ratedDays: Int, segment: Int
    var id: String { day.id }
}
struct AnalyticsLabel: Sendable, Identifiable {
    let id: String
    let moods: [AnalyticsMood]
    var distribution: [Int] { (1...5).map { level in moods.filter { $0.level == level }.count } }
}
struct AnalyticsReport: Sendable {
    let entries: [AnalyticsEntry], selected: [AnalyticsEntry]
    let moods: [AnalyticsMood]
    let days: [AnalyticsDay], trend: [AnalyticsTrend]
    let emotions: [AnalyticsLabel], activities: [AnalyticsLabel]
    let currentStreak: Int, longestStreak: Int
    let streaksAvailable: Bool
    let period: JournalPeriod
    var entrySummary: String { "\(selected.count) \(selected.count == 1 ? "entry" : "entries") · \(recordedDays) recorded \(recordedDays == 1 ? "day" : "days")" }
    var recordedDays: Int { Set(selected.map(\.day)).count }
    var ratedDays: Int { days.filter { !$0.levels.isEmpty }.count }
    var mean: Double? { let means = days.compactMap(\.mean); return means.isEmpty ? nil : means.reduce(0, +) / Double(means.count) }
    var distribution: [Int] { (1...5).map { level in moods.filter { $0.level == level }.count } }
    var photoCount: Int { selected.reduce(0) { $0 + $1.photos.count } }
    static func build(_ input: AnalyticsInput, period: JournalPeriod, today: JournalDay, includeFuture: Bool = false) throws -> Self {
        try Task.checkCancellation()
        var seen: Set<UUID> = []
        let parents = Dictionary(input.entries.filter { !$0.deleted && input.allowed.contains($0.id) && seen.insert($0.id).inserted }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let entries = parents.values.filter { !$0.draft }.sorted { $0.instant == $1.instant ? $0.id.uuidString < $1.id.uuidString : $0.instant > $1.instant }
        let selected = entries.filter { period.contains($0.day) && (includeFuture || $0.day <= today) }
        seen = []
        let moods = input.moods.compactMap { value -> AnalyticsMood? in
            guard !value.draft, value.deletedAt == nil, (1...5).contains(value.level), seen.insert(value.id).inserted,
                  let parentID = value.entryID ?? value.pendingEntryID, let parent = parents[parentID],
                  value.pendingEntryID != nil ? parent.draft : !parent.draft else { return nil }
            let day = JournalDay(value.eventDate, zone: TimeZone(identifier: value.timeZoneID) ?? .gmt)
            guard period.contains(day), includeFuture || day <= today else { return nil }
            return AnalyticsMood(id: value.id, entryID: parentID, day: day, level: value.level, emotions: value.emotionIDs, activities: value.activityIDs, pending: value.pendingEntryID != nil)
        }
        let entryDays = Dictionary(grouping: selected, by: \.day), moodDays = Dictionary(grouping: moods, by: \.day)
        let days = Set(entryDays.keys).union(moodDays.keys).sorted().map { AnalyticsDay(day: $0, entryCount: entryDays[$0]?.count ?? 0, levels: moodDays[$0]?.map(\.level) ?? []) }
        let rated = days.filter { $0.mean != nil }
        let grouped = Dictionary(grouping: rated, by: { period.monthly ? $0.day.monthStart : $0.day })
        var segment = 0, previous: JournalDay?
        let trend = grouped.keys.sorted().map { day -> AnalyticsTrend in
            if let previous, (period.monthly ? previous.nextMonth : previous.adding(1)) != day { segment += 1 }
            previous = day
            let values = grouped[day]!
            return AnalyticsTrend(day: day, mean: values.compactMap(\.mean).reduce(0, +) / Double(values.count), observations: values.reduce(0) { $0 + $1.levels.count }, ratedDays: values.count, segment: segment)
        }
        let allDays = Set(entries.filter { $0.day <= today }.map(\.day))
        var current = 0, cursor = allDays.contains(today) ? today : today.adding(-1)
        while allDays.contains(cursor) { current += 1; cursor = cursor.adding(-1) }
        var longest = 0, run = 0, prior: JournalDay?
        for day in allDays.sorted() { run = prior?.adding(1) == day ? run + 1 : 1; longest = max(longest, run); prior = day }
        func labels(activity: Bool) -> [AnalyticsLabel] {
            let ids = Set(moods.flatMap { activity ? $0.activities : $0.emotions })
            return ids.sorted().map { id in AnalyticsLabel(id: id, moods: moods.filter { activity ? $0.activities.contains(id) : $0.emotions.contains(id) }) }.sorted { $0.moods.count == $1.moods.count ? $0.id < $1.id : $0.moods.count > $1.moods.count }
        }
        try Task.checkCancellation()
        return Self(entries: entries, selected: selected, moods: moods, days: days, trend: trend, emotions: labels(activity: false), activities: labels(activity: true), currentStreak: current, longestStreak: longest, streaksAvailable: !input.privacyExclusions && !input.entries.contains(where: { !$0.draft && !$0.deleted && !input.allowed.contains($0.id) }), period: period)
    }
}
