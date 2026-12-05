import CryptoKit
import Foundation
import Testing
import Security
@testable import sulat

struct M7KeyringTests {
    @Test func frozenVersionTwoKeyringRemainsReadable() throws {
        // Synthetic fixed keys; this serialized fixture must not be regenerated to hide a compatibility regression.
        let json = #"{"generationID":"B6C6A0C0-9DC0-4CDF-B0F3-1C755C16B086","recoveryWrapper":"DeKtAzIcL\/ZZJYLfKHzrORMrW2wWP2crUhO28Of7fvZr9lBYcbY1jBVMwN2X+dueRHrV6\/YskvdgoFAd","ordinaryWrapper":"yvmG8VRdZMkqSXEyJaVQdB9ufXe582AK1T1bKT9H6rH+LIFPDFlp9QwUu9PjF2JavStG8AU+7zW+Q0+f","protectedWrapper":"Ky5bBX9oi0j9RYTSqRKPbkcatTHrMaLHPUCFg3d8hW0\/ebombV2RdGgVo5u4YpJ2KKj5cSfqidMkg6jy","version":2,"protectedID":"DCD6714A-6B24-4CEF-B0E1-EB2A9EBE957A","authentication":"PWAM4WVKLLqkF0ZO1jZHU84FXYCKolxFjQMV0w==","policy":{"biometrics":false,"idleSeconds":300,"appLock":true},"ordinaryID":"1D16BC9E-0774-40D7-9D02-D6E8341B5B7C","libraryID":"AABBCCDD-0000-4000-8000-000000000007","maintenanceID":"BA6196A9-7271-4374-98AC-59833DB5E1B3"}"#
        let ring = try JSONDecoder().decode(SecurityKeyring.self, from: Data(json.utf8))
        let recovered = try ring.recover(code: Data(repeating: 68, count: 32).base64EncodedString())
        let matches = recovered.ordinary == Data(repeating: 17, count: 32) && recovered.protected == Data(repeating: 34, count: 32) && recovered.maintenance == Data(repeating: 51, count: 32)
        #expect(matches)
        #expect(ring.policy.appLock && !ring.policy.biometrics && ring.policy.idleSeconds == 300)
    }
    @Test func recoveryAuthenticatesEveryKeyAndPolicyWithoutPersistingSecret() throws {
        let code = SecurityKeyring.newRecoveryCode(), keys = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: keys)
        let encoded = try JSONEncoder().encode(ring)
        #expect(!String(decoding: encoded, as: UTF8.self).contains(code))
        let restored = try JSONDecoder().decode(SecurityKeyring.self, from: encoded)
        let recovered = try restored.recover(code: code)
        let same = recovered.ordinary == keys.ordinary && recovered.protected == keys.protected && recovered.maintenance == keys.maintenance
        #expect(same)
        try restored.verify(ordinaryKey: keys.ordinary)
        #expect(throws: (any Error).self) { _ = try restored.recover(code: SecurityKeyring.newRecoveryCode()) }
    }
    @Test func identityRolePolicyAndCiphertextSubstitutionFailClosed() throws {
        let code = SecurityKeyring.newRecoveryCode(), keys = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: keys)
        let original = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ring)) as! [String: Any]
        for field in ["libraryID", "generationID", "ordinaryID", "protectedID", "maintenanceID"] {
            var changed = original; changed[field] = UUID().uuidString
            let candidate = try JSONDecoder().decode(SecurityKeyring.self, from: JSONSerialization.data(withJSONObject: changed))
            #expect(throws: (any Error).self) { _ = try candidate.recover(code: code) }
        }
        var swapped = original; swapped["ordinaryWrapper"] = original["protectedWrapper"]
        let substituted = try JSONDecoder().decode(SecurityKeyring.self, from: JSONSerialization.data(withJSONObject: swapped))
        #expect(throws: (any Error).self) { _ = try substituted.recover(code: code) }
        var altered = original; altered["policy"] = ["appLock": true, "biometrics": true, "idleSeconds": 300]
        let modified = try JSONDecoder().decode(SecurityKeyring.self, from: JSONSerialization.data(withJSONObject: altered))
        #expect(throws: (any Error).self) { try modified.verify(ordinaryKey: keys.ordinary) }
        var tag = ring.authentication; tag[tag.startIndex] ^= 1
        altered = original; altered["authentication"] = tag.base64EncodedString()
        let tampered = try JSONDecoder().decode(SecurityKeyring.self, from: JSONSerialization.data(withJSONObject: altered))
        #expect(throws: (any Error).self) { _ = try tampered.recover(code: code) }
    }
    @Test func ordinaryKeyNeverOpensProtectedDomainAndRecoveryRotationChangesAllRoots() throws {
        let library = UUID(), oldCode = SecurityKeyring.newRecoveryCode(), oldKeys = SecurityKeyring.Material()
        let old = try SecurityKeyring.create(libraryID: library, policy: JournalSecurityPolicy(), recoveryCode: oldCode, material: oldKeys)
        #expect(throws: (any Error).self) { _ = try old.unwrap(maintenance: oldKeys.ordinary) }
        let newCode = SecurityKeyring.newRecoveryCode(), newKeys = SecurityKeyring.Material()
        let new = try SecurityKeyring.create(libraryID: library, policy: JournalSecurityPolicy(), recoveryCode: newCode, material: newKeys)
        #expect(throws: (any Error).self) { _ = try new.recover(code: oldCode) }
        #expect(throws: (any Error).self) { _ = try new.unwrap(maintenance: oldKeys.maintenance) }
        let marker = Data("synthetic-new-key-generation".utf8)
        let ciphertext = try SecurityKeyring.seal(marker, key: newKeys.protected, aad: Data("synthetic-domain".utf8))
        #expect(throws: (any Error).self) { _ = try SecurityKeyring.open(ciphertext, key: oldKeys.protected, aad: Data("synthetic-domain".utf8)) }
        let recovered = try new.recover(code: newCode)
        #expect(try SecurityKeyring.open(ciphertext, key: recovered.protected, aad: Data("synthetic-domain".utf8)) == marker)
    }
    @Test func ordinaryGenerationAdvanceKeepsRecoveryWithoutSecretAndAuthenticatesRootBinding() throws {
        let code = SecurityKeyring.newRecoveryCode(), keys = SecurityKeyring.Material()
        let original = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: keys)
        let (next, material) = try original.advancingOrdinaryKey(maintenance: keys.maintenance)
        let (third, thirdKeys) = try next.advancingOrdinaryKey(maintenance: keys.maintenance)
        let recovered = try third.recover(code: code)
        let matches = recovered.ordinary == thirdKeys.ordinary && recovered.protected == keys.protected && material.ordinary != keys.ordinary
        #expect(matches)
        #expect(next.recoveryWrapper == original.recoveryWrapper && third.recoveryWrapper == original.recoveryWrapper)
        #expect(next.ordinaryID != original.ordinaryID && next.protectedID == original.protectedID)
        #expect(throws: (any Error).self) { try next.verify(ordinaryKey: keys.ordinary) }
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(next)) as! [String: Any]
        json["recoveryGenerationID"] = UUID().uuidString
        let altered = try JSONDecoder().decode(SecurityKeyring.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(throws: (any Error).self) { _ = try altered.recover(code: code) }
    }
    @Test func invalidVersionsKeysAndUnboundedCodesAreRejected() throws {
        #expect(throws: (any Error).self) { _ = try SecurityKeyring.recoveryKey(String(repeating: "A", count: 129)) }
        #expect(throws: (any Error).self) { _ = try SecurityKeyring.recoveryKey("not a recovery code") }
        #expect(throws: (any Error).self) { try SecurityKeyring.Material(ordinary: Data(), protected: Data(), maintenance: Data()).validate() }
        var policy = JournalSecurityPolicy(); policy.idleSeconds = 0
        #expect(throws: (any Error).self) { try policy.validate() }
    }
}

@MainActor struct M7AuthorizationTests {
    @Test func appEntryAndExportAreIndependentAndExpiredGrantsFail() {
        var instant = ContinuousClock().now
        let auth = JournalAuthorization(now: { instant }), id = UUID()
        let app = auth.begin(.app); #expect(auth.complete(app, seconds: 60))
        #expect(auth.permits(.app)); #expect(!auth.permits(.entry(id)))
        let entry = auth.begin(.entry(id)); #expect(auth.complete(entry, seconds: 60))
        #expect(auth.permits(.entry(id))); #expect(!auth.permits(.export(.init(ids: [id], format: .pdf, revision: 1))))
        #expect(!auth.permits(.entry(UUID())))
        instant = instant.advanced(by: .seconds(60))
        #expect(!auth.permits(.app) && !auth.permits(.entry(id)))
    }
    @Test func exportGrantBindsFormatFieldsSelectionAndRevision() {
        let auth = JournalAuthorization()
        let selected = JournalAuthorization.Export(ids: [UUID()], format: .pdf, revision: 4)
        let request = auth.begin(.export(selected)); #expect(auth.complete(request, seconds: 60))
        #expect(auth.permits(.export(selected)))
        var changed = selected; changed.format = .markdown; #expect(!auth.permits(.export(changed)))
        changed = selected; changed.attachments = true; #expect(!auth.permits(.export(changed)))
        changed = selected; changed.tags = true; #expect(!auth.permits(.export(changed)))
        changed = selected; changed.location = true; #expect(!auth.permits(.export(changed)))
        changed = selected; changed.coordinates = true; #expect(!auth.permits(.export(changed)))
        changed = selected; changed.revision += 1; #expect(!auth.permits(.export(changed)))
        changed = selected; changed.ids = [UUID()]; #expect(!auth.permits(.export(changed)))
    }
    @Test func revocationRejectsLateOrReplayedAuthorization() {
        let auth = JournalAuthorization()
        let late = auth.begin(.backup); auth.revoke()
        #expect(!auth.complete(late, seconds: 60) && !auth.permits(.backup))
        let fresh = auth.begin(.maintenance)
        let forged = JournalAuthorization.Request(id: fresh.id, epoch: fresh.epoch, purpose: .backup)
        #expect(!auth.complete(forged, seconds: 60))
        #expect(!auth.complete(fresh, seconds: 3600))
        #expect(auth.complete(fresh, seconds: 60))
        #expect(!auth.complete(fresh, seconds: 60))
        auth.revoke(); #expect(!auth.permits(.maintenance))
        let cancelled = auth.begin(.restore); auth.cancel(cancelled)
        #expect(!auth.complete(cancelled, seconds: 60))
    }
}

/// Physical-device probes only. Every item belongs to this test's random namespace; no owner key is touched.
struct M7DeviceSecurityTests {
    @Test func devicePasscodeACLRejectsUnattendedReadAndDuplicateInsertion() async throws {
        let store = DeviceKeyStore(service: "sulat.m7.validation." + UUID().uuidString), id = UUID()
        let bytes = SecurityKeyring.Material.random()
        try await store.insert(bytes, id: id, access: .passcode)
        do {
            do { _ = try await store.read(id, reason: "Validate synthetic journal protection", interaction: false); Issue.record("Unattended protected read unexpectedly succeeded") }
            catch DeviceKeyStore.Failure.keychain(let status) { #expect(status == errSecInteractionNotAllowed) }
            do { try await store.insert(bytes, id: id, access: .unlocked); Issue.record("An existing protected key was overwritten") }
            catch DeviceKeyStore.Failure.keychain(let status) { #expect(status == errSecDuplicateItem) }
            try store.remove(id)
        } catch { try? store.remove(id); throw error }
        let unrelated = DeviceKeyStore(service: "sulat.m7.unrelated." + UUID().uuidString), unrelatedID = UUID()
        try await unrelated.insert(bytes, id: unrelatedID, access: .unlocked)
        defer { try? unrelated.remove(unrelatedID) }
        try await store.insert(bytes, id: id, access: .passcode)
        try await store.removeAll()
        do { _ = try await store.read(id, reason: "Verify synthetic deletion", interaction: false); Issue.record("Scoped deletion left a key") }
        catch DeviceKeyStore.Failure.keychain(let status) { #expect(status == errSecItemNotFound) }
        let preserved = try await unrelated.read(unrelatedID, reason: "Verify unrelated namespace", interaction: false)
        #expect(preserved == bytes)
    }
}

struct M7ProtectedEntryTests {
    @Test func allPrivateEntryMoodLabelAndMediaDescriptorsStayInsideProtectedCiphertext() throws {
        let library = UUID(), rootID = UUID(), key = SecurityKeyring.Material.random()
        var entry = JournalEntry(); entry.body = "synthetic-private-entry-body"; entry.draft = false
        let category = JournalLabel(name: "synthetic-private-category", isTag: false)
        let emotion = MoodLabel(name: "synthetic-private-emotion-label", activity: false)
        entry.categoryID = category.id
        var media = JournalAttachment(kind: .document, name: "synthetic-private-file.pdf", type: "com.adobe.pdf", size: 17)
        media.objectID = UUID(); media.key = SecurityKeyring.Material.random(); entry.attachments = [media]
        var mood = MoodCheckIn(level: 2); mood.entryID = entry.id; mood.note = "synthetic-private-emotion-note"; mood.emotionIDs = [emotion.id]
        let value = ProtectedEntryValue(entry: entry, moods: [mood], labels: [category], vocabulary: [emotion])
        let sealed = try SealedJournalEntry.seal(value, libraryID: library, protectedKeyID: rootID, protectedKey: key)
        let bytes = try JSONEncoder().encode(sealed)
        #expect(!String(decoding: bytes, as: UTF8.self).contains(entry.body))
        #expect(!String(decoding: bytes, as: UTF8.self).contains(mood.note))
        for marker in [category.name, emotion.name, media.name, media.objectID!.uuidString, media.key!.base64EncodedString()] {
            #expect(!String(decoding: bytes, as: UTF8.self).contains(marker))
        }
        let restored = try JSONDecoder().decode(SealedJournalEntry.self, from: bytes).open(expectedEntryID: entry.id, libraryID: library, protectedKeyID: rootID, protectedKey: key)
        #expect(restored.entry == entry && restored.moods == [mood])
        #expect(throws: (any Error).self) { _ = try sealed.open(expectedEntryID: UUID(), libraryID: library, protectedKeyID: rootID, protectedKey: key) }
        #expect(throws: (any Error).self) { _ = try sealed.open(expectedEntryID: entry.id, libraryID: UUID(), protectedKeyID: rootID, protectedKey: key) }
        #expect(throws: (any Error).self) { _ = try sealed.open(expectedEntryID: entry.id, libraryID: library, protectedKeyID: UUID(), protectedKey: key) }
        #expect(throws: (any Error).self) { _ = try sealed.open(expectedEntryID: entry.id, libraryID: library, protectedKeyID: rootID, protectedKey: SecurityKeyring.Material.random()) }
    }
    @Test func ordinaryKeyRotationDoesNotRequireDecryptionOfAnUnchangedProtectedEntry() throws {
        let keys = SecurityKeyring.Material(), code = SecurityKeyring.newRecoveryCode()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: code, material: keys)
        var entry = JournalEntry(); entry.body = "synthetic-independent-protected-domain"
        let value = ProtectedEntryValue(entry: entry, moods: [], labels: [], vocabulary: [])
        let sealed = try SealedJournalEntry.seal(value, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: keys.protected)
        let (next, material) = try ring.advancingOrdinaryKey(maintenance: keys.maintenance)
        #expect(throws: (any Error).self) { _ = try sealed.open(expectedEntryID: entry.id, libraryID: next.libraryID, protectedKeyID: next.protectedID, protectedKey: material.ordinary) }
        let opened = try sealed.open(expectedEntryID: entry.id, libraryID: next.libraryID, protectedKeyID: next.protectedID, protectedKey: material.protected)
        #expect(opened.entry == entry)
    }
    @Test func privateMoodCardinalityAndCiphertextTamperingFail() throws {
        let library = UUID(), rootID = UUID(), key = SecurityKeyring.Material.random()
        let entry = JournalEntry()
        let unrelated = ProtectedEntryValue(entry: entry, moods: [MoodCheckIn(level: 3)], labels: [], vocabulary: [])
        #expect(throws: (any Error).self) { try unrelated.validate() }
        let value = ProtectedEntryValue(entry: entry, moods: [], labels: [], vocabulary: [])
        let sealed = try SealedJournalEntry.seal(value, libraryID: library, protectedKeyID: rootID, protectedKey: key)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sealed)) as! [String: Any]
        json["contentGenerationID"] = UUID().uuidString
        let changed = try JSONDecoder().decode(SealedJournalEntry.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(throws: (any Error).self) { _ = try changed.open(expectedEntryID: entry.id, libraryID: library, protectedKeyID: rootID, protectedKey: key) }
    }
}
