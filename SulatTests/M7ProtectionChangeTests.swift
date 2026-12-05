import CryptoKit
import Foundation
import Testing
@testable import sulat

@MainActor struct M7ProtectionChangeTests {
    @Test func protectionMovesLinkedEmotionAndUnprotectPreservesPrivateLabelSnapshots() async throws {
        let material = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
        var entry = JournalEntry(); entry.body = "Synthetic protected body"; entry.draft = false
        let tag = JournalLabel(name: "Original tag", isTag: true); entry.tagIDs = [tag.id]
        let label = MoodLabel(name: "Original emotion", activity: false)
        var mood = MoodCheckIn(level: 4); mood.entryID = entry.id; mood.emotionIDs = [label.id]; mood.note = "Synthetic protected emotion"
        let original: [JournalDocument] = [.entry(entry), .mood(mood), .catalog(JournalCatalog(labels: [tag])), .vocabulary(MoodVocabulary(labels: [label]))]
        var protected = try JournalProtectionChange.protect(original, convertedEntry: entry, ring: ring, protectedKey: material.protected)
        #expect(!protected.contains { if case .entry = $0 { return true }; if case .mood = $0 { return true }; return false })
        let sealed = try #require(protected.compactMap { if case .sealed(let s) = $0 { return s }; return nil }.first)
        let value = try sealed.open(expectedEntryID: entry.id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.protected)
        #expect(value.moods == [mood] && value.labels == [tag] && value.vocabulary == [label])
        var renamedTag = tag; renamedTag.name = "Renamed elsewhere"
        var renamedEmotion = label; renamedEmotion.name = "Renamed elsewhere"
        protected.removeAll { $0.id == JournalCatalog.id || $0.id == MoodVocabulary.id }
        protected += [.catalog(JournalCatalog(labels: [renamedTag])), .vocabulary(MoodVocabulary(labels: [renamedEmotion]))]
        let restored = try JournalProtectionChange.unprotect(protected, value: value, convertedEntry: value.entry)
        let restoredEntry = try #require(restored.compactMap { if case .entry(let e) = $0 { return e }; return nil }.first)
        let restoredMood = try #require(restored.compactMap { if case .mood(let m) = $0 { return m }; return nil }.first)
        #expect(restoredEntry.body == entry.body && restoredMood.note == mood.note)
        #expect(restoredEntry.tagIDs != entry.tagIDs && restoredMood.emotionIDs != mood.emotionIDs)
        #expect(!restored.contains { if case .sealed = $0 { return true }; return false })
        try JournalLibrary.validate(restored)
    }

    @Test func conversionCannotSilentlyLoseMediaOrChangeUnrelatedMetadata() async throws {
        let material = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
        var entry = JournalEntry(); entry.body = "Synthetic"
        var attachment = JournalAttachment(kind: .document, name: "Synthetic.bin", type: "public.data")
        attachment.objectID = UUID(); attachment.key = SecurityKeyring.Material.random(); entry.attachments = [attachment]
        #expect(throws: (any Error).self) { try JournalProtectionChange.protect([.entry(entry)], convertedEntry: entry, ring: ring, protectedKey: material.protected) }
        var lost = entry; lost.attachments = []
        #expect(throws: (any Error).self) { try JournalProtectionChange.protect([.entry(entry)], convertedEntry: lost, ring: ring, protectedKey: material.protected) }
        var changed = entry; changed.body = "Unexpected revision"
        #expect(throws: (any Error).self) { try JournalProtectionChange.protect([.entry(entry)], convertedEntry: changed, ring: ring, protectedKey: material.protected) }
    }

    @Test func mediaCompletenessAndProtectedKeyAreRequiredBeforeRetirement() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent("sulat-full-stage-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("generations"), withIntermediateDirectories: true)
        let material = SecurityKeyring.Material(), oldID = UUID()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
        let mediaRoot = root.appendingPathComponent("source")
        let ordinary = AttachmentStore(directory: mediaRoot, keyID: oldID, key: SymmetricKey(size: .bits256))
        let protectedStore = AttachmentStore(directory: mediaRoot.appendingPathComponent("protected"), keyID: ring.protectedID, key: SymmetricKey(data: material.protected))
        let input = root.appendingPathComponent("synthetic.bin"); try Data([1, 2, 3]).write(to: input)
        var entry = JournalEntry(); entry.body = "Synthetic protected media"
        entry.attachments = [try await ordinary.importFile(input, entryID: entry.id, kind: .document, name: "Synthetic.bin", type: "public.data")]
        let converted = try await ordinary.reencryptAttachments(of: entry, into: protectedStore)
        let documents = try JournalProtectionChange.protect([.entry(entry)], convertedEntry: converted, ring: ring, protectedKey: material.protected)
        let publisher = JournalGenerationPublisher(root: root), target = publisher.directory(ring.generationID)
        try JournalGenerationStage.prepare(documents: documents, directory: target, ring: ring, ordinaryKey: material.ordinary, mediaSource: mediaRoot, protectedKey: material.protected)
        #expect(throws: (any Error).self) { try JournalGenerationStage.verify(directory: target, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary) }
        let object = target.appendingPathComponent("protected/attachments/objects/" + converted.attachments[0].objectID!.uuidString)
        let bytes = try Data(contentsOf: object); try FileManager.default.removeItem(at: object)
        await #expect(throws: (any Error).self) { try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, protectedKey: material.protected, expectedActive: nil, retiringIDs: [oldID], retire: { _ in Issue.record("Missing protected media must prevent retirement") }) }
        try bytes.write(to: object)
        var retired = false
        try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, protectedKey: material.protected, expectedActive: nil, retiringIDs: [oldID], retire: { _ in retired = true })
        #expect(retired)
        #expect(try publisher.active(ordinaryKey: material.ordinary).0.generationID == ring.generationID)
    }
}
