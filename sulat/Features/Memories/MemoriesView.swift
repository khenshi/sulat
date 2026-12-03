import SwiftUI

struct MemoriesView: View {
    @Environment(\.journalPalette) private var palette
    @State private var year = JournalDay(Date(), zone: .current).year
    @State private var month = JournalDay(Date(), zone: .current).month
    @State private var wholeYear = false
    @State private var choosePeriod = false
    var body: some View {
        JournalProjectionView(period: { _ in .memories(year: year, month: wholeYear ? nil : month) }, includeFuture: true) { report in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(wholeYear ? String(year) : "\(monthName(month)) \(year)").font(.title2).accessibilityAddTraits(.isHeader)
                    DisclosureGroup("Change period", isExpanded: $choosePeriod) { periodPicker(report) }
                    recap(report)
                    NavigationLink("Favorites (\(report.selected.filter(\.favorite).count))") {
                        AnalyticsEntryList(title: "Favorites", period: report.period, selection: .favorites, includeFuture: true)
                    }.frame(minHeight: 44).accessibilityIdentifier("memoryFavorites")
                    NavigationLink("Milestones (\(report.selected.filter(\.milestone).count))") {
                        AnalyticsEntryList(title: "Milestones", period: report.period, selection: .milestones, includeFuture: true)
                    }.frame(minHeight: 44).accessibilityIdentifier("memoryMilestones")
                    NavigationLink("Photos (\(report.photoCount))") { MemoryPhotosView(period: report.period) }
                        .frame(minHeight: 44).accessibilityIdentifier("memoryPhotos")
                    NavigationLink("Places (\(report.selected.filter { $0.location != nil }.count))") { MemoryPlacesView(period: report.period) }
                        .frame(minHeight: 44).accessibilityIdentifier("memoryPlaces")
                    if report.selected.isEmpty { Text("No memories in this period. Entries you save will appear here.").foregroundStyle(palette.secondary.color) }
                    NavigationLink("Entries in this period (\(report.selected.count))") {
                        AnalyticsEntryList(title: wholeYear ? "Year's entries" : "Month's entries", period: report.period, includeFuture: true)
                    }.frame(minHeight: 44).accessibilityIdentifier("memoryEntries")
                    if report.selected.contains(where: { $0.day > JournalDay(Date(), zone: .current) }) || report.moods.contains(where: { $0.day > JournalDay(Date(), zone: .current) }) {
                        Text("This period includes future-dated entries. They do not count toward current Insights or streaks yet.").font(.footnote).foregroundStyle(palette.secondary.color)
                    }
                }.padding(24)
            }.background(palette.background.color).accessibilityIdentifier("memoriesContent")
        }.navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.background.color, for: .navigationBar, .tabBar)
        .toolbarBackground(.visible, for: .navigationBar, .tabBar)
    }
    private func periodPicker(_ report: AnalyticsReport) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Year", selection: $year) {
                ForEach(Array(Set(report.entries.map { $0.day.year } + [year, JournalDay(Date(), zone: .current).year])).sorted(by: >), id: \.self) { Text(String($0)).tag($0) }
            }.accessibilityIdentifier("memoriesYear")
            Toggle("Whole year", isOn: $wholeYear).accessibilityIdentifier("memoryWholeYear")
            if !wholeYear {
                Picker("Month", selection: $month) {
                    ForEach(1...12, id: \.self) { Text(monthName($0)).tag($0) }
                }.accessibilityIdentifier("memoriesMonth")
            }
            Text("Periods follow each entry's recorded calendar date.").font(.footnote).foregroundStyle(palette.secondary.color)
        }
    }
    private func monthName(_ number: Int) -> String {
        let formatter = DateFormatter(); formatter.calendar = JournalDay.calendar; return formatter.monthSymbols[number - 1]
    }
    private func recap(_ report: AnalyticsReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recap").font(.headline).accessibilityAddTraits(.isHeader)
            Text(report.entrySummary).accessibilityIdentifier("recapCounts")
            Text("\(report.moods.count) emotion check-ins · \(report.photoCount) photos")
            DisclosureGroup("About this recap") {
                Text("Includes emotion-only and attachment-only entries. This is a record of your journal, not a measure of personal growth.")
                    .font(.footnote).foregroundStyle(palette.text.color)
            }
            DisclosureGroup("Recorded emotions") { MoodDistributionView(counts: report.distribution) }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MemoryPhoto: Identifiable {
    let entryID: UUID
    let attachment: JournalAttachment
    var id: UUID { attachment.id }
}
struct MemoryPhotosView: View {
    let period: JournalPeriod
    @Environment(\.journalPalette) private var palette
    @State private var page = 0
    @State private var preview: JournalAttachment?
    var body: some View {
        JournalProjectionView(period: { _ in period }, includeFuture: true) { report in
            let photos = report.selected.flatMap { entry in entry.photos.map { MemoryPhoto(entryID: entry.id, attachment: $0) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if photos.isEmpty { Text("No photos in this period.") }
                    ForEach(Array(photos.dropFirst(page * 50).prefix(50))) { item in
                        VStack(alignment: .leading, spacing: 12) {
                            Button { preview = item.attachment } label: {
                                HStack(alignment: .top) {
                                    if let thumbnail = item.attachment.thumbnail { AttachmentThumbnailView(thumbnail: thumbnail) }
                                    else { Image(systemName: "photo").accessibilityHidden(true) }
                                    Text(item.attachment.name).fixedSize(horizontal: false, vertical: true)
                                }.frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("Preview " + item.attachment.name)
                            MemoryEntryRow(entryID: item.entryID, detail: "Open this photo's entry")
                        }
                        Divider().accessibilityHidden(true)
                    }
                    if page > 0 { Button("Previous photos") { page -= 1 }.frame(minHeight: 44) }
                    if photos.count > (page + 1) * 50 { Button("Next photos") { page += 1 }.frame(minHeight: 44) }
                    Text("Up to 50 thumbnails per page. Missing media stays in your journal with an unavailable preview.").font(.footnote).foregroundStyle(palette.secondary.color)
                }.padding(24)
            }.background(palette.background.color)
            .onChange(of: photos.map(\.id)) { _, _ in page = 0; preview = nil }
        }.navigationTitle("Photos").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $preview) { AttachmentPreview(attachment: $0).modifier(JournalPrivacyCover()) }
    }
}
