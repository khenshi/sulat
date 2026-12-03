import SwiftUI

struct OnboardingView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    @State private var step = 0
    private let symbols = ["book.closed", "heart.text.clipboard", "lock.shield"]
    private let titles = ["Welcome to Sulat", "Make room for yourself", "Private from your first word"]
    private let messages = [
        "A journal that doesn’t just remember your story, but helps you understand it.",
        "Capture a feeling, write freely or begin with a gentle prompt. Your emotions and words belong to the same journal.",
        "Your journal is encrypted automatically on this device. You can start writing without copying a recovery code."
    ]
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("SULAT").font(.caption).tracking(3).foregroundStyle(palette.secondary.color)
                    Image(systemName: symbols[step]).font(.system(size: 72, weight: .ultraLight))
                        .foregroundStyle(palette.primary.color).padding(.vertical, 24).accessibilityHidden(true)
                    Text(titles[step]).font(.largeTitle).bold().accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("onboardingTitle")
                    Text(messages[step]).font(.title3).fixedSize(horizontal: false, vertical: true)
                    if step == 1 {
                        Text("Daily Reflections and reminders are there when you want them. You choose what to turn on.")
                            .foregroundStyle(palette.secondary.color)
                    }
                    if step == 2 {
                        Label("Secure recovery when you’re ready", systemImage: "key")
                            .font(.headline)
                        Text("Set up a recovery code in Settings → Security & recovery before creating a portable backup or export. You can also enable device passcode or Face ID protection there.")
                        Text("Until recovery is set up, losing access to this device key can make your entries unrecoverable—even if you have an iPhone backup. Sulat cannot recover missing journal keys for you.")
                            .foregroundStyle(palette.secondary.color).accessibilityIdentifier("onboardingRecoveryWarning")
                        Text("Your journal stays local. iCloud sync is off.").font(.footnote)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
            VStack(spacing: 12) {
                Text("\(step + 1) of 3").font(.caption).foregroundStyle(palette.secondary.color)
                    .accessibilityLabel("Welcome screen \(step + 1) of 3")
                if step == 2 {
                    Text("Without recovery, losing this device key can mean losing your journal.")
                        .font(.footnote).foregroundStyle(palette.text.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("onboardingLossReminder")
                }
                if step < 2 {
                    Button("Continue") { step += 1 }
                        .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true))
                        .accessibilityIdentifier("onboardingNext")
                } else {
                    Button("Start journaling") { preferences.completedOnboarding = true }
                        .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true))
                        .accessibilityIdentifier("completeOnboarding")
                }
                if step > 0 {
                    Button("Back") { step -= 1 }.frame(minHeight: 44).foregroundStyle(palette.primary.color)
                        .accessibilityIdentifier("onboardingBack")
                }
            }.padding(24).background(palette.background.color)
        }.background(palette.background.color)
    }
}
