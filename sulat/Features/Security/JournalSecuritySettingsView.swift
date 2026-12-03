import SwiftUI

struct JournalSecuritySettingsView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.journalPalette) private var palette
    @State private var policy = JournalSecurityPolicy()
    @State private var existingCode = ""
    @State private var proposedCode = ""
    @State private var confirmation = ""
    private var biometricChange: Bool { journal.securityPolicy.map { $0.biometrics != policy.biometrics } ?? false }
    var body: some View {
        Form {
            Section("Journal access") {
                Toggle("Require authentication to open Sulat", isOn: $policy.appLock).accessibilityIdentifier("appLockToggle")
                Toggle("Use Face ID or Touch ID", isOn: $policy.biometrics).accessibilityIdentifier("biometricsToggle")
                Picker("Auto-lock after inactivity", selection: $policy.idleSeconds) {
                    Text("1 minute").tag(60); Text("5 minutes").tag(300)
                }
                Text("Protected entries always need separate authentication. Sulat uses your device passcode; it never asks you to enter that passcode in the app.").font(.footnote)
                if journal.securityPolicy == nil && !journal.recoveryDeferred {
                    SecureField("Existing recovery code", text: $existingCode).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("securityRecoveryCode")
                    Text("Verify the recovery code you saved when you created this journal. Keep it separate from your phone backup.").font(.footnote)
                    Button("Enable journal security") {
                        let code = existingCode; existingCode = ""; journal.configureSecurity(code: code, policy: policy)
                    }.disabled(existingCode.isEmpty).accessibilityIdentifier("enableJournalSecurity")
                } else if journal.securityPolicy != nil {
                    Button("Apply access settings") { journal.configureSecurity(code: "", policy: policy) }
                        .disabled(biometricChange || policy == journal.securityPolicy).accessibilityIdentifier("applyAccessSettings")
                    if biometricChange { Text("Changing biometrics also creates a new recovery code. Prepare and verify it below; keep the current code until the change finishes.").font(.footnote) }
                }
            }.listRowBackground(palette.surface.color)
            Section(journal.recoveryDeferred ? "Secure your recovery" : "Recovery code") {
                    if journal.recoveryDeferred {
                        Text("Your journal is already encrypted. Prepare and verify a recovery code below to enable these access settings and portable backups. Until then, losing access to this device key can make your journal unrecoverable.")
                            .font(.footnote).accessibilityIdentifier("recoveryDeferredNotice")
                    }
                    if journal.securityPolicy != nil { Button("Recover with an existing code") { journal.requestRecovery() } }
                    Text("You can create a replacement recovery code after device authentication, even if you lost the old code. Older backups still need their older codes.").font(.footnote)
                    Button("Prepare new recovery code") { proposedCode = SecurityKeyring.newRecoveryCode(); confirmation = "" }.accessibilityIdentifier("prepareSecurityRecoveryCode")
                    if !proposedCode.isEmpty {
                        Text("Save this code separately before continuing. It becomes your current code only after the change completes.").font(.footnote)
                        Text(proposedCode).font(.system(.body, design: .monospaced)).textSelection(.enabled).accessibilityIdentifier("proposedRecoveryCode")
                        SecureField("Verify new recovery code", text: $confirmation).accessibilityIdentifier("verifySecurityRecoveryCode").textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button(journal.securityPolicy == nil ? "Enable security with new recovery code" : "Rotate recovery and apply settings") {
                            let code = proposedCode; proposedCode = ""; confirmation = ""
                            journal.rotateRecovery(newCode: code, policy: policy)
                        }.disabled(confirmation.trimmingCharacters(in: .whitespacesAndNewlines) != proposedCode).accessibilityIdentifier("rotateRecovery")
                        Button("Cancel new code") { proposedCode = ""; confirmation = "" }
                    }
                }.listRowBackground(palette.surface.color)
            if journal.securityPolicy?.appLock == true {
                Section { Button("Lock now") { journal.lock() }.accessibilityIdentifier("lockNow") }.listRowBackground(palette.surface.color)
            }
            Section {
                Text("Security changes need extra storage. Prior encrypted generations are retained; old backups and copies cannot be recalled. Existing files are preserved if a change cannot finish.").font(.footnote)
                Text("iCloud synchronization is off.").font(.footnote)
            }.listRowBackground(palette.surface.color)
        }.scrollContentBackground(.hidden).background(palette.background.color)
            .navigationTitle("Security & recovery").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
            .onAppear { policy = journal.securityPolicy ?? JournalSecurityPolicy() }
            .onDisappear { existingCode = ""; confirmation = ""; proposedCode = "" }
    }
}

struct ProtectedEntryEditorView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false
    var body: some View {
        Group {
            if let entry = journal.entries.first, entry.deletedAt != nil {
                Form {
                    Text("This protected entry is deleted. It remains encrypted and recoverable.")
                    Button("Restore protected entry") { do { try journal.restoreProtectedEntry(entry) } catch { failed = true } }
                    Button("Close") { dismiss() }
                }.navigationTitle("Protected entry")
            } else if let entry = journal.entries.first { JournalEditorView(entry: entry) }
            else { ProgressView("Closing protected entry") }
        }.modifier(JournalPrivacyCover(locked: journal.status != .ready))
            .alert("The entry could not be restored", isPresented: $failed) { Button("OK") {} }
    }
}
