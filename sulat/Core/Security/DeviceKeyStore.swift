import Foundation
import LocalAuthentication
import Security

protocol JournalKeyAccess: Sendable {
    func insert(_ bytes: Data, id: UUID, access: DeviceKeyStore.Access) async throws
    func read(_ id: UUID, reason: String, interaction: Bool) async throws -> Data
    nonisolated func remove(_ id: UUID) throws
    nonisolated func identities() async throws -> Set<UUID>
    nonisolated func removeAll() async throws
}

extension JournalKeyAccess {
    nonisolated func removeAll() async throws { for id in try await identities() { try Task.checkCancellation(); try remove(id) } }
}

/// Each read creates its own context. No app-unlock context is shared with protected-entry or maintenance reads.
actor DeviceKeyStore: JournalKeyAccess {
    enum Access: Sendable { case unlocked, passcode, userPresence }
    enum Failure: Error { case keychain(OSStatus), invalidKey, accessControl }
    let service: String
    init(service: String) { self.service = service }
    nonisolated private func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString, kSecAttrSynchronizable as String: false]
    }
    func insert(_ bytes: Data, id: UUID, access: Access) throws {
        guard bytes.count == 32 else { throw Failure.invalidKey }
        var value = query(id); value[kSecValueData as String] = bytes
        if case .unlocked = access { value[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly }
        else {
            var error: Unmanaged<CFError>?
            let flags: SecAccessControlCreateFlags = access == .passcode ? .devicePasscode : .userPresence
            guard let control = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, flags, &error) else { throw Failure.accessControl }
            value[kSecAttrAccessControl as String] = control
        }
        // Never update an existing key implicitly; a policy change uses a new verified key generation.
        let status = SecItemAdd(value as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
    }
    nonisolated func read(_ id: UUID, reason: String, interaction: Bool = true) async throws -> Data {
        guard case .key(let bytes) = try await perform(id: id, reason: reason, interaction: interaction) else { throw Failure.invalidKey }
        return bytes
    }
    nonisolated func identities() async throws -> Set<UUID> {
        guard case .identities(let ids) = try await perform(id: nil, reason: "Authorize replacement of your local journal", interaction: true) else { throw Failure.invalidKey }
        return ids
    }
    nonisolated private func perform(id: UUID?, reason: String, interaction: Bool) async throws -> DeviceKeyResult {
        guard !reason.isEmpty else { throw Failure.accessControl }
        let operation = DeviceKeyRead(service: service, id: id, reason: reason, interaction: interaction)
        let authenticationID = UUID()
        if interaction { await JournalNativeAuthentication.shared.begin(authenticationID, service: service) }
        do {
            let result = try await withTaskCancellationHandler {
                try Task.checkCancellation()
                let value: DeviceKeyResult = try await withCheckedThrowingContinuation { continuation in operation.start(continuation) }
                try Task.checkCancellation(); return value
            } onCancel: { operation.cancel() }
            if interaction { await JournalNativeAuthentication.shared.end(authenticationID, service: service, success: true) }
            return result
        } catch {
            if interaction { await JournalNativeAuthentication.shared.end(authenticationID, service: service, success: false) }
            throw error
        }
    }
    nonisolated func removeAll() async throws {
        try Task.checkCancellation()
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrSynchronizable as String: false]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain(status) }
    }
    nonisolated func remove(_ id: UUID) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain(status) }
    }
}

/// One immutable LAContext is used only by its Keychain read and invalidate(). The lock protects cancellation;
/// LAContext.invalidate is the framework's mechanism for terminating an in-flight authentication.
private enum DeviceKeyResult: Sendable { case key(Data), identities(Set<UUID>) }

private final class DeviceKeyRead: @unchecked Sendable {
    private let context = LAContext()
    private let service: String
    private let id: UUID?
    private let lock = NSLock()
    private var cancelled = false
    init(service: String, id: UUID?, reason: String, interaction: Bool) {
        self.service = service; self.id = id
        context.localizedReason = reason; context.interactionNotAllowed = !interaction
        context.touchIDAuthenticationAllowableReuseDuration = 0
    }
    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
        context.invalidate()
    }
    func start(_ continuation: CheckedContinuation<DeviceKeyResult, any Error>) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            defer { context.invalidate() }
            var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service, kSecAttrSynchronizable as String: false]
            if let id {
                query[kSecAttrAccount as String] = id.uuidString; query[kSecReturnData as String] = true
                query[kSecMatchLimit as String] = kSecMatchLimitOne
            } else {
                query[kSecReturnAttributes as String] = true; query[kSecMatchLimit as String] = kSecMatchLimitAll
            }
            query[kSecUseAuthenticationContext as String] = context
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            lock.lock(); let wasCancelled = cancelled; lock.unlock()
            if wasCancelled { continuation.resume(throwing: CancellationError()) }
            else if id == nil && status == errSecItemNotFound { continuation.resume(returning: .identities([])) }
            else if status != errSecSuccess { continuation.resume(throwing: DeviceKeyStore.Failure.keychain(status)) }
            else if id != nil, let bytes = result as? Data, bytes.count == 32 { continuation.resume(returning: .key(bytes)) }
            else if id == nil, let values = result as? [[String: Any]], values.count <= 256 {
                let ids = values.compactMap { ($0[kSecAttrAccount as String] as? String).flatMap(UUID.init(uuidString:)) }
                if Set(ids).count == values.count { continuation.resume(returning: .identities(Set(ids))) }
                else { continuation.resume(throwing: DeviceKeyStore.Failure.invalidKey) }
            }
            else { continuation.resume(throwing: DeviceKeyStore.Failure.invalidKey) }
        }
    }
}
