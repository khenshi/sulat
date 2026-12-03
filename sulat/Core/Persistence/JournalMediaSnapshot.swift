import CryptoKit
import Foundation

enum JournalMediaSnapshot {
    static func validate(_ documents: [JournalDocument], ring: SecurityKeyring, ordinaryKey: Data, protectedKey: Data?, root: URL) throws {
        let ordinary = AttachmentStore(directory: root, keyID: ring.ordinaryID, key: SymmetricKey(data: ordinaryKey))
        var recordIDs = Set(documents.map(\.id)), objectIDs: Set<UUID> = []
        func validate(_ entry: JournalEntry, store: AttachmentStore) throws {
            for attachment in entry.attachments {
                for id in [attachment.objectID, attachment.thumbnail?.id].compactMap({ $0 }) {
                    guard objectIDs.insert(id).inserted else { throw JournalLibrary.Failure.invalidData }
                }
                try store.validateContents(attachment)
            }
        }
        for document in documents {
            try Task.checkCancellation()
            switch document {
            case .entry(let entry): try validate(entry, store: ordinary)
            case .sealed(let sealed):
                guard let protectedKey else { throw JournalLibrary.Failure.invalidData }
                let value = try sealed.open(expectedEntryID: sealed.id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: protectedKey)
                for mood in value.moods { guard recordIDs.insert(mood.id).inserted else { throw JournalLibrary.Failure.invalidData } }
                let store = AttachmentStore(directory: root.appendingPathComponent("protected"), keyID: ring.protectedID, key: SymmetricKey(data: protectedKey))
                try validate(value.entry, store: store)
            case .mood, .catalog, .vocabulary, .template, .reflection: break
            }
        }
    }
}
