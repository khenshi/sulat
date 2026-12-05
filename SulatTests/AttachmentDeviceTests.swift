import CryptoKit
import Foundation
import Testing
@testable import sulat

struct AttachmentDeviceTests {
    @Test func filesAndTransientPreviewsHaveCompleteProtectionAndCorrectBackupPolicy() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Synthetic.txt"); try Data([1, 2, 3]).write(to: source)
        let store = AttachmentStore(directory: root, keyID: UUID(), key: SymmetricKey(size: .bits256))
        let value = try await store.importFile(source, entryID: UUID(), kind: .document, name: "Synthetic.txt", type: "public.plain-text")
        let object = root.appendingPathComponent("attachments/objects/" + value.objectID!.uuidString)
        let preview = try await store.preview(value)
        let operations = root.appendingPathComponent("attachments/operations")
        let receipt = try #require(FileManager.default.contentsOfDirectory(at: operations, includingPropertiesForKeys: nil).first)
        for file in [object, preview, receipt] {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
        }
        #expect(try object.deletingLastPathComponent().resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup != true)
        let previews = root.appendingPathComponent("attachments/previews")
        #expect(try previews.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        await store.removePreview(preview)
        #expect(!FileManager.default.fileExists(atPath: preview.path))
    }
}
