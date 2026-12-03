    //
//  ContentView.swift
//  sulat
//
//  Created by Khenyshi Hinlog on 11/28/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        Group {
            if preferences.completedOnboarding {
                if journal.requiresPrivacyGate { NavigationStack { JournalGateView().navigationTitle("Sulat") } }
                else { AppTabs(epoch: journal.accessEpoch).id(journal.accessEpoch) }
            } else {
                OnboardingView()
            }
        }
        .sheet(item: Binding(get: { journal.ownershipPresentation }, set: { if $0 == nil { journal.ownershipPresentation = nil } }), onDismiss: { journal.ownershipSheetDidDismiss() }) { presentation in
            JournalOwnershipSheet(presentation: presentation, epoch: journal.accessEpoch, importRequestID: journal.importRequestID)
                .environment(journal)
                .onAppear { journal.ownershipSheetDidAppear() }
        }
        .modifier(JournalAppearance(theme: preferences.theme))
        .preferredColorScheme(preferences.appearance.colorScheme)
        .alert("Journal security", isPresented: Binding(get: { journal.securityNotice != nil }, set: { if !$0 { journal.securityNotice = nil } })) {
            Button("OK") { journal.securityNotice = nil }
        } message: { Text(journal.securityNotice ?? "") }
    }
}

#if DEBUG
#Preview {
    let journal = JournalSession(directory: URL.temporaryDirectory.appendingPathComponent("SulatPreview"), service: "khenshi.sulat.preview")
    ContentView().environment(AppPreferences(defaults: UserDefaults(suiteName: "SulatPreview")!))
        .environment(journal).environment(ReminderCoordinator(adapter: TestReminderAdapter())).task { await journal.start() }
}
#endif
