import Foundation

enum JournalPreviewCleanup {
    /// Removes only owned plaintext caches; encrypted records, objects and receipts are never targets.
    static func clear(library: URL) throws {
        guard library.standardizedFileURL.path == library.resolvingSymlinksInPath().path else { throw AttachmentStore.Failure.invalid }
        let staging = library.appendingPathComponent("security-staging")
        if FileManager.default.fileExists(atPath: staging.path) {
            guard staging.standardizedFileURL.path == staging.resolvingSymlinksInPath().path else { throw AttachmentStore.Failure.invalid }
            try FileManager.default.removeItem(at: staging)
        }
        var roots = [library]
        let generations = library.appendingPathComponent("generations")
        if FileManager.default.fileExists(atPath: generations.path) {
            guard generations.standardizedFileURL.path == generations.resolvingSymlinksInPath().path else { throw AttachmentStore.Failure.invalid }
            for generation in try FileManager.default.contentsOfDirectory(at: generations, includingPropertiesForKeys: nil) {
                guard UUID(uuidString: generation.lastPathComponent)?.uuidString == generation.lastPathComponent,
                      generation.standardizedFileURL.path == generation.resolvingSymlinksInPath().path else { throw AttachmentStore.Failure.invalid }
                roots.append(generation)
            }
        }
        for root in roots {
            for relative in ["attachments/previews", "protected/attachments/previews"] {
                let url = root.appendingPathComponent(relative)
                guard FileManager.default.fileExists(atPath: url.path) else { continue }
                guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().path else { throw AttachmentStore.Failure.invalid }
                try FileManager.default.removeItem(at: url)
            }
        }
    }
}
