import CryptoKit
import Foundation
import LocalAuthentication
import Security
import Testing

/// Synthetic M1 experiments only; no production vault or personal Keychain items are accessed.
struct KeychainValidationTests {
    @Test func deviceOnlyItemSupportsRoundTripUpdateAndMissingKeyDetection() throws {
        let query = fixtureQuery()
        let key = SymmetricKey(size: .bits256)
        let keyBytes = key.withUnsafeBytes { Data($0) }
        let plaintext = Data("synthetic-keychain-fixture".utf8)
        let ciphertext = try #require(AES.GCM.seal(plaintext, using: key).combined)
        var add = query
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        add[kSecValueData as String] = keyBytes
        try #require(SecItemAdd(add as CFDictionary, nil) == errSecSuccess)
        defer { SecItemDelete(query as CFDictionary) }
        #expect(SecItemAdd(add as CFDictionary, nil) == errSecDuplicateItem)

        var read = query
        read[kSecReturnData as String] = true
        read[kSecReturnAttributes as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        try #require(SecItemCopyMatching(read as CFDictionary, &result) == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        let restored = try #require(attributes[kSecValueData as String] as? Data)
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly as String)
        #expect(try AES.GCM.open(AES.GCM.SealedBox(combined: ciphertext), using: SymmetricKey(data: restored)) == plaintext)

        let replacement = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let update = [kSecValueData as String: replacement]
        #expect(SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecSuccess)
        result = nil
        try #require(SecItemCopyMatching(read as CFDictionary, &result) == errSecSuccess)
        let updated = try #require(result as? [String: Any])
        let updatedBytes = try #require(updated[kSecValueData as String] as? Data)
        let replacementMatches = updatedBytes == replacement
        #expect(replacementMatches)
        #expect(throws: (any Error).self) {
            try AES.GCM.open(AES.GCM.SealedBox(combined: ciphertext), using: SymmetricKey(data: updatedBytes))
        }
        #expect(SecItemDelete(query as CFDictionary) == errSecSuccess)
        result = nil
        #expect(SecItemCopyMatching(read as CFDictionary, &result) == errSecItemNotFound)
        #expect(result == nil)
        // Missing local credentials must not modify ciphertext; the separately held key can still recover it.
        #expect(try AES.GCM.open(AES.GCM.SealedBox(combined: ciphertext), using: key) == plaintext)
    }

    @Test func passcodeProtectedItemRejectsReadWithoutAuthentication() throws {
        let query = fixtureQuery()
        var error: Unmanaged<CFError>?
        let access = try #require(SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .devicePasscode, &error))
        var add = query
        add[kSecAttrAccessControl as String] = access
        add[kSecValueData as String] = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        try #require(SecItemAdd(add as CFDictionary, nil) == errSecSuccess)
        defer { SecItemDelete(query as CFDictionary) }

        let context = LAContext()
        context.interactionNotAllowed = true
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        read[kSecUseAuthenticationContext as String] = context
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(read as CFDictionary, &result) == errSecInteractionNotAllowed)
        #expect(result == nil)
        context.invalidate()
        // Delete only the item created by this test. Device passcode/settings are never modified.
        #expect(SecItemDelete(query as CFDictionary) == errSecSuccess)
    }

    @Test func serializedRecoveryCodeRestoresCiphertextAfterDeviceItemLoss() throws {
        let query = fixtureQuery()
        defer { SecItemDelete(query as CFDictionary) }
        let vaultID = Data(UUID().uuidString.utf8)
        let entryID = Data(UUID().uuidString.utf8)
        let plaintext = Data("synthetic-recovery-after-key-loss".utf8)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("encrypted-fixture")

        // Return only the exportable recovery artifacts, not the original vault key.
        func prepare() throws -> (code: String, wrapper: Data) {
            let vault = SymmetricKey(size: .bits256)
            let recovery = SymmetricKey(size: .bits256)
            var add = query
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
            add[kSecValueData as String] = vault.withUnsafeBytes { Data($0) }
            try #require(SecItemAdd(add as CFDictionary, nil) == errSecSuccess)
            let ciphertext = try #require(AES.GCM.seal(plaintext, using: vault, authenticating: entryID).combined)
            try ciphertext.write(to: url, options: [.atomic, .completeFileProtection])
            let wrapper = try #require(AES.GCM.seal(vault.withUnsafeBytes { Data($0) },
                                                    using: recovery, authenticating: vaultID).combined)
            return (recovery.withUnsafeBytes { Data($0).base64EncodedString() }, wrapper)
        }

        let artifacts = try prepare()
        let savedCiphertext = try Data(contentsOf: url)
        #expect(SecItemDelete(query as CFDictionary) == errSecSuccess)
        var read = query
        read[kSecReturnData as String] = true
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(read as CFDictionary, &result) == errSecItemNotFound)
        #expect(result == nil)
        let recoveryBytes = try #require(Data(base64Encoded: artifacts.code))
        #expect(recoveryBytes.count == 32)
        let recoveredVault = try AES.GCM.open(AES.GCM.SealedBox(combined: artifacts.wrapper),
                                             using: SymmetricKey(data: recoveryBytes), authenticating: vaultID)
        #expect(try AES.GCM.open(AES.GCM.SealedBox(combined: savedCiphertext),
                                using: SymmetricKey(data: recoveredVault), authenticating: entryID) == plaintext)
        #expect(throws: (any Error).self) {
            try AES.GCM.open(AES.GCM.SealedBox(combined: artifacts.wrapper),
                             using: SymmetricKey(size: .bits256), authenticating: vaultID)
        }
        #expect(try Data(contentsOf: url) == savedCiphertext)
        // Base64 is a disposable experiment format, not an approved recovery-code UX or backup format.
    }

    private func fixtureQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "sulat.m1.validation." + UUID().uuidString,
         kSecAttrAccount as String: "synthetic-fixture",
         kSecAttrSynchronizable as String: false]
    }
}
