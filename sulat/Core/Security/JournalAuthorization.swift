import Foundation
import Observation

@MainActor @Observable
final class JournalAuthorization {
    struct Export: Equatable, Sendable {
        enum Format: String, CaseIterable, Sendable { case pdf, markdown, text }
        var ids: Set<UUID>
        var format: Format
        var attachments = false
        var tags = false
        var location = false
        var coordinates = false
        var revision: Int
    }
    enum Purpose: Equatable, Sendable {
        case app
        case entry(UUID)
        case export(Export)
        case maintenance, backup, restore
    }
    struct Request: Equatable, Sendable {
        let id: UUID
        let epoch: UInt64
        let purpose: Purpose
    }
    private(set) var epoch: UInt64 = 0
    private var requests: [UUID: Purpose] = [:]
    private var grants: [UUID: (purpose: Purpose, until: ContinuousClock.Instant)] = [:]
    private let now: @MainActor () -> ContinuousClock.Instant
    init(now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock().now }) { self.now = now }
    func begin(_ purpose: Purpose) -> Request {
        let request = Request(id: UUID(), epoch: epoch, purpose: purpose)
        requests[request.id] = purpose; return request
    }
    /// Call only after the native key operation succeeds. This grant never substitutes for Keychain enforcement.
    func complete(_ request: Request, seconds: TimeInterval) -> Bool {
        guard request.epoch == epoch, requests[request.id] == request.purpose, [60.0, 300.0].contains(seconds) else { return false }
        requests.removeValue(forKey: request.id)
        let instant = now()
        grants = grants.filter { $0.value.until > instant && $0.value.purpose != request.purpose }
        grants[request.id] = (request.purpose, now().advanced(by: .seconds(seconds))); return true
    }
    func permits(_ purpose: Purpose) -> Bool {
        grants.values.contains { $0.purpose == purpose && $0.until > now() }
    }
    func touch(_ purpose: Purpose, seconds: TimeInterval) {
        guard [60.0, 300.0].contains(seconds) else { return }
        let instant = now()
        grants = grants.filter { $0.value.until > instant }
        for (id, grant) in grants where grant.purpose == purpose && grant.until > instant {
            grants[id] = (purpose, instant.advanced(by: .seconds(seconds)))
        }
    }
    func cancel(_ request: Request) { requests.removeValue(forKey: request.id); grants.removeValue(forKey: request.id) }
    func revoke() { epoch &+= 1; requests.removeAll(); grants.removeAll() }
}
