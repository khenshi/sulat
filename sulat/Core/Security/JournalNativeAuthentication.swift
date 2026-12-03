import Foundation
import Observation

/// Only lifecycle information; this is never evidence of authorization or a substitute for a Keychain read.
@MainActor @Observable final class JournalNativeAuthentication {
    static let shared = JournalNativeAuthentication()
    private var operations: [UUID: String] = [:]
    private(set) var successRevision: UInt64 = 0
    private(set) var successfulService = ""
    func begin(_ id: UUID, service: String) { operations[id] = service }
    func end(_ id: UUID, service: String, success: Bool) {
        operations.removeValue(forKey: id)
        if success { successfulService = service; successRevision &+= 1 }
    }
    func isActive(service: String) -> Bool {
        operations.values.contains { $0 == service || $0.hasPrefix(service + ".ownership.") }
    }
}
