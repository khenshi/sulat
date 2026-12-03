import Foundation

/// Construct from the complete authenticated logical snapshot, never a visible/filtered entry list.
struct AttachmentOwnership: Sendable {
    private let owners: [UUID: UUID]
    let unresolvedProtectedEntries: Set<UUID>
    var isComplete: Bool { unresolvedProtectedEntries.isEmpty }
    func owner(of objectID: UUID) -> UUID? { owners[objectID] }

    static func ordinaryLibrary(documents: [JournalDocument]) throws -> Self {
        try build(documents: documents, unresolved: [])
    }
    static func incompleteLibrary(ordinaryDocuments: [JournalDocument], unresolvedProtectedEntries: Set<UUID>) throws -> Self {
        guard !unresolvedProtectedEntries.isEmpty,
              unresolvedProtectedEntries.isDisjoint(with: Set(ordinaryDocuments.map(\.id))) else { throw AttachmentStore.Failure.invalid }
        return try build(documents: ordinaryDocuments, unresolved: unresolvedProtectedEntries)
    }
    private static func build(documents: [JournalDocument], unresolved: Set<UUID>) throws -> Self {
        try JournalLibrary.validate(documents)
        var owners: [UUID: UUID] = [:]
        for document in documents {
            let entry: JournalEntry
            switch document {
            case .entry(let value): entry = value
            case .sealed: throw AttachmentStore.Failure.unavailable
            case .catalog, .mood, .vocabulary, .template, .reflection: continue
            }
            // Tombstoned entries and removed attachments retain ownership; only an explicit purge can release it.
            for attachment in entry.attachments {
                for id in [attachment.objectID, attachment.thumbnail?.id].compactMap({ $0 }) {
                    guard owners.updateValue(entry.id, forKey: id) == nil else { throw AttachmentStore.Failure.invalid }
                }
            }
        }
        return Self(owners: owners, unresolvedProtectedEntries: unresolved)
    }
}
