import SwiftUI

struct ReflectionSettingsView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(JournalSession.self) private var journal
    @Environment(ReminderCoordinator.self) private var reminders
    @Environment(\.journalPalette) private var palette
    @State private var problem: String?
    @State private var authorizing = false
    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section("Daily Reflections") {
                Toggle("Show on Today", isOn: $preferences.showReflections).accessibilityIdentifier("showReflections")
                Toggle("Personalize reflections", isOn: $preferences.personalizeReflections)
                    .disabled(journal.status != .ready || preferences.reflectionCleanupPending)
                    .accessibilityIdentifier("personalizeReflections")
                Text("Uses eligible recent emotions, activities and milestones inside Sulat. Notification previews stay generic; journal text never appears in them.")
                    .font(.footnote).foregroundStyle(palette.secondary.color)
                if preferences.reflectionCleanupPending {
                    Text("Personalization is off. Cleanup will finish when the journal is available.").font(.footnote)
                }
            }.listRowBackground(palette.surface.color)
            Section("Reminder times") {
                ForEach(preferences.reminders.slots) { slot in
                    Toggle(isOn: Binding(get: { preferences.reminders.slots.first { $0.id == slot.id }?.enabled ?? false }, set: { value in
                        var updated = preferences.reminders
                        if let index = updated.slots.firstIndex(where: { $0.id == slot.id }) { updated.slots[index].enabled = value; save(updated) }
                    })) { Text(slot.timeLabel) }.accessibilityIdentifier("reminderSlot-\(slot.hour)")
                    NavigationLink("Edit \(slot.timeLabel)") { ReminderSlotEditor(slot: slot) }
                }
                Text("Choose up to four times and their weekdays. These are reminder opportunities; iOS may delay delivery.").font(.footnote).foregroundStyle(palette.secondary.color)
            }.disabled(preferences.reminderProblem != nil).listRowBackground(palette.surface.color)
            Section("Notifications") {
                Toggle("Play a sound", isOn: Binding(get: { preferences.reminders.sound }, set: { value in
                    var updated = preferences.reminders; updated.sound = value; save(updated)
                })).accessibilityIdentifier("reminderSound")
                if preferences.reminders.enabled {
                    Button("Turn reminders off") { var updated = preferences.reminders; updated.enabled = false; save(updated) }.accessibilityIdentifier("disableReminders")
                } else {
                    Button("Enable reminders") { Task { await enable() } }.disabled(authorizing || preferences.reminderProblem != nil).accessibilityIdentifier("enableReminders")
                }
                Text("Preview: A quiet moment is here when you want it.").font(.footnote)
                Text(reminders.status).accessibilityIdentifier("reminderStatus")
                if let next = reminders.nextDate { Text("Next scheduled: " + next.formatted(date: .abbreviated, time: .shortened)).font(.footnote) }
                Button("Retry scheduling") { reminders.reconcile(preferences.reminders) }
                Button("Open iOS notification settings") { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) } }
                Text("Reminders repeat while Sulat is closed. Open Sulat for your current reflection. Focus and Scheduled Summary may delay alerts.").font(.footnote).foregroundStyle(palette.secondary.color)
            }.listRowBackground(palette.surface.color)
            #if DEBUG
            if reminders.supportsIsolatedTest && preferences.reminders.enabled {
                Section("Isolated native test") {
                    Button("Send isolated test reminder") { Task { await reminders.sendIsolatedTest() } }.accessibilityIdentifier("isolatedTestReminder")
                    if !reminders.testDeliveryStatus.isEmpty { Text(reminders.testDeliveryStatus) }
                }
            }
            #endif
            if let problem = problem ?? preferences.reminderProblem { Section { Text(problem).foregroundStyle(palette.destructive.color).accessibilityIdentifier("reminderProblem") } }
            if preferences.reminderProblem != nil { Button("Reset reminder settings") { preferences.resetReminders() } }
        }
        .scrollContentBackground(.hidden).background(palette.background.color)
        .navigationTitle("Reflections & reminders").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
    private func save(_ value: ReminderPreferences) {
        do { try preferences.setReminders(value); problem = nil }
        catch { problem = "Choose valid times and at least one weekday/type. Enabled reminders cannot overlap on the same weekday and minute." }
    }
    private func enable() async {
        guard preferences.reminders.slots.contains(where: \.enabled) else { problem = "Choose at least one reminder time first."; return }
        authorizing = true; defer { authorizing = false }
        if await reminders.authorize() { var updated = preferences.reminders; updated.enabled = true; save(updated) }
        else { problem = reminders.status; reminders.reconcile(preferences.reminders) }
    }
}
private struct ReminderSlotEditor: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @State var slot: ReminderSlot
    @State private var problem = false
    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: slot.hour, minute: slot.minute)) ?? Date() }, set: {
            slot.hour = Calendar.current.component(.hour, from: $0); slot.minute = Calendar.current.component(.minute, from: $0)
        })
    }
    var body: some View {
        Form {
            DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
            Section("Weekdays") {
                ForEach(1...7, id: \.self) { day in
                    Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(get: { slot.weekdays.contains(day) }, set: { selected in
                        if selected { slot.weekdays.insert(day) } else { slot.weekdays.remove(day) }
                    }))
                }
            }
            Section("In-app reflection types") {
                ForEach(ReflectionCategory.allCases) { category in
                    Toggle(category.title, isOn: Binding(get: { slot.categories.contains(category) }, set: { selected in
                        if selected { slot.categories.insert(category) } else { slot.categories.remove(category) }
                    }))
                }
            }
            if problem { Text("Choose a weekday and type, and a time that does not overlap another enabled reminder.").foregroundStyle(palette.destructive.color) }
            Button("Save reminder") {
                do {
                    var updated = preferences.reminders
                    guard let index = updated.slots.firstIndex(where: { $0.id == slot.id }) else { problem = true; return }
                    updated.slots[index] = slot; try preferences.setReminders(updated); dismiss()
                } catch { problem = true }
            }.accessibilityIdentifier("saveReminderSlot")
        }.scrollContentBackground(.hidden).background(palette.background.color).navigationTitle("Reminder time")
    }
}
