import Foundation
import CryptoKit
import Testing

/// Disposable feasibility experiments. No file format or key policy here is a production contract.
struct ValidationPrototypes {
    @Test func recoverySecretCanRestoreRandomKeyAndRetainOldWrapperDuringRotation() throws {
        let dataKey = SymmetricKey(size: .bits256)
        let recoverySecret = SymmetricKey(size: .bits256)
        let rotatedSecret = SymmetricKey(size: .bits256)
        let keyBytes = dataKey.withUnsafeBytes { Data($0) }
        let keyID = Data(UUID().uuidString.utf8)
        let originalWrapper = try AES.GCM.seal(keyBytes, using: recoverySecret, authenticating: keyID)
        let recoveredBytes = try AES.GCM.open(originalWrapper, using: recoverySecret, authenticating: keyID)
        let recoveredKeyMatches = recoveredBytes == keyBytes
        #expect(recoveredKeyMatches)
        let fixture = Data("synthetic-recovery-fixture".utf8)
        let ciphertext = try AES.GCM.seal(fixture, using: dataKey)
        #expect(try AES.GCM.open(ciphertext, using: SymmetricKey(data: recoveredBytes)) == fixture)
        let newWrapper = try AES.GCM.seal(recoveredBytes, using: rotatedSecret, authenticating: keyID)
        // Keep the old wrapper until the new wrapper is proven; no reset/replacement on missing credentials.
        let originalWrapperMatches = try AES.GCM.open(originalWrapper, using: recoverySecret, authenticating: keyID) == keyBytes
        #expect(originalWrapperMatches)
        let rotatedWrapperMatches = try AES.GCM.open(newWrapper, using: rotatedSecret, authenticating: keyID) == keyBytes
        #expect(rotatedWrapperMatches)
        #expect(throws: (any Error).self) {
            try AES.GCM.open(originalWrapper, using: SymmetricKey(size: .bits256), authenticating: keyID)
        }
        #expect(try #require(ciphertext.combined).count > fixture.count)
    }

    @Test func protectedStagingCanProcess100MiBInOneMiBChunksAndCleanCancellation() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let staging = root.appendingPathComponent("staging")
        try fm.createDirectory(at: staging, withIntermediateDirectories: true,
                               attributes: [.protectionKey: FileProtectionType.complete])
        defer { try? fm.removeItem(at: root) }
        let source = root.appendingPathComponent("synthetic-source")
        let block = Data(repeating: 0xA5, count: 1_048_576)
        #expect(fm.createFile(atPath: source.path, contents: nil,
                              attributes: [.protectionKey: FileProtectionType.complete]))
        let writer = try FileHandle(forWritingTo: source)
        for _ in 0..<100 { try writer.write(contentsOf: block) }
        try writer.close()
        let reader = try FileHandle(forReadingFrom: source)
        defer { try? reader.close() }
        let key = SymmetricKey(size: .bits256)
        let transferID = UUID().uuidString
        var chunkCount = 0
        var processed = 0
        while let chunk = try reader.read(upToCount: block.count), !chunk.isEmpty {
            try autoreleasepool {
                let aad = Data("\(transferID):\(chunkCount)".utf8)
                let ciphertext = try #require(AES.GCM.seal(chunk, using: key, authenticating: aad).combined)
                let url = staging.appendingPathComponent("chunk-\(chunkCount)")
                try ciphertext.write(to: url, options: [.atomic, .completeFileProtection])
                // Keep this gate enabled: the inspected simulator returns nil; physical-device proof is required.
                let protection = try fm.attributesOfItem(atPath: url.path)[.protectionKey]
                #expect(protection as? String == FileProtectionType.complete.rawValue,
                        "Unexpected file protection attribute: \(String(describing: protection))")
                let reopened = try AES.GCM.SealedBox(combined: Data(contentsOf: url))
                #expect(try AES.GCM.open(reopened, using: key, authenticating: aad) == block)
                #expect(throws: (any Error).self) {
                    try AES.GCM.open(reopened, using: key, authenticating: Data("wrong-position".utf8))
                }
                processed += chunk.count
            }
            chunkCount += 1
        }
        #expect(chunkCount == 100)
        #expect(processed == 104_857_600)
        // Cancel before any committed DB reference: discard staging, retain the source for retry.
        try fm.removeItem(at: staging)
        #expect(!fm.fileExists(atPath: staging.path))
        #expect(try fm.attributesOfItem(atPath: source.path)[.size] as? Int == processed)
    }
}
