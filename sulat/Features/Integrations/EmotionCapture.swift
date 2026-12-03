import Foundation

/// One explicit confirmation owns stable identities and a timestamp across storage retries.
@MainActor struct EmotionCapture {
    private(set) var entry = JournalEntry()
    private(set) var emotion = MoodCheckIn(level: 3)
    private(set) var confirmedAt: Date?
    private(set) var saved: JournalEntry?
    mutating func confirm(level: Int, at date: Date = Date(), in journal: JournalSession) throws -> JournalEntry {
        guard (1...5).contains(level) else { throw JournalLibrary.Failure.conflictingLink }
        if let saved { return saved }
        if confirmedAt == nil {
            confirmedAt = date
            entry.eventDate = date; entry.createdAt = date; entry.modifiedAt = date
            entry.timeZoneID = TimeZone.current.identifier
            emotion.eventDate = date; emotion.createdAt = date; emotion.modifiedAt = date
            emotion.timeZoneID = entry.timeZoneID; emotion.level = level
        }
        // After an uncertain save, retry the original confirmation rather than changing its payload.
        let result = try journal.saveEntry(entry, emotion: emotion, draft: false, modifiedAt: confirmedAt!)
        saved = result
        return result
    }
}
