import SwiftData
import Foundation

/// Local-only, non-destructive container construction; CloudKit is explicitly disabled.
enum LocalStore {
    static func open(schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                     at url: URL, allowsSave: Bool = true) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, url: url, allowsSave: allowsSave,
                                               cloudKitDatabase: .none)
        // Propagate errors to the caller; never delete a store or replace it with an empty one on failure.
        let container = try ModelContainer(for: schema, migrationPlan: migrationPlan, configurations: [configuration])
        if allowsSave {
            // SwiftData overrides directory inheritance for the main SQLite file. Protect it before accepting content.
            for suffix in ["", "-wal", "-shm"] {
                let path = url.path + suffix
                if FileManager.default.fileExists(atPath: path) {
                    try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: path)
                }
            }
        }
        return container
    }
}
