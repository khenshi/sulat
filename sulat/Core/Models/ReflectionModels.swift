import Foundation

struct MoodCheckIn: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var eventDate = Date()
    var timeZoneID = TimeZone.current.identifier
    var createdAt = Date()
    var modifiedAt = Date()
    var level: Int
    var emotionIDs: Set<String> = []
    var activityIDs: Set<String> = []
    var note = ""
    var entryID: UUID?
    var pendingEntryID: UUID?
    var draft = false
    var deletedAt: Date?
    static let emojis = ["😞", "🙁", "😐", "🙂", "😄"]
    static let levels = ["Very unpleasant", "Unpleasant", "Neutral", "Pleasant", "Very pleasant"]
}
struct MoodLabel: Codable, Identifiable, Equatable, Sendable {
    var id = UUID().uuidString
    var name: String
    var activity: Bool
}
struct MoodVocabulary: Codable, Equatable, Sendable {
    static let id = UUID(uuidString: "E856248C-81E7-4611-965E-2157450C36E5")!
    var labels: [MoodLabel] = []
    static let builtIns: [MoodLabel] = [
        MoodLabel(id: "emotion.calm", name: "Calm", activity: false),
        MoodLabel(id: "emotion.joy", name: "Joyful", activity: false),
        MoodLabel(id: "emotion.sad", name: "Sad", activity: false),
        MoodLabel(id: "emotion.anxious", name: "Anxious", activity: false),
        MoodLabel(id: "emotion.grateful", name: "Grateful", activity: false),
        MoodLabel(id: "activity.rest", name: "Rest", activity: true),
        MoodLabel(id: "activity.work", name: "Work", activity: true),
        MoodLabel(id: "activity.movement", name: "Movement", activity: true),
        MoodLabel(id: "activity.connection", name: "Connection", activity: true)
    ]
}
struct GuidedPrompt: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var text: String
    var response = ""
}
struct GuidedSnapshot: Codable, Equatable, Sendable {
    let sourceID: UUID
    let revision: Int
    let name: String
    var prompts: [GuidedPrompt]
}
struct JournalTemplate: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var prompts: [GuidedPrompt]
    var revision = 1
    var createdAt = Date()
    var modifiedAt = Date()
    var deletedAt: Date?
    func entry() -> JournalEntry {
        var entry = JournalEntry()
        entry.guided = GuidedSnapshot(sourceID: id, revision: revision, name: name,
                                     prompts: prompts.map { GuidedPrompt(id: $0.id, text: $0.text) })
        return entry
    }
    static let builtIns: [JournalTemplate] = {
        let definitions = [
            ("Daily", ["What stayed with you today?", "What would you like to carry into tomorrow?"]),
            ("Gratitude", ["What small thing did you appreciate?", "Why did it matter to you?"]),
            ("Growth", ["What did you learn about yourself?", "What would you like to try next?"]),
            ("Weekly", ["Which moments shaped your week?", "What needs space next week?"]),
            ("Morning", ["How are you arriving in this day?", "What intention would feel helpful?"]),
            ("Evening", ["What would you like to set down tonight?", "What would you like to remember?"]),
            ("Travel", ["What did you notice in this place?", "Which moment would you like to keep?"])
        ]
        return definitions.enumerated().map { index, definition in
            let id = UUID(uuidString: String(format: "DCBC793D-972E-407D-BA43-%012d", index + 1))!
            let prompts = definition.1.enumerated().map { offset, text in
                GuidedPrompt(id: UUID(uuidString: String(format: "6B2560D6-4177-4AEC-A638-%012d", (index + 1) * 10 + offset))!, text: text)
            }
            var template = JournalTemplate(id: id, name: definition.0, prompts: prompts)
            template.createdAt = Date(timeIntervalSince1970: 0); template.modifiedAt = template.createdAt
            return template
        }
    }()
}

enum JournalLibrary {
    enum Failure: Error { case invalidData, conflictingLink }
    static func validate(_ documents: [JournalDocument]) throws {
        guard Set(documents.map(\.id)).count == documents.count else { throw Failure.invalidData }
        let entries = Dictionary(uniqueKeysWithValues: documents.compactMap { if case .entry(let e) = $0 { return (e.id, e) }; return nil })
        let custom = documents.compactMap { if case .vocabulary(let v) = $0 { return v.labels }; return nil }.flatMap { $0 }
        let labels = MoodVocabulary.builtIns + custom
        guard Set(labels.map(\.id)).count == labels.count, labels.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { throw Failure.invalidData }
        let emotions = Set(labels.filter { !$0.activity }.map(\.id)), activities = Set(labels.filter(\.activity).map(\.id))
        let emotionEntryIDs = Set(documents.compactMap { document -> UUID? in
            guard case .mood(let mood) = document, mood.deletedAt == nil, (1...5).contains(mood.level) else { return nil }
            return mood.entryID ?? mood.pendingEntryID
        })
        var attachmentIDs: Set<UUID> = []
        var objectIDs: Set<UUID> = []
        var linked: Set<UUID> = []
        for document in documents {
            switch document {
            case .entry, .sealed, .mood, .template:
                guard document.id != JournalCatalog.id, document.id != MoodVocabulary.id, document.id != ReflectionState.id,
                      !JournalTemplate.builtIns.contains(where: { $0.id == document.id }) else { throw Failure.invalidData }
            case .catalog, .vocabulary, .reflection: break
            }
            switch document {
            case .sealed(let value): try value.validate()
            case .entry(let entry):
                try entry.location?.validate()
                guard entry.activeAttachments.count <= JournalAttachment.maximumCount, Set(entry.attachments.map(\.id)).count == entry.attachments.count else { throw Failure.invalidData }
                for attachment in entry.attachments {
                    try attachment.validate()
                    guard attachmentIDs.insert(attachment.id).inserted else { throw Failure.invalidData }
                    for object in [attachment.objectID, attachment.thumbnail?.id].compactMap({ $0 }) {
                        guard objectIDs.insert(object).inserted else { throw Failure.invalidData }
                    }
                }
                guard TimeZone(identifier: entry.timeZoneID) != nil, entry.eventDate.timeIntervalSince1970.isFinite,
                      entry.draft || entry.deletedAt != nil || !entry.isEmpty || emotionEntryIDs.contains(entry.id) || !entry.activeAttachments.isEmpty else { throw Failure.invalidData }
                if let guided = entry.guided { try validatePrompts(guided.prompts, name: guided.name) }
            case .mood(let mood):
                guard (1...5).contains(mood.level), TimeZone(identifier: mood.timeZoneID) != nil,
                      mood.eventDate.timeIntervalSince1970.isFinite else { throw Failure.invalidData }
                if mood.deletedAt != nil { continue }
                guard mood.emotionIDs.isSubset(of: emotions), mood.activityIDs.isSubset(of: activities) else { throw Failure.invalidData }
                guard !mood.draft || mood.entryID != nil else { throw Failure.invalidData }
                guard mood.entryID == nil || mood.pendingEntryID == nil else { throw Failure.conflictingLink }
                if let id = mood.entryID ?? mood.pendingEntryID {
                    guard let entry = entries[id], entry.deletedAt == nil, linked.insert(id).inserted else { throw Failure.conflictingLink }
                    if mood.pendingEntryID != nil { guard entry.draft && !mood.draft else { throw Failure.conflictingLink } }
                    else { guard entry.draft == mood.draft else { throw Failure.conflictingLink } }
                }
            case .template(let template): try validatePrompts(template.prompts, name: template.name)
            case .reflection(let state): try state.validate()
            case .catalog, .vocabulary: break
            }
        }
    }
    static func validatePrompts(_ prompts: [GuidedPrompt], name: String) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !prompts.isEmpty,
              Set(prompts.map(\.id)).count == prompts.count,
              prompts.allSatisfy({ !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { throw Failure.invalidData }
    }
}
