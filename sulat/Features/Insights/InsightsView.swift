import SwiftUI
import Charts

struct MoodDistributionView: View {
    let counts: [Int]
    @Environment(\.journalPalette) private var palette
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if counts.reduce(0, +) == 0 { Text("No recorded emotions in this period.").foregroundStyle(palette.secondary.color) }
            else {
                Chart(0..<5, id: \.self) { index in
                    BarMark(x: .value("Level", index + 1), y: .value("Check-ins", counts[index]))
                        .foregroundStyle(palette.chart.color)
                        .accessibilityLabel(MoodCheckIn.levels[index]).accessibilityValue("\(counts[index]) check-ins")
                }.frame(height: 160).accessibilityLabel("Emotion level distribution")
                ForEach(0..<5, id: \.self) { index in Text("\(MoodCheckIn.emojis[index]) \(MoodCheckIn.levels[index]): \(counts[index])").fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}
struct InsightsView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(JournalSession.self) private var journal
    @Environment(\.journalPalette) private var palette
    @State private var mode = 30
    @State private var dayLimit = 50
    @State private var emotionLimit = 50
    @State private var activityLimit = 50
    @State private var first = JournalDay(Date(), zone: .current).adding(-29).date
    @State private var last = JournalDay(Date(), zone: .current).date
    var body: some View {
        JournalProjectionView(period: period) { report in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    controls
                    frequency(report)
                    if preferences.showStreaks && journal.sealedEntries.isEmpty && report.streaksAvailable { StreakValues(current: report.currentStreak, longest: report.longestStreak) }
                    Text("Recorded emotions").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("\(report.moods.count) check-ins across \(report.ratedDays) rated days").accessibilityIdentifier("insightMoodCount")
                    if let mean = report.mean { Text("Mean of daily means: \(mean.formatted(.number.precision(.fractionLength(1)))) of 5").accessibilityIdentifier("insightMean") }
                    Text("The 1–5 scale is a descriptive record. Each rated day has equal weight; missing emotions are absent, never neutral. It is not a clinical score.").font(.footnote).foregroundStyle(palette.secondary.color)
                    MoodDistributionView(counts: report.distribution)
                    trend(report)
                    NavigationLink("Entries with recorded emotions") { AnalyticsEntryList(title: "Recorded emotions", period: report.period, selection: .rated) }.frame(minHeight: 44)
                    labelGroups(report.emotions, activity: false, denominator: report.moods.count, period: report.period)
                    labelGroups(report.activities, activity: true, denominator: report.moods.count, period: report.period)
                    if report.moods.contains(where: \.pending) { Text("Some previously saved emotions belong to unfinished entries. They count once as emotions, not as extra recorded days.").font(.footnote).foregroundStyle(palette.secondary.color) }
                }.padding(24)
            }.background(palette.background.color).accessibilityIdentifier("insightsContent")
        }.navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.background.color, for: .navigationBar, .tabBar)
        .toolbarBackground(.visible, for: .navigationBar, .tabBar)
    }
    private func period(_ today: JournalDay) -> JournalPeriod {
        if mode == 365 { return .memories(year: today.year, month: nil) }
        if mode == 0 {
            let end = min(JournalDay(last, zone: .gmt), today)
            return JournalPeriod(first: min(JournalDay(first, zone: .gmt), end), last: end)
        }
        return .recent(mode, today: today)
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Period", selection: $mode) {
                Text("7 days").tag(7); Text("30 days").tag(30); Text("90 days").tag(90); Text("Calendar year").tag(365); Text("Custom").tag(0)
            }.accessibilityIdentifier("insightsPeriod")
            if mode == 0 {
                DatePicker("From", selection: $first, in: ...last, displayedComponents: .date)
                DatePicker("Through", selection: $last, in: first...max(first, JournalDay(Date(), zone: .current).date), displayedComponents: .date)
            }
            Text("Recorded dates; future days excluded.").font(.footnote).foregroundStyle(palette.secondary.color)
        }.environment(\.calendar, JournalDay.calendar).environment(\.timeZone, .gmt)
    }
    private func frequency(_ report: AnalyticsReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Journaling frequency").font(.headline).accessibilityAddTraits(.isHeader)
            Text(report.entrySummary).accessibilityIdentifier("insightEntryCount")
            DisclosureGroup("How days are counted") {
                Text("Includes emotion-only and attachment-only entries. Multiple entries on a date make one recorded day.").font(.footnote).foregroundStyle(palette.text.color)
            }
            NavigationLink("View these entries") { AnalyticsEntryList(title: "Entries in period", period: report.period) }.frame(minHeight: 44)
            if report.days.isEmpty { Text("Your saved entries will appear here.") }
            else {
                DisclosureGroup("Daily counts and recorded emotions") {
                    ForEach(Array(report.days.reversed().prefix(dayLimit))) { day in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(day.day.label).font(.headline)
                            Text("\(day.entryCount) entries · \(day.levels.count) emotion check-ins")
                            NavigationLink("Open day's entries") { AnalyticsEntryList(title: day.day.label, period: report.period, selection: .day(day.day)) }.frame(minHeight: 44)
                        }.padding(.vertical, 8)
                    }
                    if report.days.count > dayLimit { Button("Show more days") { dayLimit += 50 }.frame(minHeight: 44) }
                }
            }
        }
    }
    @ViewBuilder private func trend(_ report: AnalyticsReport) -> some View {
        if !report.trend.isEmpty {
            Text(report.period.monthly ? "Monthly means of daily means" : "Daily emotion means").font(.headline).accessibilityAddTraits(.isHeader)
            Chart(report.trend) { point in
                LineMark(x: .value("Recorded day", point.day.date), y: .value("Mean level", point.mean), series: .value("Continuous segment", point.segment)).foregroundStyle(palette.chart.color)
                PointMark(x: .value("Recorded day", point.day.date), y: .value("Mean level", point.mean)).foregroundStyle(palette.chart.color)
                    .accessibilityLabel(point.day.label).accessibilityValue("Mean \(point.mean.formatted(.number.precision(.fractionLength(1)))); \(point.observations) check-ins, \(point.ratedDays) rated days")
            }.chartYScale(domain: 1...5).frame(height: 180).environment(\.timeZone, .gmt).accessibilityLabel("Recorded emotion means; gaps mean no recorded mood")
            DisclosureGroup("Chart values") {
                ForEach(report.trend) { point in Text("\(point.day.label): \(point.mean.formatted(.number.precision(.fractionLength(1)))) · \(point.observations) check-ins · \(point.ratedDays) rated days").fixedSize(horizontal: false, vertical: true).padding(.vertical, 8) }
            }
        }
    }
    private func labelGroups(_ groups: [AnalyticsLabel], activity: Bool, denominator: Int, period: JournalPeriod) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(activity ? "Activities and emotions" : "Selected emotions").font(.headline).accessibilityAddTraits(.isHeader)
            if groups.isEmpty { Text(activity ? "No activity tags in this period." : "No emotion tags in this period.").foregroundStyle(palette.secondary.color) }
            Text(activity ? "Associations describe tagged check-ins, not causes. Missing tags do not mean no activity occurred." : "Percentages use rated check-ins, not entries. Multiple selections can total more than 100%.").font(.footnote).foregroundStyle(palette.secondary.color)
            ForEach(Array(groups.prefix(activity ? activityLimit : emotionLimit))) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(journal.moodLabels.first(where: { $0.id == group.id })?.name ?? "Saved label").font(.headline)
                    Text("\(group.moods.count) check-ins")
                    if activity {
                        if group.moods.count < 3 { Text("Not enough tagged history for a pattern summary.").foregroundStyle(palette.secondary.color) }
                        else { DisclosureGroup("Emotion distribution") { MoodDistributionView(counts: group.distribution) } }
                    } else if denominator > 0 { Text("\(Double(group.moods.count * 100) / Double(denominator), specifier: "%.0f")% of \(denominator) check-ins") }
                    NavigationLink("View check-ins") { AnalyticsEntryList(title: "Tagged check-ins", period: period, selection: activity ? .activity(group.id) : .emotion(group.id)) }.frame(minHeight: 44)
                }.padding(.vertical, 8)
            }
            if groups.count > (activity ? activityLimit : emotionLimit) {
                Button("Show more labels") { if activity { activityLimit += 50 } else { emotionLimit += 50 } }.frame(minHeight: 44)
            }
        }
    }
}
struct StreakValues: View {
    let current: Int, longest: Int
    @Environment(\.journalPalette) private var palette
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recorded-day streaks").font(.headline)
            Text("Current: \(current) days · Longest: \(longest) days").accessibilityIdentifier("streakValues")
            Text("Longest uses all eligible history. Current can end today or yesterday. Backdating and travel can change these counts.").font(.footnote).foregroundStyle(palette.secondary.color)
        }
    }
}
struct TodayStreakView: View {
    var body: some View {
        JournalProjectionView(period: { .recent(1, today: $0) }) { report in
            if report.streaksAvailable {
                Text("Recorded-day streak: \(report.currentStreak) days").font(.footnote).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("streakValues")
            }
        }
    }
}
