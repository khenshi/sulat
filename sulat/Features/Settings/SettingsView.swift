import SwiftUI

struct SettingsView: View {
    @Environment(JournalSession.self) private var journal
    @State private var mediaSize: Int64?
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    var body: some View {
        @Bindable var preferences = preferences
        Form {
            #if DEBUG
            if M7ValidationView.enabled { NavigationLink("M7 synthetic validation") { M7ValidationView() }.accessibilityIdentifier("m7Validation") }
            #endif
            Section("Appearance") {
                NavigationLink("Color theme") { ThemePickerView() }
                    .accessibilityIdentifier("colorTheme")
                Picker("Appearance", selection: $preferences.appearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.title).tag(appearance)
                    }
                }
                .accessibilityIdentifier("appearance")
                Button("Reset appearance") { preferences.resetAppearance() }
                    .accessibilityIdentifier("resetAppearance")
            }
            .listRowBackground(palette.surface.color)
            Section { NavigationLink("Daily Reflections & reminders") { ReflectionSettingsView() }.accessibilityIdentifier("reflectionSettings") }
                .listRowBackground(palette.surface.color)
            Section {
                NavigationLink("Widgets & Shortcuts") { CaptureHelpView() }.accessibilityIdentifier("captureHelp")
            }.listRowBackground(palette.surface.color)
            Section("Memories and insights") {
                Toggle("Show streaks", isOn: $preferences.showStreaks).accessibilityIdentifier("showStreaks")
                Text("Recorded-day streaks include text, emotion-only and attachment-only entries. They are optional.").font(.footnote).foregroundStyle(palette.secondary.color)
                MapConsentView()
            }.listRowBackground(palette.surface.color)
            Section {
                NavigationLink("Your data") { JournalDataSettingsView() }.accessibilityIdentifier("dataSettings")
                NavigationLink("Security & recovery") { JournalSecuritySettingsView() }.disabled(journal.status != .ready).accessibilityIdentifier("securitySettings")
            }.listRowBackground(palette.surface.color)
            Section("Local attachment storage") {
                if !journal.sealedEntries.isEmpty { Text("Protected storage is excluded from this breakdown.") }
                else if let mediaSize { Text(ByteCountFormatter.string(fromByteCount: mediaSize, countStyle: .file)) }
                else { Text("Open your encrypted journal to view attachment storage.") }
                Text("Encrypted removed attachments are retained. Removing them does not immediately free storage.").font(.footnote)
            }.listRowBackground(palette.surface.color)
            Section("About this build") {
                Text("Encrypted local journaling").font(.headline)
                Text("Text, emotions and attachments are available locally. App lock and protected entries can be enabled in Security & recovery. Encrypted backup, restore and readable exports are in Your data. iCloud sync is deferred. Encrypted library files may be included in iPhone backups. Set up recovery before relying on those copies, and keep your code separately.")
                    .foregroundStyle(palette.secondary.color)
            }
            .listRowBackground(palette.surface.color)
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.color)
        .task { if journal.sealedEntries.isEmpty { mediaSize = try? await journal.attachmentStore?.diskUsage() } }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

struct ThemePickerView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // A fixed set of buttons avoids iOS 17 List's large-text clipping audit failure.
                VStack(spacing: 0) {
                    ForEach(JournalTheme.allCases) { theme in
                        Button {
                            preferences.theme = theme
                        } label: {
                            HStack(spacing: 16) {
                                let preview = theme.palette(dark: colorScheme == .dark)
                                HStack(spacing: 4) {
                                    ForEach([preview.background.hex, preview.primary.hex, preview.accent.hex], id: \.self) { hex in
                                        Circle().fill(ThemeColor(hex).color).frame(width: 16, height: 16)
                                    }
                                }
                                .accessibilityHidden(true)
                                Text(theme.title).foregroundStyle(palette.text.color)
                                Spacer()
                                if preferences.theme == theme {
                                    Image(systemName: "checkmark").foregroundStyle(palette.primary.color)
                                }
                            }
                            .frame(minHeight: 44)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(theme.title)
                        .accessibilityAddTraits(preferences.theme == theme ? [.isSelected] : [])
                        .accessibilityIdentifier("theme-" + theme.rawValue)
                        if theme != JournalTheme.allCases.last {
                            Divider().overlay(palette.separator.color)
                                .padding(.horizontal, 20)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .background(palette.surface.color, in: RoundedRectangle(cornerRadius: 12))
                Text("Set light or dark in Appearance.")
                    .font(.footnote)
                    .foregroundStyle(palette.secondary.color)
            }
            .padding(20)
        }
        .background(palette.background.color)
        .navigationTitle("Color theme")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}
