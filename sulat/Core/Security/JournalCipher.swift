import CryptoKit
import Foundation

struct EncryptedJournalPayload: Codable, Equatable, Sendable {
    let formatVersion: Int
    let entryID: UUID
    let keyID: UUID
    let ciphertext: Data
}

enum JournalCipher {
    enum Failure: Error { case unsupportedVersion, identityMismatch }

    static func seal(_ plaintext: Data, entryID: UUID, keyID: UUID,
                     key: SymmetricKey) throws -> EncryptedJournalPayload {
        let box = try AES.GCM.seal(plaintext, using: key,
                                  authenticating: identity(entryID: entryID, keyID: keyID))
        guard let combined = box.combined else { throw CryptoKitError.incorrectParameterSize }
        return EncryptedJournalPayload(formatVersion: 1, entryID: entryID,
                                       keyID: keyID, ciphertext: combined)
    }

    static func open(_ payload: EncryptedJournalPayload, entryID: UUID,
                     keyID: UUID, key: SymmetricKey) throws -> Data {
        guard payload.formatVersion == 1 else { throw Failure.unsupportedVersion }
        guard payload.entryID == entryID, payload.keyID == keyID else { throw Failure.identityMismatch }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: payload.ciphertext), using: key,
                                authenticating: identity(entryID: entryID, keyID: keyID))
    }

    private static func identity(entryID: UUID, keyID: UUID) -> Data {
        Data("sulat.entry/1/\(entryID.uuidString)/\(keyID.uuidString)".utf8)
    }
}
