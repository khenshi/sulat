import CryptoKit
import Darwin
import Foundation
import Testing
@testable import sulat

@MainActor struct M7PublicationTests {
    private func fixture() throws -> (JournalGenerationPublisher, SecurityKeyring, SecurityKeyring.Material) {
        let root = URL.temporaryDirectory.appendingPathComponent("sulat-publication-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("generations"), withIntermediateDirectories: true)
        let publisher = JournalGenerationPublisher(root: root), material = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: material)
        var entry = JournalEntry(); entry.body = "Synthetic publication fixture"
        try JournalGenerationStage.prepare(documents: [.entry(entry)], directory: publisher.directory(ring.generationID), ring: ring, ordinaryKey: material.ordinary)
        return (publisher, ring, material)
    }
    @Test func everyActivationInterruptionResumesBeforeAllowingActiveAccess() async throws {
        for point in JournalGenerationPublisher.Checkpoint.allCases {
            let (publisher, ring, material) = try fixture(), oldID = UUID()
            var keys: Set<UUID> = [oldID]
            await #expect(throws: POSIXError.self) {
                try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, expectedActive: nil, retiringIDs: [oldID], retire: { keys.remove($0) }) {
                    if $0 == point { throw POSIXError(.ENOSPC) }
                }
            }
            if point != .complete { #expect(throws: (any Error).self) { try publisher.active(ordinaryKey: material.ordinary) } }
            if point == .selected || point == .verified { #expect(keys.contains(oldID)) }
            try await publisher.resume(ordinaryKey: material.ordinary, retire: { keys.remove($0) })
            #expect(keys.isEmpty)
            #expect(try publisher.active(ordinaryKey: material.ordinary).0.generationID == ring.generationID)
            try await publisher.resume(ordinaryKey: material.ordinary, retire: { _ in Issue.record("Completed selection must not retire again") })
        }
    }
    @Test func staleConcurrentAndTamperedSelectionCannotRetireKeys() async throws {
        let (publisher, ring, material) = try fixture(), oldID = UUID()
        var retired = false
        let descriptor = Darwin.open(publisher.root.appendingPathComponent(".generation-lock").path, O_RDWR | O_CREAT, 0o600)
        #expect(descriptor >= 0)
        #expect(flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        await #expect(throws: (any Error).self) { try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, expectedActive: nil, retiringIDs: [oldID], retire: { _ in retired = true }) }
        #expect(!retired)
        _ = flock(descriptor, LOCK_UN); Darwin.close(descriptor)
        try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, expectedActive: nil, retiringIDs: [oldID], retire: { _ in retired = true })
        #expect(retired)
        await #expect(throws: (any Error).self) { try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, expectedActive: nil, retiringIDs: [], retire: { _ in }) }
        #expect(throws: (any Error).self) { try publisher.active(ordinaryKey: SecurityKeyring.Material.random()) }
        let original = try #require(try publisher.currentBytes())
        var json = try #require(try JSONSerialization.jsonObject(with: original) as? [String: Any]); json["phase"] = "verified"
        try JSONSerialization.data(withJSONObject: json).write(to: publisher.root.appendingPathComponent("active.json"))
        await #expect(throws: (any Error).self) { try await publisher.resume(ordinaryKey: material.ordinary, retire: { _ in Issue.record("Tampered retirement") }) }
    }
    @Test func corruptedVerifiedStageNeverRetiresOldKeyAndMissingSelectorSymlinkFailsClosed() async throws {
        let (publisher, ring, material) = try fixture(), oldID = UUID()
        await #expect(throws: POSIXError.self) {
            try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, expectedActive: nil, retiringIDs: [oldID], retire: { _ in Issue.record("Premature retirement") }) {
                if $0 == .verified { throw POSIXError(.ENOSPC) }
            }
        }
        try Data([0]).write(to: publisher.directory(ring.generationID).appendingPathComponent("complete"))
        await #expect(throws: (any Error).self) { try await publisher.resume(ordinaryKey: material.ordinary, retire: { _ in Issue.record("Corrupt replacement cannot retire source key") }) }
        let pointer = publisher.root.appendingPathComponent("active.json")
        try FileManager.default.removeItem(at: pointer)
        try FileManager.default.createSymbolicLink(at: pointer, withDestinationURL: publisher.root.appendingPathComponent("missing"))
        #expect(throws: (any Error).self) { try publisher.currentBytes() }
    }
    @Test func sealedDocumentPersistsWithoutOrdinaryMetadataOrCleanupAuthority() async throws {
        let (publisher, ring, material) = try fixture()
        var entry = JournalEntry(); entry.body = "SYNTHETIC_SEALED_SECRET"; entry.draft = false
        let sealed = try SealedJournalEntry.seal(ProtectedEntryValue(entry: entry, moods: [], labels: [], vocabulary: []), libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.protected)
        let directory = publisher.root.appendingPathComponent("sealed")
        try JournalGenerationStage.prepare(documents: [.sealed(sealed)], directory: directory, ring: ring, ordinaryKey: material.ordinary, protectedKey: material.protected)
        let documents = try JournalGenerationStage.verify(directory: directory, libraryID: ring.libraryID, generationID: ring.generationID, ordinaryKey: material.ordinary, protectedKey: material.protected)
        #expect(documents == [.sealed(sealed)])
        #expect(throws: (any Error).self) { try AttachmentOwnership.ordinaryLibrary(documents: documents) }
        let reader = try JournalRepository(url: directory.appendingPathComponent("journal.store"), keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary), allowsSave: false)
        guard case .sealed(let reopened) = try reader.documents().first else { Issue.record("Missing sealed document"); return }
        #expect(try reopened.open(expectedEntryID: entry.id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.protected).entry == entry)
        #expect(throws: (any Error).self) { try reopened.open(expectedEntryID: entry.id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.ordinary) }
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            #expect(try Data(contentsOf: file).range(of: Data(entry.body.utf8)) == nil)
        }
    }
}
