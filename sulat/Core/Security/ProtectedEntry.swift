import CryptoKit
import Foundation

/// Private relationships and label definitions stay with the entry, never in an ordinary search/analytics index.
struct ProtectedEntryValue: Codable, Sendable {
    var entry: JournalEntry
    var moods: [MoodCheckIn]
    var labels: [JournalLabel]
    var vocabulary: [MoodLabel]
    func validate() throws {
        guard Set(labels.map(\.id)).count == labels.count,
              labels.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              moods.allSatisfy({ $0.entryID == entry.id || $0.pendingEntryID == entry.id }) else { throw JournalLibrary.Failure.invalidData }
        try JournalLibrary.validate([.entry(entry), .catalog(JournalCatalog(labels: labels)), .vocabulary(MoodVocabulary(labels: vocabulary))] + moods.map(JournalDocument.mood))
    }
}

struct SealedJournalEntry: Codable, Equatable, Sendable, Identifiable {
    let version: Int
    let id: UUID
    let libraryID: UUID
    /// Content generation is independent of ordinary storage generations, which may rotate without opening this entry.
    let contentGenerationID: UUID
    let protectedKeyID: UUID
    let contentKeyID: UUID
    let wrappedContentKey: Data
    let payload: EncryptedJournalPayload

    static func seal(_ value: ProtectedEntryValue, libraryID: UUID, protectedKeyID: UUID, protectedKey: Data) throws -> Self {
        try value.validate()
        let key = SecurityKeyring.Material.random(), keyID = UUID(), generation = UUID()
        let aad = Self.keyAAD(library: libraryID, generation: generation, entry: value.entry.id, root: protectedKeyID, content: keyID)
        return try Self(version: 1, id: value.entry.id, libraryID: libraryID, contentGenerationID: generation,
                        protectedKeyID: protectedKeyID, contentKeyID: keyID,
                        wrappedContentKey: SecurityKeyring.seal(key, key: protectedKey, aad: aad),
                        payload: JournalCipher.seal(JSONEncoder().encode(value), entryID: value.entry.id, keyID: keyID, key: SymmetricKey(data: key)))
    }
    func validate() throws {
        guard version == 1, wrappedContentKey.count == 60,
              payload.formatVersion == 1, payload.entryID == id, payload.keyID == contentKeyID,
              payload.ciphertext.count >= 28 else { throw JournalLibrary.Failure.invalidData }
    }
    func open(expectedEntryID: UUID, libraryID: UUID, protectedKeyID: UUID, protectedKey: Data) throws -> ProtectedEntryValue {
        try editingMaterial(expectedEntryID: expectedEntryID, libraryID: libraryID, protectedKeyID: protectedKeyID, protectedKey: protectedKey).value
    }
    func editingMaterial(expectedEntryID: UUID, libraryID: UUID, protectedKeyID: UUID, protectedKey: Data) throws -> (value: ProtectedEntryValue, key: Data) {
        try validate()
        guard id == expectedEntryID, self.libraryID == libraryID, self.protectedKeyID == protectedKeyID else { throw SecurityKeyring.Failure.wrongIdentity }
        let key = try SecurityKeyring.open(wrappedContentKey, key: protectedKey,
                                          aad: Self.keyAAD(library: libraryID, generation: contentGenerationID, entry: id, root: protectedKeyID, content: contentKeyID))
        let bytes = try JournalCipher.open(payload, entryID: expectedEntryID, keyID: contentKeyID, key: SymmetricKey(data: key))
        let value = try JSONDecoder().decode(ProtectedEntryValue.self, from: bytes)
        guard value.entry.id == expectedEntryID else { throw SecurityKeyring.Failure.wrongIdentity }
        try value.validate(); return (value, key)
    }
    func replacing(_ value: ProtectedEntryValue, contentKey: Data) throws -> SealedJournalEntry {
        try validate(); try value.validate()
        guard value.entry.id == id else { throw SecurityKeyring.Failure.wrongIdentity }
        // Prove this temporary content key belongs to this exact envelope before replacing its payload.
        _ = try JournalCipher.open(payload, entryID: id, keyID: contentKeyID, key: SymmetricKey(data: contentKey))
        return try Self(version: version, id: id, libraryID: libraryID, contentGenerationID: contentGenerationID, protectedKeyID: protectedKeyID,
                        contentKeyID: contentKeyID, wrappedContentKey: wrappedContentKey,
                        payload: JournalCipher.seal(JSONEncoder().encode(value), entryID: id, keyID: contentKeyID, key: SymmetricKey(data: contentKey)))
    }
    private static func keyAAD(library: UUID, generation: UUID, entry: UUID, root: UUID, content: UUID) -> Data {
        Data("sulat.protected-key/1/\(library.uuidString)/\(generation.uuidString)/\(entry.uuidString)/\(root.uuidString)/\(content.uuidString)".utf8)
    }
}
