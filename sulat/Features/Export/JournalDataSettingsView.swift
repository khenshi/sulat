import SwiftUI

struct JournalDataSettingsView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.journalPalette) private var palette
    @State private var deleteFirst = false
    @State private var deleteSecond = false
    var body: some View {
        Form {
            Group {
            Section("Encrypted backup") {
                Button("Save encrypted backup to Files") { journal.requestBackup() }.disabled(journal.status != .ready || journal.securityPolicy == nil)
                    .accessibilityIdentifier("createBackup")
                Text("Includes drafts, deleted entries and encrypted media. Previous journals are excluded.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                Text("Keep the recovery code separately. Files copies stay outside Sulat’s control.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                if journal.securityPolicy == nil { Text("Enable Security & recovery before creating a portable backup or readable export.") }
                if journal.status == .ready, journal.securityPolicy != nil { Button("Review retained previous journals") { journal.reviewRetainedJournals() } }
                Button("Restore an encrypted backup") { journal.requestBackupImport() }.disabled(journal.securityOperationActive || journal.status == .deletion).accessibilityIdentifier("restoreBackup")
            }
            if journal.status == .ready, journal.securityPolicy != nil {
                Section("Readable copies") {
                    NavigationLink("Export selected entries") { JournalExportSelectionView() }.accessibilityIdentifier("readableExport")
                    Text("Readable copies leave Sulat’s protection. They are not restorable backups.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Delete local journals") {
                Button("Delete all local journal data", role: .destructive) { deleteFirst = true }.disabled(journal.securityOperationActive)
                Text("Deletes active and retained local journals and scoped keys after a safe restart. Exported copies and iPhone backups remain outside this action.").font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
        }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color).confirmationDialog("Delete all local journals?", isPresented: $deleteFirst, titleVisibility: .visible) {
            Button("Review permanent deletion", role: .destructive) { deleteSecond = true }
        } message: { Text("All active and retained local entries, emotions, attachments and recovery access on this device will be removed. This cannot be undone without a separate backup and code.") }
        .alert("Confirm local deletion", isPresented: $deleteSecond) {
            Button("Cancel", role: .cancel) { }
            Button("Confirm deletion", role: .destructive) { journal.requestDeletion() }
        } message: { Text("Device authentication is required. Sulat will ask you to close and reopen before removing files, then authenticate again. No files are deleted by this first confirmation alone.") }
        .navigationTitle("Your data").navigationBarTitleDisplayMode(.inline)
    }
}

struct JournalExportSelectionView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.journalPalette) private var palette
    @State private var ids: Set<UUID> = []
    @State private var format: JournalAuthorization.Export.Format = .pdf
    @State private var attachments = false
    @State private var labels = false
    @State private var location = false
    @State private var coordinates = false
    @State private var confirm = false
    var body: some View {
        Form {
            Group {
            Section("Format and details") {
                Picker("Format", selection: $format) { ForEach(JournalAuthorization.Export.Format.allCases, id: \.self) { Text($0.rawValue == "text" ? "Plain text" : $0.rawValue.uppercased()).tag($0) } }
                Toggle("Include original attachments", isOn: $attachments)
                Toggle("Include labels", isOn: $labels)
                Toggle("Include saved place", isOn: $location)
                if location { Toggle("Include coordinates", isOn: $coordinates) }
                Text("Original files may contain location, EXIF and other metadata even when place and coordinates are off. Web links are printed as text; no web content is fetched.").font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            Section("Entries") {
                Button("Select live committed entries") { ids = Set(journal.entries.filter { !$0.draft && $0.deletedAt == nil }.map(\.id)) }
                Button("Clear selection") { ids = [] }
                ForEach(journal.entries.filter { $0.deletedAt == nil }.sorted { $0.eventDate > $1.eventDate }) { entry in
                    Toggle(isOn: selection(entry.id)) { VStack(alignment: .leading) { Text(entry.displayTitle); if entry.draft { Text("Draft").font(.caption) } } }
                }
            }
            if !journal.sealedEntries.isEmpty {
                Section("Protected entries") {
                    ForEach(journal.sealedEntries) { entry in Toggle("Protected entry", isOn: selection(entry.id)) }
                    Text("Each selected opaque row requires fresh protected-domain authorization. Deleted protected entries cannot be exported; open them separately to check their contents first.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button("Prepare readable export") { confirm = true }.disabled(ids.isEmpty).accessibilityIdentifier("prepareExport")
        }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color).navigationTitle("Export entries")
            .confirmationDialog("Create a readable copy?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Export selected entries") { journal.requestExport(.init(ids: ids, format: format, attachments: attachments, tags: labels, location: location, coordinates: location && coordinates, revision: journal.revision)) }
            } message: { Text("Anyone with the exported files may read them. Sulat cannot revoke recipient or provider copies.") }
    }
    private func selection(_ id: UUID) -> Binding<Bool> { Binding(get: { ids.contains(id) }, set: { if $0 { ids.insert(id) } else { ids.remove(id) } }) }
}

struct JournalOwnershipSheet: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.journalPalette) private var palette
    let presentation: JournalOwnershipPresentation
    let epoch: UInt64
    let importRequestID: UUID?
    @State private var backupCode = ""
    @State private var newCode = SecurityKeyring.newRecoveryCode()
    @State private var verifyCode = ""
    var body: some View {
        switch presentation {
        case .retainedJournals:
            NavigationStack {
                List {
            Group {
                    Text("Previous journals stay encrypted locally. Select a copy to validate and review a replacement restore; the current journal will also be retained. A damaged copy or missing old keys may require its original backup and recovery code.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                    if journal.retainedArchiveIDs.isEmpty { Text("No retained previous journals.") }
                    ForEach(Array(journal.retainedArchiveIDs.enumerated()), id: \.element) { index, id in Button("Previous journal \(index + 1)") { journal.selectRetainedJournal(id) } }
                }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color).navigationTitle("Previous journals").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { journal.cancelOwnership() } } }
            }.interactiveDismissDisabled()
        case .exportChoices:
            NavigationStack {
                Form {
            Group {
                    Text("The prepared copy contains only the authorized selection. Files and recipient copies cannot be recalled by Sulat.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                    if let url = journal.transferURL { Text(url.lastPathComponent).accessibilityIdentifier("preparedFilename") }
                    Button("Save a copy to Files") { journal.publishTransfer(as: .exportFile) }.accessibilityIdentifier("saveTransfer")
                    Button("Share a copy") { journal.publishTransfer(as: .shareFile) }
                    Button("Cancel") { journal.cancelOwnership() }
                }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color).navigationTitle("Prepared copy")
            }.interactiveDismissDisabled()
        case .shareFile:
            if let url = journal.transferURL { NativeJournalShare(url: url) { journal.finishFileTransfer($0, token: epoch) } }
        case .importBackup:
            NativeDocumentTransfer(mode: .openBackup) { journal.receivedBackup($0, token: epoch, requestID: importRequestID) }
        case .exportFile:
            if let url = journal.transferURL {
                NativeDocumentTransfer(mode: .export(url)) { journal.finishFileTransfer($0, token: epoch) }
            }
        case .restoreCredentials:
            NavigationStack {
                Form {
            Group {
                    if journal.retainedSelection == nil { Section("Backup recovery code") { SecureField("Backup recovery code", text: $backupCode).accessibilityIdentifier("backupRecoveryCode").textInputAutocapitalization(.never).autocorrectionDisabled() } }
                    Section("New recovery code") {
                        Text("Restore enrolls fresh keys and enables app lock. Save this new code separately; it is not the backup’s old code.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                        Text(newCode).font(.system(.body, design: .monospaced)).textSelection(.enabled).accessibilityIdentifier("restoreNewCode")
                        SecureField("Verify new recovery code", text: $verifyCode).accessibilityIdentifier("restoreVerifyCode").textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    Button("Validate backup") { let code = backupCode; backupCode = ""; verifyCode = ""; journal.validateBackup(code: code, newCode: newCode) }
                        .disabled((journal.retainedSelection == nil && backupCode.isEmpty) || verifyCode != newCode).accessibilityIdentifier("validateBackup")
                }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color).navigationTitle("Restore backup").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { journal.cancelOwnership() } } }
            }.interactiveDismissDisabled()
        case .restoreConfirmation:
            NavigationStack {
                Form {
            Group {
                    Text("Verified backup: \(journal.restoreEntryCount) entries, including any drafts, protected entries and tombstones. All required encrypted media and relationships have been checked.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                    Text("This replaces the active local journal without merging. The previous journal stays encrypted on this device with authenticated recovery access. Its old device keys are retired. Previous copies continue to consume storage. Personalization, reminders and maps require fresh consent.").font(.footnote).fixedSize(horizontal: false, vertical: true)
                    Button("Replace local journal", role: .destructive) { journal.confirmRestore() }.accessibilityIdentifier("confirmRestore")
                    Button("Cancel restore", role: .cancel) { journal.cancelOwnership() }
                }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color).navigationTitle("Confirm replacement")
            }.interactiveDismissDisabled()
        }
    }
}
