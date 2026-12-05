import Foundation
import Testing
@testable import sulat

@MainActor struct EmotionCaptureTests {
    @Test func confirmationIsAtomicEditableAndRepeatedSubmissionKeepsIdentity() async throws {
        let (storage, keys, code, _, _) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start()
        #expect(session.status == .ready)
        let initial = session.entries.count
        for level in 1...5 {
            var capture = EmotionCapture()
            #expect(capture.saved == nil && capture.confirmedAt == nil)
            #expect(session.entries.count == initial + level - 1)
            let date = Date(timeIntervalSince1970: 1_800_000_000 + Double(level))
            let saved = try capture.confirm(level: level, at: date, in: session)
            let duplicate = try capture.confirm(level: level, at: date.addingTimeInterval(30), in: session)
            #expect(saved.id == duplicate.id && saved.eventDate == date && saved.isEmpty && !saved.draft)
            #expect(session.entries.count == initial + level)
            let mood = try #require(session.mood(for: saved.id))
            #expect(mood.level == level && mood.eventDate == date && !mood.draft)
            #expect(session.moods.filter { $0.entryID == saved.id }.count == 1)
            var edit = saved; edit.body = "Synthetic added words"
            _ = try session.saveEntry(edit, emotion: mood, draft: false)
            #expect(session.entries.first { $0.id == saved.id }?.body == edit.body)
        }
        var invalid = EmotionCapture()
        #expect(throws: (any Error).self) { try invalid.confirm(level: 0, in: session) }
        #expect(invalid.confirmedAt == nil && session.entries.count == initial + 5)
    }
    @Test func unavailableSessionRetainsConfirmationForOneRetry() async throws {
        let (storage, keys, code, _, _) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        var capture = EmotionCapture()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let id = capture.entry.id, moodID = capture.emotion.id
        #expect(throws: (any Error).self) { try capture.confirm(level: 2, at: date, in: session) }
        #expect(capture.saved == nil && capture.confirmedAt == date)
        await session.start()
        let saved = try capture.confirm(level: 5, at: date.addingTimeInterval(60), in: session)
        #expect(saved.id == id && saved.eventDate == date)
        #expect(session.mood(for: id)?.id == moodID && session.mood(for: id)?.level == 2)
    }
    @Test func revocationIdentifiesSelectedChildSeparatelyFromRoot() async throws {
        let (storage, keys, code, _, entry) = try await M7StorageControllerTests.fixture()
        try await storage.upgrade(code: code, policy: JournalSecurityPolicy())
        try await storage.protection(entryID: entry.id, protect: true)
        let session = JournalSession(directory: storage.directory, service: "synthetic", keys: keys)
        await session.start(); session.openProtectedEntry(entry.id); await session.waitForProtectedEntry()
        let child = try #require(session.protectedChild)
        let observed = CaptureInbox()
        let token = NotificationCenter.default.addObserver(forName: .sulatSecurityRevoked, object: nil, queue: nil) { note in
            let source = note.object as? JournalSession
            MainActor.assumeIsolated {
                if let source {
                    observed.notice = source === session ? "root" : source === child ? "child" : "other"
                }
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        let epoch = session.accessEpoch
        session.closeProtectedEntry()
        #expect(observed.notice == "child" && session.accessEpoch == epoch && session.status == .ready)
        session.lock()
        #expect(observed.notice == "root" && session.accessEpoch != epoch && session.status == .locked)
    }
}
