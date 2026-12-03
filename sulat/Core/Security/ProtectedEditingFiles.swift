import Foundation

enum ProtectedEditingFiles {
    private static var root: URL { URL.temporaryDirectory.appendingPathComponent("SulatProtectedEditors", isDirectory: true) }
    static func create() throws -> URL {
        let url = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var excluded = url; var values = URLResourceValues(); values.isExcludedFromBackup = true
        try excluded.setResourceValues(values)
        return url
    }
    /// Startup only: SwiftData may retain open descriptors until the old process ends.
    static func clearAtLaunch() { try? FileManager.default.removeItem(at: root) }
}
