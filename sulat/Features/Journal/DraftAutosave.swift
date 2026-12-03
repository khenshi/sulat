import Foundation

@MainActor final class DraftAutosave {
    private var pending: Task<Void, Never>?
    private let wait: @Sendable () async throws -> Void
    init(wait: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .milliseconds(750)) }) {
        self.wait = wait
    }
    func schedule(_ save: @escaping @MainActor () -> Void) {
        pending?.cancel()
        pending = Task {
            do {
                try await wait()
                try Task.checkCancellation()
                save()
            } catch { /* Cancellation leaves the last successful revision intact. */ }
        }
    }
    func cancel() { pending?.cancel(); pending = nil }
}
