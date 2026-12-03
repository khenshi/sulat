import CryptoKit
import Foundation
import SwiftData

@MainActor
final class JournalRepository {
    enum Failure: Error { case duplicateIdentity, invalidDocument, emptyEntry, missingRecord }
    let container: ModelContainer
    private let keyID: UUID
    private let key: SymmetricKey
    init(url: URL, keyID: UUID, key: SymmetricKey, allowsSave: Bool = true) throws {
        container = try LocalStore.open(schema: Schema(versionedSchema: JournalSchemaV1.self),
                                        migrationPlan: JournalMigrations.self, at: url, allowsSave: allowsSave)
        self.keyID = keyID; self.key = key
    }
    private struct Row: Sendable { let id: UUID; let keyID: UUID; let encrypted: Data }
    private func rows() throws -> [Row] {
        // A failed SwiftData save can leave registered values stale even after rollback.
        let context = ModelContext(container); context.autosaveEnabled = false
        var result: [Row] = []
        var offset = 0
        while true {
            var request = FetchDescriptor<JournalSchemaV1.Envelope>(sortBy: [SortDescriptor(\.id)])
            request.fetchLimit = 100; request.fetchOffset = offset
            let batch = try context.fetch(request)
            result += batch.map { Row(id: $0.id, keyID: $0.keyID, encrypted: $0.encrypted) }
            if batch.count < 100 { break }
            offset += batch.count
        }
        return result
    }
    /// Binds a staged generation to its complete encrypted row set, including deletions/substitutions.
    func encryptedSnapshotDigest() throws -> Data {
        try Self.digest(rows())
    }
    func loadEncryptedSnapshotDigest() async throws -> Data {
        let snapshots = try rows()
        return try await JournalBackground.run { try Self.digest(snapshots) }
    }
    nonisolated private static func digest(_ rows: [Row]) throws -> Data {
        var hash = SHA256()
        hash.update(data: Data("sulat.encrypted-snapshot/1/".utf8))
        for row in rows {
            try Task.checkCancellation()
            hash.update(data: Data((row.id.uuidString + row.keyID.uuidString).utf8))
            var size = UInt64(row.encrypted.count).bigEndian
            hash.update(data: withUnsafeBytes(of: &size) { Data($0) })
            hash.update(data: row.encrypted)
        }
        return Data(hash.finalize())
    }
    func documents() throws -> [JournalDocument] { try Self.decode(rows(), keyID: keyID, key: key) }
    func loadDocuments() async throws -> [JournalDocument] {
        let snapshots = try rows(), id = keyID, material = key
        return try await JournalBackground.run {
            try Self.decode(snapshots, keyID: id, key: material)
        }
    }
    nonisolated private static func decode(_ rows: [Row], keyID: UUID, key: SymmetricKey) throws -> [JournalDocument] {
        var result: [JournalDocument] = []
        var ids: Set<UUID> = []
        for row in rows {
            try Task.checkCancellation()
            guard ids.insert(row.id).inserted else { throw Failure.duplicateIdentity }
            guard row.keyID == keyID else { throw JournalCipher.Failure.identityMismatch }
            let envelope = try JSONDecoder().decode(EncryptedJournalPayload.self, from: row.encrypted)
            let bytes = try JournalCipher.open(envelope, entryID: row.id, keyID: keyID, key: key)
            let document = try JSONDecoder().decode(JournalDocument.self, from: bytes)
            guard document.id == row.id else { throw Failure.invalidDocument }
            switch document {
            case .entry, .sealed, .mood, .template:
                guard row.id != JournalCatalog.id, row.id != MoodVocabulary.id, row.id != ReflectionState.id,
                      !JournalTemplate.builtIns.contains(where: { $0.id == row.id }) else { throw Failure.invalidDocument }
            case .catalog, .vocabulary, .reflection: break
            }
            result.append(document)
        }
        return result
    }
    func save(_ entry: JournalEntry) throws {
        guard entry.id != JournalCatalog.id, TimeZone(identifier: entry.timeZoneID) != nil,
              entry.eventDate.timeIntervalSince1970.isFinite else { throw Failure.invalidDocument }
        guard entry.draft || entry.deletedAt != nil || !entry.isEmpty || !entry.activeAttachments.isEmpty else { throw Failure.emptyEntry }
        try saveDocuments([.entry(entry)])
    }
    func saveCatalog(_ catalog: JournalCatalog, updating entries: [JournalEntry]) throws {
        try saveDocuments([.catalog(catalog)] + entries.map(JournalDocument.entry))
    }
    func saveDocuments(_ values: [JournalDocument]) throws {
        guard Set(values.map(\.id)).count == values.count else { throw Failure.duplicateIdentity }
        for value in values {
            switch value {
            case .entry, .sealed, .mood, .template:
                guard value.id != JournalCatalog.id, value.id != MoodVocabulary.id, value.id != ReflectionState.id,
                      !JournalTemplate.builtIns.contains(where: { $0.id == value.id }) else { throw Failure.invalidDocument }
            case .catalog, .vocabulary, .reflection: break
            }
        }
        try transaction(values.map { ($0, $0.id) })
    }
    private func transaction(_ values: [(JournalDocument, UUID)]) throws {
        let context = ModelContext(container); context.autosaveEnabled = false
        do {
            for (document, id) in values {
                let encoded = try JSONEncoder().encode(document)
                let cipher = try JournalCipher.seal(encoded, entryID: id, keyID: keyID, key: key)
                let data = try JSONEncoder().encode(cipher)
                let request = FetchDescriptor<JournalSchemaV1.Envelope>(predicate: #Predicate { $0.id == id })
                let existing = try context.fetch(request)
                guard existing.count <= 1 else { throw Failure.duplicateIdentity }
                if let row = existing.first {
                    guard row.keyID == keyID else { throw JournalCipher.Failure.identityMismatch }
                    let prior = try JSONDecoder().decode(EncryptedJournalPayload.self, from: row.encrypted)
                    let oldBytes = try JournalCipher.open(prior, entryID: id, keyID: keyID, key: key)
                    guard try JSONDecoder().decode(JournalDocument.self, from: oldBytes).kind == document.kind else { throw Failure.invalidDocument }
                    row.encrypted = data
                }
                else { context.insert(JournalSchemaV1.Envelope(id: id, keyID: keyID, encrypted: data)) }
            }
            try context.save()
        } catch { context.rollback(); throw error }
    }
}
