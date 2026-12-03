import Foundation

/// Authenticated generation metadata makes consent invalidation survive a crash before UI callbacks run.
struct JournalPrivacyReset: Codable, Equatable, Sendable {
    var personalization: UUID?
    var ownership: UUID?
}
