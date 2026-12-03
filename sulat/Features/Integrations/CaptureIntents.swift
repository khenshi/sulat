import AppIntents

struct WriteInSulatIntent: AppIntent {
    static let title: LocalizedStringResource = "Write in Sulat"
    static let description = IntentDescription("Open Sulat to write. Unlock the journal if required; nothing is saved until you add content.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *) static var supportedModes: IntentModes { .foreground(.immediate) }
    func perform() async throws -> some IntentResult {
        try await MainActor.run { try Task.checkCancellation(); CaptureInbox.shared.enqueue(.write) }
        return .result()
    }
}

enum CaptureEmotion: Int, AppEnum {
    case veryUnpleasant = 1, unpleasant, neutral, pleasant, veryPleasant
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Emotion"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .veryUnpleasant: "Very unpleasant", .unpleasant: "Unpleasant", .neutral: "Neutral",
        .pleasant: "Pleasant", .veryPleasant: "Very pleasant"
    ]
}
struct ChooseEmotionInSulatIntent: AppIntent {
    static let title: LocalizedStringResource = "Choose Emotion in Sulat"
    static let description = IntentDescription("Open Sulat to choose an emotion and confirm saving it. This shortcut does not save in the background.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *) static var supportedModes: IntentModes { .foreground(.immediate) }
    @Parameter(title: "Emotion") var emotion: CaptureEmotion?
    func perform() async throws -> some IntentResult {
        let level = emotion?.rawValue
        try await MainActor.run { try Task.checkCancellation(); CaptureInbox.shared.enqueue(.emotion(level)) }
        return .result()
    }
}
struct SulatAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WriteInSulatIntent(), phrases: ["Write in \(.applicationName)"], shortTitle: "Write", systemImageName: "square.and.pencil")
        AppShortcut(intent: ChooseEmotionInSulatIntent(), phrases: ["Choose an emotion in \(.applicationName)"], shortTitle: "Choose Emotion", systemImageName: "face.smiling")
    }
}
