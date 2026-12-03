import SwiftUI

struct JournalGateView: View {
    @Environment(JournalSession.self) private var journal
    @State private var code = ""
    @State private var restart = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(journal.status == .enrollment ? "Keep your words safe." : "Your encrypted journal")
                    .font(.title).fontWeight(.semibold)
                if let problem = journal.problem { Text(problem).accessibilityIdentifier("libraryProblem") }
                switch journal.status {
                case .loading:
                    ProgressView(journal.securityOperationActive ? "Updating encrypted storage" : "Opening library")
                    if journal.securityOperationActive {
                        Text("Keep this screen active while the encrypted operation finishes.").font(.footnote)
                        Button("Keep working") { journal.noteInteraction() }
                        Button("Cancel security change") { journal.lock() }
                    }
                case .locked:
                    Text("Your journal is locked. Authenticate on your device to continue.")
                    Button("Unlock journal") { journal.unlock() }.buttonStyle(.borderedProminent).accessibilityIdentifier("unlockJournal").disabled(journal.securityOperationActive)
                    Button("Use recovery code") { journal.requestRecovery() }
                case .pending:
                    Text("An encrypted security change is unfinished. Authenticate to verify the replacement and finish key retirement. Existing files are preserved.")
                    Button("Finish security change") { journal.resumeSecurityChange() }.buttonStyle(.borderedProminent).accessibilityIdentifier("resumeSecurity")
                    Button("Use recovery code") { journal.requestRecovery() }
                case .deletion:
                    Text("A local deletion was explicitly confirmed. Files are removed only after a fresh app launch and device authentication. This covers all retained local journals, but cannot remove exported copies or device backups.")
                    if journal.canFinishDeletion { Button("Finish confirmed deletion", role: .destructive) { journal.finishDeletion() }.disabled(journal.securityOperationActive) }
                    else { Text("Close Sulat and reopen it to finish deletion safely.") }
                    Button("Cancel pending deletion") { journal.cancelDeletion() }.disabled(journal.securityOperationActive)
                case .enrollment:
                    Text("Entries are encrypted on this device. Encrypted files may be included in your iPhone backups. iCloud sync is off.")
                    Text("You’ll keep a separate recovery code. Recovery needs both this code and the backed-up encrypted library. Losing both device access and the code can make your entries unrecoverable.")
                    Button("Set up encrypted journal") { journal.enroll() }.buttonStyle(.borderedProminent)
                case .verification, .recovery:
                    if journal.recoveryDeferred {
                        Text("Recovery was not set up for this journal. A recovery code cannot be created without its device key. Your encrypted files have been preserved. You can retry device access or restore a separate backup in Your data.")
                        Button("Retry device access") { Task { await journal.start() } }
                    } else {
                        if let recovery = journal.recoveryCode {
                            Text("Save this recovery code somewhere safe, separately from your phone backup. It will not be shown again.")
                            Text(recovery).font(.system(.body, design: .monospaced)).textSelection(.enabled).accessibilityIdentifier("generatedRecoveryCode")
                        }
                        Text("Enter your saved recovery code to verify it. If setup was interrupted, use the code from that setup. A code alone cannot restore missing journal files.")
                        SecureField("Recovery code", text: $code).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder).accessibilityIdentifier("recoveryCode")
                        if journal.status == .verification && journal.recoveryCode == nil {
                            Button("Restart incomplete setup") { restart = true }
                        }
                        Button("Verify and open journal") { let submitted = code; code = ""; Task { await journal.recover(submitted) } }.buttonStyle(.borderedProminent)
                    }
                case .failed:
                    Button("Retry opening library") { Task { await journal.start() } }
                    Button("Use recovery code") { journal.requestRecovery() }
                case .ready: EmptyView()
                }
                if !journal.securityOperationActive { NavigationLink("Your data") { JournalDataSettingsView() } }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog("Restart incomplete setup?", isPresented: $restart, titleVisibility: .visible) {
            Button("Restart setup") { journal.restartSetup() }
        } message: {
            Text("This works only before any journal library is created. The previous recovery wrapper is retained; no journal entries are deleted.")
        }
    }
}
