#if DEBUG && !targetEnvironment(simulator)
import Foundation
import Observation
import UIKit

/// Explicit test surface only. Reads one owned synthetic Complete-protected file, never journal records.
@MainActor @Observable final class M7ProtectedDataProbe {
    static let shared = M7ProtectedDataProbe()
    private(set) var status = "Physical lock check not started."
    private var task: Task<Void, Never>?
    private var background: UIBackgroundTaskIdentifier = .invalid
    func start() {
        guard task == nil else { return }
        let folder = URL.temporaryDirectory.appendingPathComponent("SulatPhysicalProbe-" + UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
            var excluded = folder; var values = URLResourceValues(); values.isExcludedFromBackup = true; try excluded.setResourceValues(values)
            let file = folder.appendingPathComponent("synthetic.bin"), expected = Data([19, 37, 61])
            try expected.write(to: file, options: [.atomic, .completeFileProtection])
            guard try Data(contentsOf: file) == expected else { throw CocoaError(.fileReadCorruptFile) }
            background = UIApplication.shared.beginBackgroundTask(withName: "Synthetic file protection check") { [weak self] in
                Task { @MainActor in self?.task?.cancel() }
            }
            guard background != .invalid else { throw CocoaError(.fileReadUnknown) }
            status = "Lock the iPhone now for 20 seconds, then unlock it."
            task = Task {
                defer {
                    try? FileManager.default.removeItem(at: folder)
                    if background != .invalid { UIApplication.shared.endBackgroundTask(background); background = .invalid }
                    task = nil
                }
                do {
                    let deadline = ContinuousClock().now.advanced(by: .seconds(28))
                    while ContinuousClock().now < deadline {
                        try await Task.sleep(for: .milliseconds(250))
                        if !UIApplication.shared.isProtectedDataAvailable {
                            do {
                                _ = try Data(contentsOf: file)
                                status = "FAILED: synthetic file remained readable while protected data was unavailable."
                            } catch { status = "Protected-data loss denied synthetic file access." }
                            return
                        }
                    }
                    status = "Physical lock check incomplete: no protected-data loss observed."
                } catch { status = "Physical lock check cancelled or background time expired." }
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            if background != .invalid { UIApplication.shared.endBackgroundTask(background); background = .invalid }
            status = "Physical lock check could not start."
        }
    }
}
#endif
