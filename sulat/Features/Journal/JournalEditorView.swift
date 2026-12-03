import SwiftUI

struct JournalEditorView: View {
    @Environment(ReminderCoordinator.self) private var reminders
    @State private var presentationOwner = UUID()
    @State private var openingEpoch: UInt64?
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.journalPalette) private var palette
    @State var entry: JournalEntry
    @State private var emotion: MoodCheckIn?
    @State private var emotionInitialized = false
    @State private var autosave = DraftAutosave()
    @State private var saveState = "Not saved yet"
    @State private var failed = false
    @State private var discard = false
    @State private var showDetails = false
    @State private var showAttachments = false
    private enum Field: Hashable { case title, body, response(Int) }
    @FocusState private var focused: Field?
    var body: some View {
        Form {
            Section("Emotion (optional)") {
                EmotionScale(selected: emotion?.level, identifier: "entryEmotion") { level in
                    if emotion == nil {
                        var value = MoodCheckIn(level: level)
                        value.eventDate = entry.eventDate; value.timeZoneID = entry.timeZoneID
                        emotion = value
                    } else { emotion?.level = level }
                }
                if let emotion {
                    Text(MoodCheckIn.levels[emotion.level - 1]).font(.footnote).foregroundStyle(palette.secondary.color)
                    Button("Remove emotion") { self.emotion = nil }
                        .disabled(journal.isProtectedEditing && emotion.pendingEntryID != nil && !emotion.draft)
                    NavigationLink("Emotion details") {
                        EmotionDetailsView(emotion: Binding(get: { self.emotion ?? emotion }, set: { self.emotion = $0 }))
                    }
                }
            }.listRowBackground(palette.surface.color)
            Section {
                TextField("Title (optional)", text: $entry.title, prompt: Text("Title (optional)").foregroundColor(palette.secondary.color), axis: .vertical).font(.title2)
                    .accessibilityIdentifier("entryTitle").focused($focused, equals: .title)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Text (optional)").font(.footnote).foregroundStyle(palette.secondary.color)
                    TextEditor(text: $entry.body)
                        .scrollContentBackground(.hidden).frame(minHeight: 200)
                        .accessibilityLabel("Entry body").accessibilityIdentifier("entryBody").focused($focused, equals: .body)
                }
            }.listRowBackground(palette.surface.color)
            if entry.guided != nil {
                Section(entry.guided?.name ?? "Guided entry") {
                    ForEach(Array((entry.guided?.prompts ?? []).indices), id: \.self) { index in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(entry.guided!.prompts[index].text).font(.headline)
                            TextEditor(text: Binding(get: { entry.guided!.prompts[index].response }, set: { entry.guided!.prompts[index].response = $0 }))
                                .frame(minHeight: 120).scrollContentBackground(.hidden)
                                .accessibilityLabel("Response: " + entry.guided!.prompts[index].text)
                                .accessibilityIdentifier("guidedResponse-\(index)").focused($focused, equals: .response(index))
                        }
                    }
                }.listRowBackground(palette.surface.color)
            }
            Section {
                Button { showAttachments = true } label: {
                    Label("Attachments (\(entry.activeAttachments.count))", systemImage: "paperclip")
                        .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                }.accessibilityIdentifier("manageAttachments")
            }.listRowBackground(palette.surface.color)
            Section {
                Button("Entry details", systemImage: "slider.horizontal.3") { showDetails = true }
            }.listRowBackground(palette.surface.color)
            Section {
                Text(saveState).font(.footnote).foregroundStyle(palette.secondary.color).accessibilityIdentifier("saveState")
                if failed {
                    Button("Retry saving") { _ = persist(commit: false) }
                    if let saved = journal.entries.first(where: { $0.id == entry.id }) {
                        Button("Revert to last saved version") { autosave.cancel(); entry = saved; emotion = journal.mood(for: saved.id); failed = false; saveState = "Last saved version restored" }
                    }
                }
                if !entry.draft && entry.isEmpty && emotion == nil && entry.activeAttachments.isEmpty {
                    Button("Keep as draft") { entry.draft = true; _ = persist(commit: false) }
                }
                if entry.draft {
                    Button("Discard draft", role: .destructive) { discard = true }
                }
            }.listRowBackground(palette.surface.color)
        }
        .scrollContentBackground(.hidden).background(palette.background.color)
        .modifier(JournalPrivacyCover(locked: journal.status != .ready))
        .navigationTitle(entry.draft ? "New entry" : "Edit entry")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled()
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done editing") { focused = nil }.accessibilityIdentifier("dismissKeyboard")
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 16) {
                Button("Close") {
                    autosave.cancel()
                    if entry.isEmpty && emotion == nil && entry.activeAttachments.isEmpty && !journal.entries.contains(where: { $0.id == entry.id }) { dismiss() }
                    else if persist(commit: false) { dismiss() }
                }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
                Button("Save") { autosave.cancel(); if persist(commit: true) { dismiss() } }
                    .disabled(entry.isEmpty && emotion == nil && entry.activeAttachments.isEmpty).accessibilityIdentifier("saveEntry")
                    .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true))
            }.padding(16).background(palette.surface.color)
        }
        .sheet(isPresented: $showAttachments, onDismiss: { _ = persist(commit: false) }) {
            AttachmentManager(entry: $entry).modifier(JournalPrivacyCover(locked: journal.status != .ready))
        }
        .sheet(isPresented: $showDetails) {
            NavigationStack {
                Form { metadata }
                    .scrollContentBackground(.hidden).background(palette.background.color)
                    .navigationTitle("Entry details")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showDetails = false } } }
            }.modifier(JournalPrivacyCover(locked: journal.status != .ready))
        }
        .onChange(of: entry) { old, new in
            guard old.title != new.title || old.body != new.body || old.eventDate != new.eventDate || old.timeZoneID != new.timeZoneID || old.favorite != new.favorite || old.categoryID != new.categoryID || old.tagIDs != new.tagIDs || old.guided != new.guided || old.milestoneFlag != new.milestoneFlag || old.location != new.location || old.attachments != new.attachments else { return }
            journal.noteInteraction(); autosave.cancel(); saveState = "Waiting to save…"
            autosave.schedule { _ = persist(commit: false) }
        }
        .onChange(of: emotion) { old, new in
            guard emotionInitialized, old != new, new != journal.mood(for: entry.id) else { return }
            journal.noteInteraction(); autosave.cancel(); saveState = "Waiting to save…"
            autosave.schedule { _ = persist(commit: false) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                autosave.cancel()
                if emotionInitialized && (!entry.isEmpty || emotion != nil || !entry.activeAttachments.isEmpty) {
                    let token = UIApplication.shared.beginBackgroundTask(withName: "Save encrypted draft")
                    _ = persist(commit: false)
                    if token != .invalid { UIApplication.shared.endBackgroundTask(token) }
                }
            }
        }
        .onAppear {
            openingEpoch = journal.accessEpoch
            journal.ordinaryEditorOpened(entry.id, owner: presentationOwner)
            reminders.editorOpened(presentationOwner)
            if !emotionInitialized { emotion = journal.mood(for: entry.id); emotionInitialized = true }
            if saveState == "Not saved yet", journal.entries.contains(where: { $0.id == entry.id }) {
                saveState = entry.draft ? "Draft saved on this device" : "Saved on this device"
            }
        }
        .onDisappear { autosave.cancel(); journal.ordinaryEditorClosed(owner: presentationOwner, token: openingEpoch); reminders.editorClosed(presentationOwner) }
        .confirmationDialog("Discard this draft?", isPresented: $discard, titleVisibility: .visible) {
            Button("Discard draft", role: .destructive) {
                autosave.cancel()
                do { try journal.delete(entry, deleteMood: false); dismiss() }
                catch { failed = true; saveState = "Discard failed. Your last saved draft is preserved." }
            }
        }
    }
    private var metadata: some View {
            Section("Details") {
                DatePicker("Entry date", selection: $entry.eventDate)
                    .environment(\.timeZone, TimeZone(identifier: entry.timeZoneID) ?? .gmt)
                Picker("Time zone", selection: $entry.timeZoneID) {
                    ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0).tag($0) }
                }
                Toggle("Favorite", isOn: $entry.favorite)
                Toggle("Milestone", isOn: $entry.milestone).accessibilityIdentifier("entryMilestone")
                NavigationLink("Location (optional)") { EntryLocationEditor(entry: $entry) }.accessibilityIdentifier("entryLocation")
                Picker("Category", selection: $entry.categoryID) {
                    Text("None").tag(nil as UUID?)
                    ForEach(journal.catalog.labels.filter { !$0.isTag }) { Text($0.name).tag(Optional($0.id)) }
                }.accessibilityIdentifier("entryCategory")
                ForEach(journal.catalog.labels.filter(\.isTag)) { label in
                    Toggle(label.name, isOn: Binding(get: { entry.tagIDs.contains(label.id) }, set: {
                        if $0 { entry.tagIDs.insert(label.id) } else { entry.tagIDs.remove(label.id) }
                    })).accessibilityLabel(label.name)
                }
                NavigationLink("Manage categories and tags") { JournalLabelsView() }
            }
    }
    private func persist(commit: Bool) -> Bool {
        if !commit && entry.isEmpty && emotion == nil && entry.activeAttachments.isEmpty && !journal.entries.contains(where: { $0.id == entry.id }) { return true }
        // Catalog edits can unlink labels while this editor is open.
        var value = entry
        let valid = Set(journal.catalog.labels.map(\.id))
        if let id = value.categoryID, !valid.contains(id) { value.categoryID = nil }
        value.tagIDs.formIntersection(valid)
        do {
            entry = try journal.saveEntry(value, emotion: emotion, draft: commit ? false : value.draft)
            emotion = journal.mood(for: entry.id)
            saveState = entry.draft ? "Draft saved on this device" : "Saved on this device"
            failed = false; return true
        } catch { saveState = "Save failed. Your previous saved revision is preserved."; failed = true; return false }
    }
}

