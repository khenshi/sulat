import SwiftUI

struct EmotionDetailsView: View {
    @Binding var emotion: MoodCheckIn
    var body: some View {
        Form {
            Section("Emotion details") {
                Text("Originally recorded: " + emotion.eventDate.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote)
                Text("Emotion notes").font(.headline)
                TextEditor(text: $emotion.note).frame(minHeight: 120).accessibilityLabel("Emotion notes")
                NavigationLink("Emotions and activities") { MoodSelectionsView(mood: $emotion) }
            }
        }.navigationTitle("Emotion details")
    }
}

struct MoodSelectionsView: View {
    @Environment(JournalSession.self) private var journal
    @Binding var mood: MoodCheckIn
    var body: some View {
        Form {
            ForEach([false, true], id: \.self) { activity in
                Section(activity ? "Activities" : "Emotions") {
                    ForEach(journal.moodLabels.filter { $0.activity == activity }) { label in
                        Toggle(label.name, isOn: Binding(get: { activity ? mood.activityIDs.contains(label.id) : mood.emotionIDs.contains(label.id) }, set: { selected in
                            if activity { if selected { mood.activityIDs.insert(label.id) } else { mood.activityIDs.remove(label.id) } }
                            else { if selected { mood.emotionIDs.insert(label.id) } else { mood.emotionIDs.remove(label.id) } }
                        })).accessibilityLabel(label.name)
                    }
                }
            }
            NavigationLink("Manage custom labels") { MoodVocabularyView() }
        }.navigationTitle("Emotions and activities")
        .onDisappear {
            mood.emotionIDs.formIntersection(Set(journal.moodLabels.filter { !$0.activity }.map(\.id)))
            mood.activityIDs.formIntersection(Set(journal.moodLabels.filter(\.activity).map(\.id)))
        }
    }
}

private struct MoodVocabularyView: View {
    @Environment(JournalSession.self) private var journal
    @State private var name = ""
    @State private var activity = false
    @State private var editing: MoodLabel?
    @State private var failed = false
    var body: some View {
        Form {
            Section(editing == nil ? "New label" : "Rename label") {
                TextField("Name", text: $name)
                if editing == nil { Toggle("Activity", isOn: $activity) }
                Button("Save label") {
                    do { var value = editing ?? MoodLabel(name: name, activity: activity); value.name = name
                        try journal.saveMoodLabel(value); editing = nil; name = ""
                    } catch { failed = true }
                }
            }
            ForEach(journal.vocabulary.labels) { label in
                HStack {
                    Button(label.name) { editing = label; name = label.name }
                    Spacer()
                    Button("Remove", role: .destructive) { do { try journal.removeMoodLabel(label) } catch { failed = true } }
                }.buttonStyle(.borderless)
            }
        }.navigationTitle("Custom labels")
        .alert("Label could not be saved", isPresented: $failed) { Button("OK", role: .cancel) {} }
    }
}
