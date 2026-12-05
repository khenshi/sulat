import CryptoKit
import Foundation
import Testing
@testable import sulat

struct JournalCipherTests {
    @Test func encodedEnvelopeRoundTripsWithFreshNonces() throws {
        let entry = UUID(), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let fixture = Data("synthetic cipher fixture".utf8)
        let first = try JournalCipher.seal(fixture, entryID: entry, keyID: keyID, key: key)
        let second = try JournalCipher.seal(fixture, entryID: entry, keyID: keyID, key: key)
        #expect(first.ciphertext != second.ciphertext)
        let reopened = try JSONDecoder().decode(EncryptedJournalPayload.self, from: JSONEncoder().encode(first))
        #expect(try JournalCipher.open(reopened, entryID: entry, keyID: keyID, key: key) == fixture)
    }

    @Test func mismatchedIdentityVersionAndKeyFailClosed() throws {
        let entry = UUID(), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let payload = try JournalCipher.seal(Data([1, 2, 3]), entryID: entry, keyID: keyID, key: key)
        #expect(throws: (any Error).self) { try JournalCipher.open(payload, entryID: UUID(), keyID: keyID, key: key) }
        #expect(throws: (any Error).self) { try JournalCipher.open(payload, entryID: entry, keyID: UUID(), key: key) }
        #expect(throws: (any Error).self) {
            try JournalCipher.open(payload, entryID: entry, keyID: keyID, key: SymmetricKey(size: .bits256))
        }
        let newer = EncryptedJournalPayload(formatVersion: 2, entryID: entry, keyID: keyID, ciphertext: payload.ciphertext)
        #expect(throws: (any Error).self) { try JournalCipher.open(newer, entryID: entry, keyID: keyID, key: key) }
        // Rewriting the unencrypted identity fields cannot rebind authenticated ciphertext.
        let other = UUID()
        let rebound = EncryptedJournalPayload(formatVersion: 1, entryID: other, keyID: keyID, ciphertext: payload.ciphertext)
        #expect(throws: (any Error).self) { try JournalCipher.open(rebound, entryID: other, keyID: keyID, key: key) }
    }

    @Test func alteredOrTruncatedCiphertextFailsClosed() throws {
        let entry = UUID(), keyID = UUID(), key = SymmetricKey(size: .bits256)
        let original = try JournalCipher.seal(Data([1, 2, 3]), entryID: entry, keyID: keyID, key: key)
        var bytes = original.ciphertext
        bytes[bytes.count - 1] ^= 1
        for invalid in [bytes, Data(original.ciphertext.prefix(10))] {
            let changed = EncryptedJournalPayload(formatVersion: 1, entryID: entry, keyID: keyID, ciphertext: invalid)
            #expect(throws: (any Error).self) { try JournalCipher.open(changed, entryID: entry, keyID: keyID, key: key) }
        }
    }
}
