import Foundation

/// Pure snapshot conversion. Authentication, media conversion and generation publication belong to its caller.
enum JournalProtectionChange {
    static func protect(_ documents: [JournalDocument], convertedEntry: JournalEntry, ring: SecurityKeyring, protectedKey: Data) throws -> [JournalDocument] {
        try JournalLibrary.validate(documents)
        guard let original = documents.compactMap({ if case .entry(let e) = $0, e.id == convertedEntry.id { return e }; return nil }).first else { throw JournalLibrary.Failure.invalidData }
        var comparison = convertedEntry; comparison.attachmentItems = original.attachmentItems
        guard comparison == original else { throw JournalLibrary.Failure.invalidData }
        try validateMedia(original.attachments, convertedEntry.attachments)
        let moods = documents.compactMap { document -> MoodCheckIn? in
            guard case .mood(let value) = document, value.entryID == original.id || value.pendingEntryID == original.id else { return nil }
            return value
        }
        let labels = documents.compactMap { if case .catalog(let c) = $0 { return c.labels }; return nil }.flatMap { $0 }
        let vocabulary = documents.compactMap { if case .vocabulary(let v) = $0 { return v.labels }; return nil }.flatMap { $0 }
        let labelIDs = original.tagIDs.union([original.categoryID].compactMap { $0 })
        let moodIDs = Set(moods.flatMap { Array($0.emotionIDs.union($0.activityIDs)) })
        let value = ProtectedEntryValue(entry: convertedEntry, moods: moods, labels: labels.filter { labelIDs.contains($0.id) }, vocabulary: vocabulary.filter { moodIDs.contains($0.id) })
        let sealed = try SealedJournalEntry.seal(value, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: protectedKey)
        let removed = Set(moods.map(\.id)).union([original.id, ReflectionState.id])
        let result = documents.filter { !removed.contains($0.id) } + [.sealed(sealed), .reflection(ReflectionState())]
        try JournalLibrary.validate(result)
        return result
    }

    static func unprotect(_ documents: [JournalDocument], value: ProtectedEntryValue, convertedEntry: JournalEntry) throws -> [JournalDocument] {
        try JournalLibrary.validate(documents); try value.validate()
        guard documents.contains(where: { if case .sealed(let s) = $0 { return s.id == value.entry.id }; return false }) else { throw JournalLibrary.Failure.invalidData }
        var comparison = convertedEntry; comparison.attachmentItems = value.entry.attachmentItems
        guard comparison == value.entry else { throw JournalLibrary.Failure.invalidData }
        try validateMedia(value.entry.attachments, convertedEntry.attachments)
        var entry = convertedEntry, moods = value.moods
        var catalog = documents.compactMap { if case .catalog(let c) = $0 { return c }; return nil }.first ?? JournalCatalog()
        var vocabulary = documents.compactMap { if case .vocabulary(let v) = $0 { return v }; return nil }.first ?? MoodVocabulary()
        for var label in value.labels {
            let oldID = label.id
            if let existing = catalog.labels.first(where: { $0.id == oldID }), existing != label { label.id = UUID() }
            if !catalog.labels.contains(where: { $0.id == label.id }) { catalog.labels.append(label) }
            if entry.categoryID == oldID { entry.categoryID = label.id }
            if entry.tagIDs.remove(oldID) != nil { entry.tagIDs.insert(label.id) }
        }
        for var label in value.vocabulary {
            let oldID = label.id
            if let existing = vocabulary.labels.first(where: { $0.id == oldID }), existing != label { label.id = UUID().uuidString }
            if !vocabulary.labels.contains(where: { $0.id == label.id }) { vocabulary.labels.append(label) }
            for index in moods.indices {
                if moods[index].emotionIDs.remove(oldID) != nil { moods[index].emotionIDs.insert(label.id) }
                if moods[index].activityIDs.remove(oldID) != nil { moods[index].activityIDs.insert(label.id) }
            }
        }
        let removed: Set<UUID> = [entry.id, JournalCatalog.id, MoodVocabulary.id, ReflectionState.id]
        let result = documents.filter { !removed.contains($0.id) } + [.entry(entry), .catalog(catalog), .vocabulary(vocabulary), .reflection(ReflectionState())] + moods.map(JournalDocument.mood)
        try JournalLibrary.validate(result)
        return result
    }
    private static func validateMedia(_ old: [JournalAttachment], _ new: [JournalAttachment]) throws {
        guard old.count == new.count else { throw JournalLibrary.Failure.invalidData }
        for (before, after) in zip(old, new) {
            try after.validate()
            if before.kind == .link { guard before == after else { throw JournalLibrary.Failure.invalidData }; continue }
            guard before.objectID != after.objectID, before.key != after.key else { throw JournalLibrary.Failure.invalidData }
            var normalized = after; normalized.objectID = before.objectID; normalized.key = before.key
            if let thumb = before.thumbnail {
                guard let fresh = after.thumbnail, fresh.id != thumb.id, fresh.key != thumb.key, fresh.size == thumb.size else { throw JournalLibrary.Failure.invalidData }
                normalized.thumbnail = thumb
            } else { guard after.thumbnail == nil else { throw JournalLibrary.Failure.invalidData } }
            guard normalized == before else { throw JournalLibrary.Failure.invalidData }
        }
    }

}
