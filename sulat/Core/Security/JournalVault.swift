import CryptoKit
import Foundation
import Security

/// No passcode is collected. Ordinary entries use an unlocked-device key; protected-entry keys are a later, distinct domain.
struct JournalVault {
    struct Manifest: Codable {
        let version: Int
        let keyID: UUID
        let wrappedKey: Data
        var verified: Bool
        var libraryCreated: Bool
    }
    enum Failure: Error, Equatable { case unsupportedVersion, invalidRecoveryCode, missingKey, keychain(OSStatus), incompleteLibrary, codeNotVerified }
    let directory: URL
    let service: String
    private var manifestURL: URL { directory.appendingPathComponent("vault.json") }
    var storeURL: URL { directory.appendingPathComponent("journal.store") }

    func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path)
        var url = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = false
        try url.setResourceValues(values)
    }
    func manifest() throws -> Manifest? {
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            guard !FileManager.default.fileExists(atPath: storeURL.path) else { throw Failure.incompleteLibrary }
            return nil
        }
        let value = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
        guard value.version == 1 || value.version == 2 else { throw Failure.unsupportedVersion }
        if value.version == 2 && (!value.verified || !value.wrappedKey.isEmpty) { throw Failure.unsupportedVersion }
        if value.libraryCreated && !FileManager.default.fileExists(atPath: storeURL.path) { throw Failure.incompleteLibrary }
        return value
    }
    /// A v2 vault has no recovery wrapper. Commit its manifest only after its device key is stored.
    /// A crash before manifest publication can leave an unused scoped key, never an unreadable journal.
    func enrollOnDevice() throws {
        try prepareDirectory()
        guard try manifest() == nil else { throw Failure.incompleteLibrary }
        let key = SymmetricKey(size: .bits256), id = UUID()
        try saveKey(key.withUnsafeBytes { Data($0) }, id: id, replaceExisting: false)
        try write(Manifest(version: 2, keyID: id, wrappedKey: Data(), verified: true, libraryCreated: false))
    }
    /// Enrollment writes the recoverable wrapper first. Interrupted enrollment asks for the same recovery code.
    func enroll() throws -> String {
        try prepareDirectory()
        guard try manifest() == nil else { throw Failure.incompleteLibrary }
        return try generateEnrollment()
    }
    func restartUnverifiedEnrollment() throws -> String {
        guard let value = try manifest(), !value.verified, !value.libraryCreated,
              !FileManager.default.fileExists(atPath: storeURL.path) else { throw Failure.incompleteLibrary }
        let archive = directory.appendingPathComponent("pending-wrapper-" + UUID().uuidString + ".json")
        try FileManager.default.copyItem(at: manifestURL, to: archive)
        return try generateEnrollment()
    }
    private func generateEnrollment() throws -> String {
        let key = SymmetricKey(size: .bits256)
        let recovery = SymmetricKey(size: .bits256)
        let id = UUID()
        let box = try AES.GCM.seal(key.withUnsafeBytes { Data($0) }, using: recovery, authenticating: aad(id))
        guard let combined = box.combined else { throw Failure.invalidRecoveryCode }
        try write(Manifest(version: 1, keyID: id, wrappedKey: combined, verified: false, libraryCreated: false))
        // Do not store the recovery secret on the device.
        return recovery.withUnsafeBytes { Data($0).base64EncodedString() }
    }
    func recover(code: String) throws -> (UUID, SymmetricKey) {
        guard let value = try manifest() else { throw Failure.incompleteLibrary }
        guard value.version == 1 else { throw Failure.codeNotVerified }
        guard let bytes = Data(base64Encoded: code.trimmingCharacters(in: .whitespacesAndNewlines)), bytes.count == 32 else {
            throw Failure.invalidRecoveryCode
        }
        let raw = try AES.GCM.open(AES.GCM.SealedBox(combined: value.wrappedKey),
                                   using: SymmetricKey(data: bytes), authenticating: aad(value.keyID))
        guard raw.count == 32 else { throw Failure.invalidRecoveryCode }
        return (value.keyID, SymmetricKey(data: raw))
    }
    /// Call only after the library has authenticated with this key. A valid wrapper alone cannot replace a device key.
    func activateRecoveredKey(_ material: (UUID, SymmetricKey)) throws {
        guard var value = try manifest(), value.keyID == material.0,
              FileManager.default.fileExists(atPath: storeURL.path) else { throw Failure.incompleteLibrary }
        try saveKey(material.1.withUnsafeBytes { Data($0) }, id: material.0)
        value.verified = true; value.libraryCreated = true
        try write(value)
    }
    func unlock() throws -> (UUID, SymmetricKey) {
        guard let value = try manifest(), value.verified else { throw Failure.codeNotVerified }
        var query = keyQuery(value.keyID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status != errSecItemNotFound else { throw Failure.missingKey }
        guard status == errSecSuccess, let data = result as? Data, data.count == 32 else { throw Failure.keychain(status) }
        return (value.keyID, SymmetricKey(data: data))
    }
    func markLibraryCreated() throws {
        guard var value = try manifest(), FileManager.default.fileExists(atPath: storeURL.path) else { throw Failure.incompleteLibrary }
        if !value.libraryCreated { value.libraryCreated = true; try write(value) }
    }
    private func write(_ manifest: Manifest) throws {
        try JSONEncoder().encode(manifest).write(to: manifestURL, options: [.atomic, .completeFileProtection])
    }
    private func aad(_ id: UUID) -> Data { Data("sulat.vault/1/\(id.uuidString)".utf8) }
    private func keyQuery(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString, kSecAttrSynchronizable as String: false]
    }
    private func saveKey(_ bytes: Data, id: UUID, replaceExisting: Bool = true) throws {
        let query = keyQuery(id)
        var attributes = query
        attributes[kSecValueData as String] = bytes
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            guard replaceExisting else { throw Failure.keychain(status) }
            // The caller authenticated the library with these bytes; update only this library's item.
            let result = SecItemUpdate(query as CFDictionary, [kSecValueData as String: bytes] as CFDictionary)
            guard result == errSecSuccess else { throw Failure.keychain(result) }
        } else if status != errSecSuccess { throw Failure.keychain(status) }
    }
}
