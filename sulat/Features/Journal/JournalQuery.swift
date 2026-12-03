import Foundation

struct JournalQuery {
    var text = ""
    var favoritesOnly = false
    var categoryID: UUID?
    var tagID: UUID?
    var interval: ClosedRange<Date>?
    var moodLevel: Int?
    var emotionID: String?
    var attachmentKind: JournalAttachment.Kind?
    func includes(_ entry: JournalEntry, mood: MoodCheckIn? = nil) -> Bool {
        guard entry.deletedAt == nil, !favoritesOnly || entry.favorite,
              categoryID == nil || entry.categoryID == categoryID,
              tagID == nil || entry.tagIDs.contains(tagID!),
              interval == nil || interval!.contains(entry.eventDate) else { return false }
        guard moodLevel == nil || mood?.level == moodLevel,
              emotionID == nil || mood?.emotionIDs.contains(emotionID!) == true else { return false }
        guard attachmentKind == nil || entry.activeAttachments.contains(where: { $0.kind == attachmentKind }) else { return false }
        return text.isEmpty || entry.activeAttachments.contains { $0.name.localizedStandardContains(text) || $0.url?.absoluteString.localizedStandardContains(text) == true } || entry.authoredText.localizedStandardContains(text) || mood?.note.localizedStandardContains(text) == true
    }
}
