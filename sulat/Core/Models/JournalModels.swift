import Foundation
import SwiftData

struct JournalEntry: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var title = ""
    var body = ""
    var eventDate = Date()
    var timeZoneID = TimeZone.current.identifier
    var createdAt = Date()
    var modifiedAt = Date()
    var categoryID: UUID?
    var tagIDs: Set<UUID> = []
    var location: EntryLocation?
    var milestoneFlag: Bool?
    var milestone: Bool { get { milestoneFlag ?? false } set { milestoneFlag = newValue } }
    var favorite = false
    var draft = true
    var deletedAt: Date?
    var attachmentItems: [JournalAttachment]?
    var attachments: [JournalAttachment] {
        get { attachmentItems ?? [] }
        set { attachmentItems = newValue }
    }
    var activeAttachments: [JournalAttachment] { attachments.filter { $0.deletedAt == nil } }
    var guided: GuidedSnapshot?
    var authoredText: String { ([title, body] + (guided?.prompts.map(\.response) ?? [])).joined(separator: "\n") }
    var isEmpty: Bool { authoredText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var day: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID) ?? .gmt
        return calendar.startOfDay(for: eventDate)
    }
    var dayKey: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID) ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: eventDate)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    var displayTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled entry" : title }
}

struct JournalLabel: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var isTag: Bool
}

struct JournalCatalog: Codable, Equatable, Sendable {
    // One encrypted canonical catalog. Labels and links never become plaintext indexes.
    static let id = UUID(uuidString: "A1B7E553-58B7-47EA-AEEB-C304B53462EA")!
    var labels: [JournalLabel] = []
}

enum JournalDocument: Codable, Equatable, Sendable {
    case entry(JournalEntry)
    case sealed(SealedJournalEntry)
    case catalog(JournalCatalog)
    case mood(MoodCheckIn)
    case vocabulary(MoodVocabulary)
    case template(JournalTemplate)
    case reflection(ReflectionState)
    var kind: String {
        switch self { case .sealed: "sealed"; case .entry: "entry"; case .catalog: "catalog"; case .mood: "mood"; case .vocabulary: "vocabulary"; case .template: "template"; case .reflection: "reflection" }
    }
    var id: UUID {
        switch self {
        case .sealed(let value): value.id
        case .entry(let value): value.id
        case .catalog: JournalCatalog.id
        case .mood(let value): value.id
        case .vocabulary: MoodVocabulary.id
        case .template(let value): value.id
        case .reflection: ReflectionState.id
        }
    }
}

enum JournalSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [Envelope.self] }
    @Model final class Envelope {
        var id: UUID
        var keyID: UUID
        var encrypted: Data
        init(id: UUID, keyID: UUID, encrypted: Data) {
            self.id = id; self.keyID = keyID; self.encrypted = encrypted
        }
    }
}

enum JournalMigrations: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [JournalSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
