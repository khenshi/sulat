#if DEBUG && targetEnvironment(simulator)
import Foundation

/// Explicit isolated UI-test backend. Exercises real encrypted storage, but cannot certify device ACLs.
actor SimulatorJournalKeys: JournalKeyAccess {
    let native: DeviceKeyStore
    let service: String
    init(service: String) {
        precondition(service.hasPrefix("khenshi.sulat.journal.tests.") && UUID(uuidString: String(service.suffix(36))) != nil)
        self.service = service; native = DeviceKeyStore(service: service)
    }
    func insert(_ bytes: Data, id: UUID, access: DeviceKeyStore.Access) async throws { try await native.insert(bytes, id: id, access: .unlocked) }
    func read(_ id: UUID, reason: String, interaction: Bool) async throws -> Data {
        try Task.checkCancellation()
        let token = UUID()
        if interaction { await JournalNativeAuthentication.shared.begin(token, service: service) }
        do {
            let data = try await native.read(id, reason: reason, interaction: false)
            try Task.checkCancellation()
            if interaction { await JournalNativeAuthentication.shared.end(token, service: service, success: true) }
            return data
        } catch {
            if interaction { await JournalNativeAuthentication.shared.end(token, service: service, success: false) }
            throw error
        }
    }
    nonisolated func remove(_ id: UUID) throws { try native.remove(id) }
    nonisolated func identities() async throws -> Set<UUID> { try await native.identities() }
}
#endif
