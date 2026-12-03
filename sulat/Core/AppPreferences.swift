import Observation
import SwiftUI

@MainActor @Observable
final class AppPreferences {
    private let defaults: UserDefaults
    var showReflections: Bool { didSet { defaults.set(showReflections, forKey: "showReflections") } }
    var reflectionCleanupPending: Bool { didSet { defaults.set(reflectionCleanupPending, forKey: "reflectionCleanupPending") } }
    var personalizeReflections: Bool {
        didSet {
            defaults.set(personalizeReflections, forKey: "personalizeReflections")
            if !personalizeReflections { reflectionCleanupPending = true }
        }
    }
    private(set) var reminderProblem: String?
    private(set) var reminders: ReminderPreferences
    func setReminders(_ value: ReminderPreferences) throws {
        try value.validate()
        let bytes = try JSONEncoder().encode(value)
        defaults.set(bytes, forKey: "reminderPreferences")
        reminders = value; reminderProblem = nil
    }
    func resetReminders() {
        let value = ReminderPreferences()
        do { try setReminders(value) } catch { reminderProblem = "Reminder settings could not be saved." }
    }
    var showStreaks: Bool { didSet { defaults.set(showStreaks, forKey: "showStreaks") } }
    var allowMaps: Bool { didSet { defaults.set(allowMaps, forKey: "allowMaps") } }
    var theme: JournalTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    var appearance: AppAppearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var completedOnboarding: Bool { didSet { defaults.set(completedOnboarding, forKey: "completedOnboarding") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        showReflections = defaults.object(forKey: "showReflections") == nil ? true : defaults.bool(forKey: "showReflections")
        reflectionCleanupPending = defaults.bool(forKey: "reflectionCleanupPending")
        personalizeReflections = defaults.bool(forKey: "personalizeReflections")
        if let bytes = defaults.data(forKey: "reminderPreferences") {
            do { let value = try JSONDecoder().decode(ReminderPreferences.self, from: bytes); try value.validate(); reminders = value }
            catch { reminders = ReminderPreferences(); reminderProblem = "Saved reminder settings are unsupported or invalid. Reminders are off; reset their settings to continue." }
        } else { reminders = ReminderPreferences() }
        showStreaks = defaults.bool(forKey: "showStreaks")
        allowMaps = defaults.bool(forKey: "allowMaps")
        theme = JournalTheme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .warmPaper
        appearance = AppAppearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        completedOnboarding = defaults.bool(forKey: "completedOnboarding")
    }

    func applyPrivacyReset(_ reset: JournalPrivacyReset) {
        if let id = reset.personalization, defaults.string(forKey: "securityPersonalizationReset") != id.uuidString {
            personalizeReflections = false; reflectionCleanupPending = true
            defaults.set(id.uuidString, forKey: "securityPersonalizationReset")
        }
        if let id = reset.ownership, defaults.string(forKey: "securityOwnershipReset") != id.uuidString {
            allowMaps = false; resetReminders()
            defaults.set(id.uuidString, forKey: "securityOwnershipReset")
        }
    }
    func resetAppearance() {
        theme = .warmPaper
        appearance = .system
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
