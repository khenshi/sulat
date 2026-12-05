import CryptoKit
import Foundation
import Security
import Testing
import UserNotifications
@testable import sulat

@MainActor struct DailyReflectionTests {
    private let day = JournalDay(year: 2026, month: 12, day: 1)
    @Test func catalogIsOriginalCompleteAndPromptSnapshotsAreIndependent() throws {
        #expect(ReflectionCatalog.messages.count >= 72)
        #expect(Set(ReflectionCatalog.messages.map(\.id)).count == ReflectionCatalog.messages.count)
        for category in ReflectionCategory.allCases {
            #expect(ReflectionCatalog.messages.filter { $0.category == category }.count >= 8)
            let message = ReflectionCatalog.general(category)
            #expect(!message.text.isEmpty && !message.question.isEmpty)
            let entry = message.entry
            #expect(entry.isEmpty && entry.draft && entry.guided?.sourceID == message.id)
            #expect(entry.guided?.prompts.first?.text == message.question)
            #expect(message.question.contains(message.text))
        }
    }
    @Test func explicitConsentEligibilityAndRepetitionAreStable() {
        let context = ReflectionContext(level: 1, tags: [], milestone: false, hasHistory: true)
        let first = ReflectionSelection.choose(category: .morning, context: context, state: ReflectionState(), day: day, personalized: true, another: false)
        #expect(first.personalized)
        var state = ReflectionState(); state.record(first, at: day.date, day: day)
        #expect(ReflectionSelection.choose(category: .morning, context: context, state: state, day: day, personalized: true, another: false).id == first.id)
        let off = ReflectionSelection.choose(category: .morning, context: context, state: state, day: day, personalized: false, another: false)
        #expect(!off.personalized)
        let changed = ReflectionSelection.choose(category: .morning, context: ReflectionContext(level: 5), state: state, day: day, personalized: true, another: false)
        #expect(changed.id != first.id)
        let next = ReflectionSelection.choose(category: .morning, context: context, state: state, day: day, personalized: true, another: true)
        #expect(next.id != first.id)
        #expect(next.id == ReflectionSelection.choose(category: .morning, context: context, state: state, day: day, personalized: true, another: true).id)
    }
    @Test func canonicalPendingMoodFutureRecordsUnknownTagsAndStaleHistory() {
        let id = UUID(), pending = UUID(), future = UUID()
        let input = ReflectionInput(entries: [
            ReflectionEntryFact(id: id, date: day.date, day: day, draft: false, milestone: true),
            ReflectionEntryFact(id: pending, date: day.adding(1).date, day: day.adding(1), draft: true, milestone: false),
            ReflectionEntryFact(id: future, date: day.date.addingTimeInterval(60), day: day, draft: false, milestone: true)
        ], moods: [
            ReflectionMoodFact(id: UUID(), parent: pending, pending: true, date: day.date, day: day, level: 2, tags: ["custom.unknown", "activity.rest"]),
            ReflectionMoodFact(id: UUID(), parent: future, pending: false, date: day.date.addingTimeInterval(60), day: day, level: 5, tags: [])
        ], knownTags: ["activity.rest"])
        let value = ReflectionContext.build(input, now: day.date, day: day)
        #expect(value.level == 2 && value.milestone && value.tags == ["activity.rest"])
        let stale = ReflectionContext.build(input, now: day.adding(8).date, day: day.adding(8))
        #expect(stale.level == nil && !stale.milestone && !stale.hasHistory)
        #expect(ReflectionContext.build(ReflectionInput(), now: day.date, day: day).level == nil)
    }
    @Test func boundedHistoryPrunesOldDaysAndDoesNotWriteForSamePick() throws {
        var state = ReflectionState()
        let first = ReflectionCatalog.general(.morning)
        state.record(first, at: day.date, day: day)
        let saved = state
        state.record(first, at: day.date.addingTimeInterval(30), day: day)
        #expect(state == saved)
        for index in 0..<550 {
            state.seen.append(ReflectionSeen(messageID: UUID(), category: .evening, day: day, shownAt: day.date.addingTimeInterval(Double(index))))
        }
        state.record(first, at: day.date, day: day)
        #expect(state.seen.count <= 512); try state.validate()
        state.record(first, at: day.adding(60).date, day: day.adding(60))
        #expect(state.seen.count == 1)
        state.version = 999
        #expect(throws: (any Error).self) { try state.validate() }
    }
    @Test func historyIsEncryptedOlderDocumentsSurviveAndReadOnlyFailureRollsBack() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let key = SymmetricKey(size: .bits256), keyID = UUID(), url = root.appendingPathComponent("journal.store")
        let writer = try JournalRepository(url: url, keyID: keyID, key: key)
        var old = JournalEntry(); old.body = "Synthetic older M5 entry"; old.draft = false
        try writer.save(old)
        var state = ReflectionState(); state.record(ReflectionCatalog.general(.morning), at: day.date, day: day)
        try writer.saveDocuments([.reflection(state)])
        let reopened = try JournalRepository(url: url, keyID: keyID, key: key)
        let documents = try reopened.documents(); try JournalLibrary.validate(documents)
        #expect(documents.contains { if case .entry(let entry) = $0 { return entry == old }; return false })
        #expect(documents.contains { if case .reflection(let value) = $0 { return value == state }; return false })
        let marker = state.seen.first!.messageID.uuidString
        for file in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) where !file.hasDirectoryPath {
            #expect(try Data(contentsOf: file).range(of: Data(marker.utf8)) == nil)
        }
        let reader = try JournalRepository(url: url, keyID: keyID, key: key, allowsSave: false)
        #expect(throws: (any Error).self) { try reader.saveDocuments([.reflection(ReflectionState())]) }
        #expect(try reader.documents().contains { if case .reflection(let value) = $0 { return value == state }; return false })
        var collision = JournalEntry(); collision.id = ReflectionState.id; collision.body = "Synthetic collision"
        #expect(throws: (any Error).self) { try writer.save(collision) }
        // An old entry payload has no dependence on the new optional-by-presence document.
        #expect(try JSONDecoder().decode(JournalEntry.self, from: JSONEncoder().encode(old)) == old)
    }
    @Test func sessionPublishesHistoryOnlyAfterValidationAndExcludesUnauthorizedInput() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), service = "sulat.tests.m6." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let session = JournalSession(directory: root, service: service)
        await session.start(); session.enroll(); await session.recover(try #require(session.recoveryCode))
        #expect(session.status == .ready && session.reflectionState.seen.isEmpty)
        try session.logEmotion(1)
        #expect(session.reflectionInput(allowedEntryIDs: []).entries.isEmpty)
        #expect(session.reflectionInput(allowedEntryIDs: []).moods.isEmpty)
        var state = ReflectionState(); state.record(ReflectionCatalog.general(.morning), at: day.date, day: day)
        try session.saveReflectionState(state)
        let revision = session.revision
        try session.saveReflectionState(state); #expect(session.revision == revision)
        var invalid = state; invalid.version = 99
        #expect(throws: (any Error).self) { try session.saveReflectionState(invalid) }
        #expect(session.revision == revision && session.reflectionState == state)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.reflectionState == state && reopened.active.count == 1)
        #expect(throws: (any Error).self) { try reopened.saveEntry(ReflectionCatalog.general(.morning).entry, emotion: nil, draft: false) }
    }
    @Test func preferenceDefaultsPersistenceRevocationAndMalformedData() throws {
        let suite = "sulat.tests.m6.preferences." + UUID().uuidString, defaults: UserDefaults
        defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.showReflections && !preferences.personalizeReflections && !preferences.reminders.enabled && !preferences.reminders.sound)
        var config = preferences.reminders; config.slots[0].enabled = true; config.enabled = true
        try preferences.setReminders(config)
        preferences.personalizeReflections = true; preferences.resetAppearance()
        let reopened = AppPreferences(defaults: defaults)
        #expect(reopened.reminders == config && reopened.personalizeReflections)
        reopened.personalizeReflections = false; #expect(reopened.reflectionCleanupPending)
        defaults.set(Data("unsupported".utf8), forKey: "reminderPreferences")
        let broken = AppPreferences(defaults: defaults)
        #expect(!broken.reminders.enabled && broken.reminderProblem != nil)
    }
}
