import CryptoKit
import Foundation
import Security
import SwiftData
import Testing
@testable import sulat

@MainActor struct ReflectionTests {
    private func library() async throws -> (URL, String, JournalSession) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.m3." + UUID().uuidString
        let session = JournalSession(directory: root, service: service)
        await session.start(); session.enroll()
        await session.recover(try #require(session.recoveryCode))
        #expect(session.status == .ready)
        return (root, service, session)
    }
    private func clean(_ root: URL, _ service: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
        try? FileManager.default.removeItem(at: root)
    }
    @Test func originalM2DiskDocumentRemainsReadableAndUnchanged() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let original = M2EntryFixture()
        let bytes = try JSONEncoder().encode(M2DocumentFixture.entry(original))
        #expect(bytes.range(of: Data("guided".utf8)) == nil)
        let cipher = try JournalCipher.seal(bytes, entryID: original.id, keyID: keyID, key: key)
        let encrypted = try JSONEncoder().encode(cipher)
        let container = try LocalStore.open(schema: Schema(versionedSchema: JournalSchemaV1.self), at: url)
        container.mainContext.insert(JournalSchemaV1.Envelope(id: original.id, keyID: keyID, encrypted: encrypted))
        try container.mainContext.save()
        let values = try JournalRepository(url: url, keyID: keyID, key: key).documents()
        try JournalLibrary.validate(values)
        guard case .entry(let decoded) = try #require(values.first) else { Issue.record("Expected original entry"); return }
        #expect(decoded.id == original.id && decoded.title == original.title && decoded.body == original.body)
        #expect(decoded.createdAt == original.createdAt && decoded.eventDate == original.eventDate && decoded.modifiedAt == original.modifiedAt)
        #expect(decoded.timeZoneID == original.timeZoneID && decoded.tagIDs == original.tagIDs && decoded.categoryID == original.categoryID)
        #expect(decoded.favorite && decoded.draft && decoded.deletedAt == original.deletedAt && decoded.guided == nil)
        let row = try #require(container.mainContext.fetch(FetchDescriptor<JournalSchemaV1.Envelope>()).first)
        #expect(row.encrypted == encrypted)
    }
    @Test func draftLinksCommitOnceAndDeletionKeepsStandalone() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        var entry = JournalEntry(); entry.body = "synthetic linked draft"
        entry = try session.save(entry, draft: true)
        var mood = MoodCheckIn(level: 4); mood.draft = true
        try session.linkMood(mood, to: entry)
        #expect(session.moodHistory.isEmpty)
        entry = try session.save(entry, draft: false)
        #expect(session.moodHistory.count == 1 && session.mood(for: entry.id)?.draft == false)
        try session.duplicate(entry)
        #expect(session.entries.count == 2 && session.moods.count == 2)
        var conflict = MoodCheckIn(level: 2); conflict.entryID = entry.id
        #expect(throws: (any Error).self) { try session.saveMood(conflict) }
        #expect(session.moodHistory.count == 2)
        try session.delete(entry, deleteMood: false)
        #expect(session.moodHistory.count == 2 && session.moodHistory.contains { $0.id == mood.id && $0.entryID != nil && $0.entryID != entry.id })
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready && reopened.moodHistory.count == 2)
    }
    @Test func pendingStandaloneLinkAndDraftDiscardPreserveCommittedMood() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        let standalone = MoodCheckIn(level: 3); try session.saveMood(standalone)
        var entry = JournalEntry(); entry.body = "synthetic pending link"; entry = try session.save(entry, draft: true)
        try session.linkMood(standalone, to: entry)
        #expect(session.moodHistory.count == 1 && session.moodHistory.first?.entryID == nil)
        #expect(session.mood(for: entry.id)?.pendingEntryID == entry.id)
        try session.delete(entry, deleteMood: false)
        #expect(session.moodHistory.first?.pendingEntryID == nil && session.moodHistory.count == 1)
        var other = JournalEntry(); other.body = "synthetic draft mood"; other = try session.save(other, draft: true)
        var draftMood = MoodCheckIn(level: 1); draftMood.draft = true
        try session.linkMood(draftMood, to: other); try session.delete(other)
        #expect(session.moodHistory.count == 1 && session.mood(for: other.id) == nil)
    }
    @Test func templateHistoryAndAnswersAreIndependentAndEncrypted() async throws {
        let (root, service, initialSession) = try await library(); defer { clean(root, service) }
        var session = initialSession
        var template = JournalTemplate(name: "SYNTHETIC_PRIVATE_TEMPLATE", prompts: [GuidedPrompt(text: "SYNTHETIC_PRIVATE_PROMPT")])
        try session.saveTemplate(template)
        var entry = template.entry(); #expect(entry.isEmpty)
        #expect(throws: (any Error).self) { try session.save(entry, draft: false) }
        entry.guided!.prompts[0].response = "SYNTHETIC_PRIVATE_RESPONSE"
        entry = try session.save(entry, draft: true)
        let recoveredDraft = JournalSession(directory: root, service: service); await recoveredDraft.start()
        #expect(recoveredDraft.status == .ready && recoveredDraft.entries.first?.draft == true)
        #expect(recoveredDraft.entries.first?.guided?.prompts.first?.response == "SYNTHETIC_PRIVATE_RESPONSE")
        // Relaunch transfers ownership to the reopened session; never resume the prior writer.
        session = recoveredDraft
        entry = try session.save(entry, draft: false)
        let snapshot = entry.guided
        template.prompts[0].text = "changed source"; try session.saveTemplate(template); try session.deleteTemplate(template)
        #expect(session.entries.first?.guided == snapshot)
        try session.duplicate(entry)
        #expect(session.entries.count == 2 && Set(session.entries.map(\.id)).count == 2)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready && reopened.entries.allSatisfy { $0.guided == snapshot })
        #expect(JournalQuery(text: "private_response").includes(entry))
        for file in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            guard !file.hasDirectoryPath else { continue }
            let bytes = try Data(contentsOf: file)
            for secret in ["SYNTHETIC_PRIVATE_TEMPLATE", "SYNTHETIC_PRIVATE_PROMPT", "SYNTHETIC_PRIVATE_RESPONSE"] { #expect(bytes.range(of: Data(secret.utf8)) == nil) }
        }
        #expect(JournalTemplate.builtIns.count == 7)
        #expect(Set(JournalTemplate.builtIns.map(\.id)).count == 7)
    }
    @Test func vocabularyRemovalAndCombinedMoodFilters() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        let label = MoodLabel(name: "Synthetic mixed feeling", activity: false)
        try session.saveMoodLabel(label)
        var entry = JournalEntry(); entry.title = "synthetic"; entry.favorite = true; entry = try session.save(entry, draft: false)
        var mood = MoodCheckIn(level: 5); mood.emotionIDs = [label.id, "emotion.sad"]; mood.activityIDs = ["activity.rest"]
        try session.linkMood(mood, to: entry)
        #expect(JournalQuery(text: "synthetic", favoritesOnly: true, moodLevel: 5, emotionID: label.id).includes(entry, mood: session.mood(for: entry.id)))
        #expect(!JournalQuery(moodLevel: 3).includes(entry, mood: session.mood(for: entry.id)))
        #expect(!JournalQuery(moodLevel: 3).includes(entry))
        try session.removeMoodLabel(label)
        #expect(session.moods.first?.emotionIDs == ["emotion.sad"])
        var invalid = MoodCheckIn(level: 0)
        #expect(throws: (any Error).self) { try session.saveMood(invalid) }
        invalid.level = 3; invalid.entryID = UUID()
        #expect(throws: (any Error).self) { try session.saveMood(invalid) }
    }
    @Test func atomicFailureAndDocumentTypeCollisionPreserveOldData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let writer = try JournalRepository(url: url, keyID: keyID, key: key)
        var entry = JournalEntry(); entry.body = "synthetic old revision"; try writer.save(entry)
        let reader = try JournalRepository(url: url, keyID: keyID, key: key, allowsSave: false)
        var mood = MoodCheckIn(level: 3); mood.entryID = entry.id; mood.draft = true
        var changed = entry; changed.body = "synthetic failed change"
        #expect(throws: (any Error).self) { try reader.saveDocuments([.entry(changed), .mood(mood)]) }
        #expect(try writer.documents().count == 1)
        var collision = MoodCheckIn(level: 3); collision.id = entry.id
        #expect(throws: (any Error).self) { try writer.saveDocuments([.mood(collision)]) }
        #expect(try writer.documents().contains { if case .entry(let e) = $0 { return e.body == entry.body }; return false })
    }
}

// Frozen original M2 shape, intentionally without M3 fields or types.
private struct M2EntryFixture: Codable {
    var id = UUID(); var title = "synthetic legacy title"; var body = "synthetic legacy body"
    var eventDate = Date(timeIntervalSince1970: 1700000000); var timeZoneID = "Asia/Manila"
    var createdAt = Date(timeIntervalSince1970: 1600000000); var modifiedAt = Date(timeIntervalSince1970: 1750000000)
    var categoryID: UUID? = UUID(); var tagIDs: Set<UUID> = [UUID()]; var favorite = true; var draft = true
    var deletedAt: Date? = Date(timeIntervalSince1970: 1760000000)
}
private enum M2DocumentFixture: Codable { case entry(M2EntryFixture) }
extension ReflectionTests {
    @Test func malformedLinksFailStartupWithoutPartialPublication() async throws {
        let (root, service, _) = try await library(); defer { clean(root, service) }
        let vault = JournalVault(directory: root, service: service), material = try vault.unlock()
        let writer = try JournalRepository(url: vault.storeURL, keyID: material.0, key: material.1)
        var entry = JournalEntry(); entry.body = "synthetic valid record"; try writer.save(entry)
        var malformed = MoodCheckIn(level: 3); malformed.entryID = UUID()
        try writer.saveDocuments([.mood(malformed)])
        let before = try writer.documents().count
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .failed && reopened.entries.isEmpty && reopened.moods.isEmpty)
        #expect(try writer.documents().count == before)
    }
    @Test func unknownCaseIsNotSilentlySkipped() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256), id = UUID()
        let writer = try JournalRepository(url: url, keyID: keyID, key: key)
        let cipher = try JournalCipher.seal(Data("{\"futureDocument\":{\"_0\":{}}}".utf8), entryID: id, keyID: keyID, key: key)
        let encrypted = try JSONEncoder().encode(cipher)
        writer.container.mainContext.insert(JournalSchemaV1.Envelope(id: id, keyID: keyID, encrypted: encrypted))
        try writer.container.mainContext.save()
        #expect(throws: (any Error).self) { try writer.documents() }
        #expect(try writer.container.mainContext.fetch(FetchDescriptor<JournalSchemaV1.Envelope>()).first?.encrypted == encrypted)
    }
    @Test func mixedLibraryBatchDecodeAndPrivacy() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let repository = try JournalRepository(url: url, keyID: keyID, key: key)
        let custom = MoodLabel(name: "SYNTHETIC_MOOD_LABEL", activity: false)
        var values: [JournalDocument] = [.vocabulary(MoodVocabulary(labels: [custom]))]
        for index in 0..<500 {
            var entry = JournalTemplate.builtIns[index % 7].entry()
            entry.body = String(repeating: "synthetic authored text ", count: 40); entry.draft = false
            var mood = MoodCheckIn(level: 1 + index % 5); mood.entryID = entry.id
            mood.note = "SYNTHETIC_MOOD_NOTE"; mood.emotionIDs = [custom.id, "emotion.calm"]
            values += [.entry(entry), .mood(mood)]
        }
        try repository.saveDocuments(values)
        let start = ContinuousClock.now
        let loaded = try await repository.loadDocuments()
        try JournalLibrary.validate(loaded)
        print("M3 synthetic 1001 mixed-document decode/validate: \(start.duration(to: .now))")
        #expect(loaded.count == 1001)
        for file in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            guard !file.hasDirectoryPath else { continue }
            let bytes = try Data(contentsOf: file)
            #expect(bytes.range(of: Data("SYNTHETIC_MOOD_NOTE".utf8)) == nil)
            #expect(bytes.range(of: Data(custom.name.utf8)) == nil)
        }
    }
}
extension ReflectionTests {
    @Test func templateDuplicationVocabularyRenameAndDeleteBothPersist() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        var template = JournalTemplate(name: "Synthetic source", prompts: [GuidedPrompt(text: "Synthetic question")])
        try session.saveTemplate(template); try session.duplicateTemplate(template)
        #expect(Set(session.customTemplates.map(\.id)).count == 2)
        var entry = template.entry(); entry.guided!.prompts[0].response = "Synthetic answer"
        entry = try session.save(entry, draft: true)
        template.name = "Renamed source"; try session.saveTemplate(template)
        #expect(session.entries.first?.guided?.name == "Synthetic source")
        var label = MoodLabel(name: "Synthetic feeling", activity: false); try session.saveMoodLabel(label)
        var mood = MoodCheckIn(level: 2); mood.emotionIDs = [label.id]; try session.saveMood(mood)
        label.name = "Renamed feeling"; try session.saveMoodLabel(label)
        #expect(session.moodHistory.first?.emotionIDs == [label.id])
        try session.linkMood(mood, to: entry); entry = try session.save(entry, draft: false)
        #expect(session.moodHistory.first?.entryID == entry.id && session.moodHistory.count == 1)
        let modified = try #require(session.moodHistory.first).modifiedAt
        entry.body = "Synthetic later entry edit"; entry = try session.save(entry, draft: false)
        #expect(session.moodHistory.first?.modifiedAt == modified)
        try session.delete(entry, deleteMood: true)
        #expect(session.moodHistory.isEmpty)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready && reopened.moodHistory.isEmpty)
        #expect(reopened.customTemplates.count == 2 && reopened.entries.first?.deletedAt != nil)
        #expect(reopened.vocabulary.labels.first?.name == "Renamed feeling")
    }
}
extension ReflectionTests {
    @Test func quickEmotionCreatesEditableTextFreeJournalAtCapturedTime() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        let instant = Date(timeIntervalSince1970: 1795910400)
        var entry = try session.logEmotion(4, at: instant)
        #expect(entry.isEmpty && !entry.draft && entry.eventDate == instant && entry.createdAt == instant)
        #expect(session.active.count == 1 && session.mood(for: entry.id)?.level == 4)
        #expect(session.mood(for: entry.id)?.eventDate == instant)
        entry.body = "Synthetic words added later"
        entry = try session.saveEntry(entry, emotion: session.mood(for: entry.id), draft: false)
        #expect(session.active.count == 1 && session.moods.count == 1)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready && reopened.active.first?.id == entry.id)
        #expect(reopened.active.first?.body == entry.body && reopened.mood(for: entry.id)?.level == 4)
        _ = try reopened.saveEntry(entry, emotion: nil, draft: false)
        #expect(reopened.active.count == 1 && reopened.mood(for: entry.id) == nil)
    }
    @Test func textFreeEmotionDuplicateAndDeleteStayUnified() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        let entry = try session.logEmotion(2)
        #expect(throws: (any Error).self) { try session.saveEntry(entry, emotion: nil, draft: false) }
        #expect(session.mood(for: entry.id)?.level == 2)
        #expect(throws: (any Error).self) { try session.logEmotion(0) }
        try session.duplicate(entry)
        #expect(session.active.count == 2 && session.moodHistory.count == 2)
        let copied = try #require(session.active.first { $0.id != entry.id })
        #expect(session.mood(for: copied.id)?.id != session.mood(for: entry.id)?.id)
        try session.delete(entry)
        #expect(session.active.count == 1 && session.mood(for: entry.id) == nil)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready && reopened.active.count == 1)
    }
    @Test func legacyStandaloneIntegrationIsLosslessAndIdempotent() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        var legacy = MoodCheckIn(level: 5)
        legacy.note = "Synthetic legacy emotion note"; legacy.emotionIDs = ["emotion.joy"]
        legacy.eventDate = Date(timeIntervalSince1970: 1700000000); legacy.timeZoneID = "Asia/Manila"
        try session.saveMood(legacy) // Frozen M3 writer: standalone document with no journal parent.
        let first = JournalSession(directory: root, service: service); await first.start()
        let entry = try #require(first.active.first)
        #expect(first.status == .ready && first.active.count == 1 && entry.isEmpty && !entry.draft)
        #expect(entry.eventDate == legacy.eventDate && entry.timeZoneID == legacy.timeZoneID)
        #expect(first.mood(for: entry.id)?.id == legacy.id && first.mood(for: entry.id)?.note == legacy.note)
        #expect(first.mood(for: entry.id)?.emotionIDs == legacy.emotionIDs)
        #expect(JournalQuery(text: "legacy emotion note").includes(entry, mood: first.mood(for: entry.id)))
        let second = JournalSession(directory: root, service: service); await second.start()
        #expect(second.active.count == 1 && second.active.first?.id == entry.id && second.moods.count == 1)
    }
    @Test func integrationAndEntryEmotionSaveRollBackAtomically() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("journal.store"), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let writer = try JournalRepository(url: url, keyID: keyID, key: key)
        let legacy = MoodCheckIn(level: 3); try writer.saveDocuments([.mood(legacy)])
        let reader = try JournalRepository(url: url, keyID: keyID, key: key, allowsSave: false)
        let updates = JournalSession.integrateEmotionLogs(try reader.documents())
        #expect(updates.count == 2)
        #expect(throws: (any Error).self) { try reader.saveDocuments(updates) }
        let documents = try writer.documents()
        #expect(documents.count == 1)
        if case .mood(let preserved) = documents.first { #expect(preserved.entryID == nil && preserved.id == legacy.id) }
        else { Issue.record("Original standalone record was not preserved") }
    }
}
extension ReflectionTests {
    @Test func legacyPendingLogSurvivesDiscardAndEditedEntryDateIsShared() async throws {
        let (root, service, session) = try await library(); defer { clean(root, service) }
        let standalone = MoodCheckIn(level: 3); try session.saveMood(standalone)
        var draft = JournalEntry(); draft.body = "Synthetic old pending draft"
        draft = try session.save(draft, draft: true); try session.linkMood(standalone, to: draft)
        let pending = try #require(session.mood(for: draft.id))
        draft = try session.saveEntry(draft, emotion: pending, draft: true)
        #expect(session.moodHistory.count == 1 && session.mood(for: draft.id)?.pendingEntryID == draft.id)
        try session.delete(draft, deleteMood: false)
        let retained = try #require(session.active.first)
        #expect(retained.id != draft.id && !retained.draft && retained.isEmpty)
        #expect(session.mood(for: retained.id)?.id == standalone.id)
        var edited = retained; edited.eventDate = Date(timeIntervalSince1970: 1500000000)
        edited = try session.saveEntry(edited, emotion: session.mood(for: edited.id), draft: false)
        #expect(session.mood(for: edited.id)?.eventDate == edited.eventDate)
    }
}
