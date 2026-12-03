import Foundation

enum JournalTransferFiles {
    static var root: URL { URL.temporaryDirectory.appendingPathComponent("SulatTransfers", isDirectory: true) }
    static func create() throws -> URL {
        let url = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var excluded = url; try excluded.setResourceValues(values)
        return url
    }
    static func remove(_ url: URL) throws {
        guard url.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL,
              UUID(uuidString: url.lastPathComponent)?.uuidString == url.lastPathComponent else { throw CocoaError(.fileWriteInvalidFileName) }
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
    static func clearAtLaunch() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }
}
