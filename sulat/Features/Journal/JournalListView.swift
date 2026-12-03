import SwiftUI

struct JournalListView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    let today: Bool
    @State private var search = ""
    @State private var favorite = false
    @State private var categoryID: UUID?
    @State private var tagID: UUID?
    @State private var useDateRange = false
    @State private var from = Calendar.current.startOfDay(for: Date())
    @State private var through = Date()
    @State private var editing: JournalEntry?
    @State private var deleting: JournalEntry?
    @State private var failure = false
    @State private var limit = 50
    @State private var showFilters = false
    @State private var showTemplates = false
    @State private var moodLevel: Int?
    @State private var emotionID: String?
    @State private var attachmentKind: JournalAttachment.Kind?
    @State private var duplicating = false
    @State private var duplicateTask: Task<Void, Never>?
    private var filtered: [JournalEntry] {
        let query = JournalQuery(text: search, favoritesOnly: favorite, categoryID: categoryID,
                                 tagID: tagID, interval: useDateRange ? from...max(from, through) : nil, moodLevel: moodLevel, emotionID: emotionID, attachmentKind: attachmentKind)
        return journal.active.filter { query.includes($0, mood: journal.mood(for: $0.id)) }
    }

    var body: some View {
        Group {
            if journal.status != .ready { JournalGateView() }
            else {
                List {
                    if today {
                        Section {
                            Text("How are you feeling?").font(.headline)
                            EmotionScale(selected: nil, identifier: "quickEmotion", logging: true, customFaces: true) { level in
                                do { try journal.logEmotion(level) } catch { failure = true }
                            }
                        } header: {
                            if preferences.showReflections {
                                TimelineView(.periodic(from: .now, by: 60)) { clock in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(ReflectionCategory.greeting(at: clock.date)).font(.headline).accessibilityIdentifier("reflectionGreeting")
                                        Text(clock.date.formatted(date: .abbreviated, time: .omitted)).font(.footnote)
                                    }.textCase(nil).foregroundStyle(palette.secondary.color)
                                }
                            }
                        }
                        Section {
                            Button { showTemplates = true } label: {
                                HStack(spacing: 16) {
                                    Text("Write a new entry")
                                        .font(.headline)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "pencil.and.outline")
                                        .font(.system(size: 44, weight: .light))
                                        .foregroundStyle(palette.primary.color)
                                        .rotationEffect(.degrees(-12))
                                        .accessibilityHidden(true)
                                }.padding(.vertical, 16).frame(minHeight: 72)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityIdentifier("writeNewEntryCard")
                                .accessibilityHint("Choose a template or free writing")
                        }
                        if journal.recoveryDeferred {
                            Section {
                                NavigationLink { JournalSecuritySettingsView() } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Secure your recovery").font(.headline)
                                        Text("Save a recovery code before you need it.")
                                            .font(.footnote).foregroundStyle(palette.secondary.color)
                                    }.padding(.vertical, 4)
                                }.accessibilityIdentifier("secureRecovery")
                            }
                        }
                        if preferences.showReflections {
                            Section {
                                NavigationLink { DailyReflectionView() } label: {
                                    Text("Daily Reflections").accessibilityIdentifier("dailyReflectionTitle")
                                }.accessibilityIdentifier("dailyReflections")
                            }
                        }
                        if preferences.showStreaks && journal.sealedEntries.isEmpty { Section { TodayStreakView() } }
                    } else {
                        Section("Search") {
                            TextField("Search", text: $search, prompt: Text("Search").foregroundColor(palette.secondary.color))
                                .accessibilityIdentifier("journalSearch").submitLabel(.search)
                            if !search.isEmpty {
                                Button("Clear search") { search = "" }.accessibilityIdentifier("clearSearch")
                            }
                        }
                        Section {
                            Button("Filters", systemImage: "line.3.horizontal.decrease.circle") { showFilters = true }
                            Button("Templates") { showTemplates = true }
                        }

                    }
                    if filtered.isEmpty && !today {
                        Section {
                            Text(search.isEmpty ? "No entries yet." : "No matches.")
                                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
                        }
                    }
                    if !today && !journal.sealedEntries.isEmpty {
                        Section("Protected entries") {
                            ForEach(journal.sealedEntries) { sealed in
                                Button { journal.openProtectedEntry(sealed.id) } label: { Label("Protected entry", systemImage: "lock.fill").frame(minHeight: 44) }
                                    .accessibilityIdentifier("protectedEntry-" + sealed.id.uuidString)
                                    .contextMenu {
                                        Button("Duplicate protected entry") { journal.duplicateProtected(sealed.id) }
                                        Button("Remove protection") { journal.setProtection(sealed.id, protected: false) }
                                    }
                            }
                            Text("Protected entries are excluded from search, Memories, Insights and Daily Reflections.").font(.footnote).foregroundStyle(palette.secondary.color)
                        }
                    }
                    ForEach(groups, id: \.key) { group in
                        Section {
                            ForEach(group.values) { entry in
                            Button { editing = entry } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        if let emotion = journal.mood(for: entry.id) {
                                            Text(MoodCheckIn.emojis[emotion.level - 1]).accessibilityHidden(true)
                                        }
                                        Text(rowTitle(entry)).font(.headline)
                                        if entry.favorite { Image(systemName: "star.fill").accessibilityLabel("Favorite") }
                                    }
                                    if !entry.body.isEmpty { Text(entry.body).lineLimit(2).foregroundStyle(palette.secondary.color) }
                                    else if let emotion = journal.mood(for: entry.id), !emotion.note.isEmpty {
                                        Text(emotion.note).lineLimit(2).foregroundStyle(palette.secondary.color)
                                    }
                                    if !entry.activeAttachments.isEmpty { Label("\(entry.activeAttachments.count) attachment\(entry.activeAttachments.count == 1 ? "" : "s")", systemImage: "paperclip").font(.caption).foregroundStyle(palette.secondary.color) }
                                    Text(entry.draft ? "Draft" : entry.eventDate.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(palette.secondary.color)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                            }.buttonStyle(.plain)
                            .contextMenu {
                                if journal.securityPolicy != nil {
                                    Button("Protect entry", systemImage: "lock") { journal.setProtection(entry.id, protected: true) }
                                }
                                Button("Duplicate", systemImage: "doc.on.doc") {
                                    duplicating = true
                                    duplicateTask = Task { defer { duplicating = false }; do { try await journal.duplicateWithAttachments(entry) } catch is CancellationError {} catch { failure = true } }
                                }.disabled(duplicating)
                                Button(entry.favorite ? "Remove favorite" : "Favorite", systemImage: "star") {
                                    var updated = entry; updated.favorite.toggle()
                                    perform { _ = try journal.save(updated, draft: entry.draft) }
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
                            }
                            }
                        } header: { if let first = group.values.first { Text(dayLabel(first)) } }
                    }
                    if !today && filtered.count > limit { Button("Show more entries") { limit += 50 } }
                }
                .scrollContentBackground(.hidden).background(palette.background.color)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("New entry", systemImage: "square.and.pencil") { editing = JournalEntry() }.accessibilityIdentifier("newEntry")
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if duplicating {
                VStack(spacing: 12) {
                    ProgressView("Duplicating encrypted entry…")
                    Button("Cancel duplication") { duplicateTask?.cancel() }.frame(minHeight: 44)
                }.padding(16).frame(maxWidth: .infinity).background(palette.surface.color)
            }
        }
        .onDisappear { duplicateTask?.cancel() }
        .onChange(of: journal.moodLabels) { _, labels in
            if let emotionID, !labels.contains(where: { $0.id == emotionID && !$0.activity }) { self.emotionID = nil }
        }
        .sheet(isPresented: $showFilters) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) { filters }.padding(24)
                }.background(palette.background.color)
                .navigationTitle("Filters")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showFilters = false } } }
            }.modifier(JournalPrivacyCover())
        }
        .sheet(isPresented: $showTemplates) { NavigationStack { TemplateLibraryView() }.modifier(JournalPrivacyCover()) }
        .sheet(item: $editing) { entry in NavigationStack { JournalEditorView(entry: entry) }.modifier(JournalPrivacyCover()) }
        .confirmationDialog("Delete this entry?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete entry", role: .destructive) { if let deleting { perform { try journal.delete(deleting) } }; deleting = nil }
        } message: { Text("The entry and its emotion will leave your journal. Encrypted deletion records are retained; backups may retain earlier copies.") }
        .alert("Could not save the change", isPresented: $failure) { Button("OK", role: .cancel) {} } message: { Text("Your previous saved data is preserved. Try again.") }
    }
    @ViewBuilder private var filters: some View {
        Picker("Attachment type", selection: $attachmentKind) {
            Text("All").tag(nil as JournalAttachment.Kind?)
            ForEach(JournalAttachment.Kind.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Optional($0)) }
        }

                            Menu("Mood: " + (moodLevel.map { MoodCheckIn.levels[$0 - 1] } ?? "All")) {
                                Button("All moods") { moodLevel = nil }
                                ForEach(1...5, id: \.self) { level in Button(MoodCheckIn.levels[level - 1]) { moodLevel = level } }
                            }
                            Menu("Emotion: " + (journal.moodLabels.first(where: { $0.id == emotionID })?.name ?? "All")) {
                                Button("All emotions") { emotionID = nil }
                                ForEach(journal.moodLabels.filter { !$0.activity }) { label in Button(label.name) { emotionID = label.id } }
                            }
                            Toggle("Favorites only", isOn: $favorite)
                            labelFilter("Category", isTag: false, selection: $categoryID)
                            labelFilter("Tag", isTag: true, selection: $tagID)
                            Toggle("Filter by date", isOn: $useDateRange)
                            if useDateRange {
                                DatePicker("From", selection: $from)
                                DatePicker("Through", selection: $through, in: from...)
                            }
                            NavigationLink("Manage categories and tags") { JournalLabelsView() }
                            }
    private func rowTitle(_ entry: JournalEntry) -> String {
        if entry.isEmpty, let emotion = journal.mood(for: entry.id) { return MoodCheckIn.levels[emotion.level - 1] }
        if entry.isEmpty, !entry.activeAttachments.isEmpty { return "Entry with attachments" }
        return entry.displayTitle
    }
    private func labelFilter(_ title: String, isTag: Bool, selection: Binding<UUID?>) -> some View {
        Menu {
            Button("All") { selection.wrappedValue = nil }
            ForEach(journal.catalog.labels.filter { $0.isTag == isTag }) { label in
                Button(label.name) { selection.wrappedValue = label.id }
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(palette.text.color)
                Text(journal.catalog.labels.first(where: { $0.id == selection.wrappedValue })?.name ?? "All")
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }.accessibilityIdentifier(isTag ? "filterTag" : "filterCategory")
    }
    private var groups: [(key: String, values: [JournalEntry])] {
        let visible = Array(filtered.prefix(today ? 5 : limit))
        return Dictionary(grouping: visible, by: \.dayKey).map { (key: $0.key, values: $0.value) }.sorted { $0.key > $1.key }
    }
    private func perform(_ action: () throws -> Void) { do { try action() } catch { failure = true } }
    private func dayLabel(_ entry: JournalEntry) -> String {
        var style = Date.FormatStyle(date: .complete, time: .omitted)
        style.timeZone = TimeZone(identifier: entry.timeZoneID) ?? .gmt
        return entry.eventDate.formatted(style)
    }
}

struct JournalLabelsView: View {
    @Environment(JournalSession.self) private var journal
    @State private var name = ""
    @State private var isTag = false
    @State private var renaming: JournalLabel?
    @State private var rename = ""
    @State private var failure = false
    var body: some View {
        Form {
            Section("Add a label") {
                TextField("Name", text: $name)
                Toggle("Tag", isOn: $isTag)
                Button("Add") { perform { try journal.addLabel(name, isTag: isTag); name = "" } }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            ForEach([false, true], id: \.self) { tags in
                Section(tags ? "Tags" : "Categories") {
                    ForEach(journal.catalog.labels.filter { $0.isTag == tags }) { label in
                        HStack {
                            Button(label.name) { rename = label.name; renaming = label }
                            Spacer()
                            Button("Unlink", role: .destructive) { perform { try journal.removeLabel(label) } }
                        }
                    }
                }
            }
        }
        .navigationTitle("Categories and tags")
        .alert("Rename label", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $rename)
            Button("Save") { if let renaming { perform { try journal.renameLabel(renaming, name: rename) } }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert("Change could not be saved", isPresented: $failure) { Button("OK", role: .cancel) {} }
    }
    private func perform(_ action: () throws -> Void) { do { try action() } catch { failure = true } }
}
