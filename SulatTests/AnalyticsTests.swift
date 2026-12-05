import Foundation
import Testing
@testable import sulat

struct AnalyticsTests {
    private let today = JournalDay(year: 2026, month: 11, day: 30)
    private func entry(_ day: JournalDay, draft: Bool = false) -> JournalEntry {
        var value = JournalEntry(); value.eventDate = day.date; value.timeZoneID = "GMT"; value.draft = draft; value.body = "Synthetic journal"; return value
    }
    private func mood(_ parent: JournalEntry, level: Int, day: JournalDay? = nil) -> MoodCheckIn {
        var value = MoodCheckIn(level: level); value.entryID = parent.id; value.eventDate = (day?.date ?? parent.eventDate); value.timeZoneID = "GMT"; return value
    }
    private func input(_ entries: [JournalEntry], moods: [MoodCheckIn] = [], allowed: Set<UUID>? = nil) -> AnalyticsInput {
        AnalyticsInput(entries: entries.map(AnalyticsEntry.init), moods: moods, allowed: allowed ?? Set(entries.map(\.id)))
    }
    @Test func unequalDailySamplesAreDayWeightedAndCanonical() throws {
        let first = entry(today.adding(-1)), last = entry(today)
        let observations = [mood(first, level: 1), mood(first, level: 1), mood(first, level: 1), mood(last, level: 5)]
        let result = try AnalyticsReport.build(input([first, last], moods: observations + observations), period: .recent(30, today: today), today: today)
        #expect(result.moods.count == 4 && result.ratedDays == 2 && result.mean == 3)
        #expect(result.distribution == [3, 0, 0, 0, 1])
        #expect(result.currentStreak == 2 && result.recordedDays == 2 && result.trend.count == 2)
    }
    @Test func everyUnifiedEntryCountsButDraftDeletedUnauthorizedAndMissingMoodDoNot() throws {
        var text = entry(today), emotion = entry(today.adding(-1)), media = entry(today.adding(-2))
        emotion.body = ""; media.body = ""
        media.attachments = [JournalAttachment(kind: .link, name: "Synthetic", type: "public.url", url: URL(string: "https://example.com"))]
        text.favorite = true; emotion.milestone = true
        let draft = entry(today.adding(-3), draft: true)
        var deleted = entry(today.adding(-3)); deleted.deletedAt = Date()
        var secret = entry(today.adding(-4)); secret.location = EntryLocation(label: "Synthetic private place")
        var hiddenMood = mood(secret, level: 5); hiddenMood.emotionIDs = ["private.label"]
        let result = try AnalyticsReport.build(input([text, text, emotion, media, draft, deleted, secret], moods: [mood(emotion, level: 2), hiddenMood], allowed: [text.id, emotion.id, media.id, draft.id, deleted.id]), period: .recent(30, today: today), today: today)
        #expect(result.selected.count == 3 && result.recordedDays == 3 && result.currentStreak == 3 && result.longestStreak == 3)
        #expect(!result.streaksAvailable)
        #expect(result.moods.count == 1 && result.mean == 2 && result.emotions.isEmpty)
        #expect(!result.entries.contains { $0.id == secret.id || $0.id == draft.id || $0.id == deleted.id })
        #expect(result.selected.filter(\.favorite).count == 1 && result.selected.filter(\.milestone).count == 1)
    }
    @Test func grandfatheredPendingMoodCountsOnceWithoutAddingAnEntryDay() throws {
        var parent = entry(today, draft: true)
        var saved = mood(parent, level: 4, day: today.adding(-3)); saved.entryID = nil; saved.pendingEntryID = parent.id
        let window = JournalPeriod.recent(7, today: today)
        let pending = try AnalyticsReport.build(input([parent], moods: [saved]), period: window, today: today)
        #expect(pending.selected.isEmpty && pending.currentStreak == 0 && pending.recordedDays == 0)
        #expect(pending.moods.count == 1 && pending.moods[0].pending && pending.moods[0].day == today.adding(-3))
        parent.draft = false; saved.entryID = parent.id; saved.pendingEntryID = nil
        let committed = try AnalyticsReport.build(input([parent], moods: [saved]), period: window, today: today)
        #expect(committed.selected.count == 1 && committed.moods.count == 1 && committed.moods[0].id == pending.moods[0].id)
        saved.draft = true
        #expect(try AnalyticsReport.build(input([parent], moods: [saved]), period: window, today: today).moods.isEmpty)
    }
    @Test func calendarDaysRemainStableAcrossDSTLeapYearAndDateLine() throws {
        let parser = ISO8601DateFormatter()
        let before = try #require(parser.date(from: "2026-03-08T06:30:00Z")), after = try #require(parser.date(from: "2026-03-08T07:30:00Z"))
        let ny = try #require(TimeZone(identifier: "America/New_York"))
        #expect(JournalDay(before, zone: ny) == JournalDay(after, zone: ny))
        let leap = JournalDay(year: 2024, month: 2, day: 28)
        #expect(leap.adding(1) == JournalDay(year: 2024, month: 2, day: 29))
        #expect(leap.adding(2) == JournalDay(year: 2024, month: 3, day: 1))
        #expect(JournalPeriod.memories(year: 2024, month: 2).last == leap.adding(1))
        #expect(JournalDay(year: 2025, month: 12, day: 31).adding(1) == JournalDay(year: 2026, month: 1, day: 1))
        let instant = try #require(parser.date(from: "2026-11-29T11:30:00Z"))
        #expect(JournalDay(instant, zone: try #require(TimeZone(identifier: "Pacific/Kiritimati"))) == today)
        #expect(JournalDay(instant, zone: try #require(TimeZone(identifier: "Pacific/Pago_Pago"))) == today.adding(-1))
    }
    @Test func currentCanEndYesterdayAndFutureDaysDoNotCreateStreaks() throws {
        let entries = [entry(today.adding(-3)), entry(today.adding(-2)), entry(today.adding(-1)), entry(today.adding(1))]
        let result = try AnalyticsReport.build(input(entries), period: .recent(1, today: today), today: today)
        #expect(result.selected.isEmpty && result.currentStreak == 3 && result.longestStreak == 3 && result.mean == nil)
        let future = try AnalyticsReport.build(input(entries), period: JournalPeriod(first: today, last: today.adding(3)), today: today, includeFuture: true)
        #expect(future.selected.count == 1 && future.currentStreak == 3)
        let none = try AnalyticsReport.build(input([entry(today.adding(-3))]), period: .recent(7, today: today), today: today)
        #expect(none.currentStreak == 0 && none.longestStreak == 1)
    }
    @Test func missingDaysAndMonthsAreGapsAndMonthlyDisplayDoesNotReweightPeriodMean() throws {
        let days = [JournalDay(year: 2025, month: 1, day: 1), JournalDay(year: 2025, month: 1, day: 2), JournalDay(year: 2025, month: 3, day: 1)]
        let entries = days.map { entry($0) }
        let observations = zip(entries, [1, 5, 5]).map { mood($0.0, level: $0.1) }
        let result = try AnalyticsReport.build(input(entries, moods: observations), period: JournalPeriod(first: days[0], last: today), today: today)
        #expect(result.period.monthly && result.trend.count == 2)
        #expect(result.trend[0].mean == 3 && result.trend[0].ratedDays == 2 && result.trend[1].segment == 1)
        #expect(abs(try #require(result.mean) - 11.0 / 3) < 0.00001)
        let daily = try AnalyticsReport.build(input(entries, moods: observations), period: .memories(year: 2025, month: nil), today: today)
        #expect(!daily.period.monthly && daily.trend.count == 3 && daily.trend.last?.segment == 1)
    }
    @Test func tagsAndSourceEntriesUseExplicitDenominatorsAndNoDuplicateJoins() throws {
        let parent = entry(today)
        var first = mood(parent, level: 1); first.emotionIDs = ["emotion.calm", "emotion.sad"]; first.activityIDs = ["activity.rest"]
        let result = try AnalyticsReport.build(input([parent], moods: [first]), period: .recent(7, today: today), today: today)
        #expect(result.emotions.count == 2 && result.emotions.allSatisfy { $0.moods.count == 1 })
        #expect(result.activities.count == 1 && result.activities[0].distribution == [1, 0, 0, 0, 0])
        #expect(EntryCollection.rated.ids(result) == [parent.id])
        #expect(EntryCollection.activity("activity.work").ids(result).isEmpty)
    }
    @Test func thousandMixedRecordsAcrossYearsHaveBoundedDerivedValues() throws {
        let entries = (0..<1000).map { index -> JournalEntry in var value = entry(today.adding(-index)); value.favorite = index.isMultiple(of: 4)
            if index.isMultiple(of: 5) {
                var photo = JournalAttachment(kind: .photo, name: "Synthetic.jpg", type: "public.jpeg")
                photo.objectID = UUID(); photo.key = Data(repeating: 7, count: 32); value.attachments = [photo]
            }
            return value }
        let observations = entries.enumerated().filter { $0.offset.isMultiple(of: 2) }.map { mood($0.element, level: $0.offset % 5 + 1) }
        let start = Date()
        let result = try AnalyticsReport.build(input(entries, moods: observations), period: JournalPeriod(first: today.adding(-999), last: today), today: today)
        #expect(result.selected.count == 1000 && result.currentStreak == 1000 && result.longestStreak == 1000)
        #expect(result.moods.count == 500 && result.trend.count < 40 && result.photoCount == 200)
        print("M5 synthetic 1,000-entry aggregation seconds: \(Date().timeIntervalSince(start))")
    }
}
