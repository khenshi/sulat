import CryptoKit
import Darwin
import Foundation

/// Portable logical ciphertext package; no SQLite files, device keys or recovery secret are exported.
enum JournalBackupPackage {
    enum Failure: Error { case invalid, unsupported, limit, insufficientSpace }
    enum Kind: String, Codable, CaseIterable, Sendable { case records, objects, protectedObjects = "protected-objects" }
    struct Item: Codable, Sendable { let id: UUID; let kind: Kind; let size: Int; let digest: Data }
    struct Header: Codable, Sendable { let version: Int; let id: UUID; let ring: SecurityKeyring }
    struct Snapshot: Sendable {
        let ring: SecurityKeyring
        let material: SecurityKeyring.Material
        let documents: [JournalDocument]
        let mediaRoot: URL
    }
    struct Validated: Sendable { let snapshot: Snapshot; let backupID: UUID; let objectCount: Int }
    static let maximumTotal: Int64 = 20 * 1024 * 1024 * 1024
    static let maximumInventory = 32 * 1024 * 1024
    static let maximumRecord = 16 * 1024 * 1024
    private static let objectPaths: [(Kind, String)] = [(.objects, "attachments/objects"), (.protectedObjects, "protected/attachments/objects")]

    static func create(_ snapshot: Snapshot, directory: URL) throws -> URL {
        try snapshot.ring.verify(ordinaryKey: snapshot.material.ordinary)
        try JournalLibrary.validate(snapshot.documents)
        let verified = try snapshot.ring.unwrap(maintenance: snapshot.material.maintenance)
        guard verified.ordinary == snapshot.material.ordinary, verified.protected == snapshot.material.protected else { throw Failure.invalid }
        try validateContents(snapshot.documents, ring: snapshot.ring, material: snapshot.material, root: snapshot.mediaRoot)
        guard snapshot.documents.count <= 100_000 else { throw Failure.limit }
        var estimated: Int64 = Int64(maximumInventory + 65_536)
        for document in snapshot.documents { estimated += Int64(try recordBytes(document).count + 28) }
        var estimatedObjects = 0
        for (_, relative) in objectPaths {
            let folder = snapshot.mediaRoot.appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: folder.path) {
                for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey]) {
                    let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size >= 0, size <= JournalAttachment.maximumBytes + 4096 else { throw Failure.limit }
                    estimatedObjects += 1; guard estimatedObjects <= 200_000 else { throw Failure.limit }
                    estimated += Int64(size)
                    guard estimated <= maximumTotal + Int64(maximumInventory + 65_536) else { throw Failure.limit }
                }
            }
        }
        try ensureSpace(directory.deletingLastPathComponent(), bytes: estimated)
        try newDirectory(directory)
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: directory) } }
        for kind in Kind.allCases { try newDirectory(directory.appendingPathComponent(kind.rawValue)) }
        let header = Header(version: 1, id: UUID(), ring: snapshot.ring)
        var inventory: [Item] = [], total: Int64 = 0
        for document in snapshot.documents.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            try Task.checkCancellation()
            let payload = try JournalCipher.seal(recordBytes(document), entryID: document.id, keyID: snapshot.ring.ordinaryID, key: SymmetricKey(data: snapshot.material.ordinary))
            let data = payload.ciphertext
            guard data.count <= maximumRecord else { throw Failure.limit }
            let item = Item(id: document.id, kind: .records, size: data.count, digest: Data(SHA256.hash(data: data)))
            try data.write(to: path(item, root: directory), options: [.atomic, .completeFileProtection])
            inventory.append(item); total += Int64(data.count); try budget(total)
        }
        var objectIDs: Set<UUID> = []
        for (kind, relative) in objectPaths {
            let folder = snapshot.mediaRoot.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            guard folder.standardizedFileURL.path == folder.resolvingSymlinksInPath().path else { throw Failure.invalid }
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                try Task.checkCancellation()
                guard let id = UUID(uuidString: file.lastPathComponent), id.uuidString == file.lastPathComponent,
                      objectIDs.insert(id).inserted, objectIDs.count <= 200_000 else { throw Failure.invalid }
                let descriptor = Darwin.open(file.path, O_RDONLY | O_NOFOLLOW)
                guard descriptor >= 0 else { throw Failure.invalid }
                defer { Darwin.close(descriptor) }
                let size = try regularSize(descriptor, maximum: JournalAttachment.maximumBytes + 4096)
                total += Int64(size); try budget(total)
                let output = directory.appendingPathComponent(kind.rawValue).appendingPathComponent(id.uuidString)
                let digest = try copy(descriptor, size: size, to: output)
                inventory.append(Item(id: id, kind: kind, size: size, digest: digest))
            }
        }
        let index = try JSONEncoder().encode(inventory)
        guard index.count <= maximumInventory else { throw Failure.limit }
        let encrypted = try SecurityKeyring.seal(index, key: snapshot.material.maintenance, aad: aad(header))
        let headerData = try JSONEncoder().encode(header)
        total += Int64(encrypted.count + headerData.count); try budget(total)
        try encrypted.write(to: directory.appendingPathComponent("inventory"), options: [.atomic, .completeFileProtection])
        try headerData.write(to: directory.appendingPathComponent("header.json"), options: [.atomic, .completeFileProtection])
        complete = true
        return directory
    }

    /// Reads via directory-relative descriptors. Only fixed folder names and canonical UUID filenames are accepted.
    static func validate(_ source: URL, code: String, staging: URL) throws -> Validated {
        guard source.isFileURL, staging.isFileURL else { throw Failure.invalid }
        let root = Darwin.open(source.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard root >= 0 else { throw Failure.invalid }
        defer { Darwin.close(root) }
        guard try names(root) == Set(["header.json", "inventory"] + Kind.allCases.map(\.rawValue)) else { throw Failure.invalid }
        let headerBytes = try read(root, name: "header.json", maximum: 65_536)
        let header = try JSONDecoder().decode(Header.self, from: headerBytes)
        guard header.version == 1 else { throw Failure.unsupported }
        let material = try header.ring.recover(code: code)
        let encrypted = try read(root, name: "inventory", maximum: maximumInventory + 28)
        let bytes = try SecurityKeyring.open(encrypted, key: material.maintenance, aad: aad(header))
        guard bytes.count <= maximumInventory else { throw Failure.limit }
        let inventory = try JSONDecoder().decode([Item].self, from: bytes)
        guard inventory.filter({ $0.kind == .records }).count <= 100_000,
              inventory.filter({ $0.kind != .records }).count <= 200_000 else { throw Failure.limit }
        var recordIDs: Set<UUID> = [], objectIDs: Set<UUID> = [], total = Int64(headerBytes.count + encrypted.count)
        for item in inventory {
            guard item.size >= 0, item.digest.count == 32,
                  item.size <= (item.kind == .records ? maximumRecord : JournalAttachment.maximumBytes + 4096) else { throw Failure.limit }
            if item.kind == .records { guard recordIDs.insert(item.id).inserted else { throw Failure.invalid } }
            else { guard objectIDs.insert(item.id).inserted else { throw Failure.invalid } }
            total += Int64(item.size); try budget(total)
        }
        try ensureSpace(staging.deletingLastPathComponent(), bytes: total)
        try newDirectory(staging)
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: staging) } }
        var documents: [JournalDocument] = []
        for kind in Kind.allCases {
            let folder = openat(root, kind.rawValue, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            guard folder >= 0 else { throw Failure.invalid }
            defer { Darwin.close(folder) }
            let items = inventory.filter { $0.kind == kind }
            guard try names(folder) == Set(items.map { $0.id.uuidString }) else { throw Failure.invalid }
            let destination = staging.appendingPathComponent(kind == .records ? "records" : (kind == .objects ? "attachments/objects" : "protected/attachments/objects"))
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            for item in items {
                try Task.checkCancellation()
                let descriptor = openat(folder, item.id.uuidString, O_RDONLY | O_NOFOLLOW)
                guard descriptor >= 0 else { throw Failure.invalid }
                defer { Darwin.close(descriptor) }
                guard try regularSize(descriptor, maximum: item.size) == item.size else { throw Failure.invalid }
                let output = destination.appendingPathComponent(item.id.uuidString)
                guard try copy(descriptor, size: item.size, to: output) == item.digest else { throw Failure.invalid }
                if kind == .records {
                    let payload = EncryptedJournalPayload(formatVersion: 1, entryID: item.id, keyID: header.ring.ordinaryID, ciphertext: try Data(contentsOf: output))
                    let plaintext = try JournalCipher.open(payload, entryID: item.id, keyID: header.ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
                    let document = try JSONDecoder().decode(JournalDocument.self, from: plaintext)
                    guard document.id == item.id else { throw Failure.invalid }
                    documents.append(document)
                }
            }
        }
        try JournalLibrary.validate(documents)
        try validateContents(documents, ring: header.ring, material: material, root: staging)
        complete = true
        return Validated(snapshot: Snapshot(ring: header.ring, material: material, documents: documents, mediaRoot: staging), backupID: header.id, objectCount: objectIDs.count)
    }

    static func validateContents(_ documents: [JournalDocument], ring: SecurityKeyring, material: SecurityKeyring.Material, root: URL) throws {
        try JournalMediaSnapshot.validate(documents, ring: ring, ordinaryKey: material.ordinary, protectedKey: material.protected, root: root)
    }
    static func ensureSpace(_ directory: URL, bytes: Int64) throws {
        let (needed, overflow) = bytes.addingReportingOverflow(16 * 1024 * 1024)
        guard bytes >= 0, !overflow else { throw Failure.limit }
        let values = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        let available = values.volumeAvailableCapacityForImportantUsage ?? values.volumeAvailableCapacity.map(Int64.init)
        guard let available, available >= needed else { throw Failure.insufficientSpace }
    }
    private static func recordBytes(_ document: JournalDocument) throws -> Data {
        switch document {
        case .entry(let value): guard value.body.utf8.count <= maximumRecord, value.title.utf8.count <= maximumRecord else { throw Failure.limit }
        case .sealed(let value): guard value.payload.ciphertext.count <= maximumRecord else { throw Failure.limit }
        case .mood(let value): guard value.note.utf8.count <= maximumRecord else { throw Failure.limit }
        case .catalog, .vocabulary, .template, .reflection: break
        }
        let bytes = try JSONEncoder().encode(document)
        guard bytes.count <= maximumRecord else { throw Failure.limit }
        return bytes
    }
    private static func path(_ item: Item, root: URL) -> URL { root.appendingPathComponent(item.kind.rawValue).appendingPathComponent(item.id.uuidString) }
    private static func aad(_ header: Header) -> Data { Data("sulat.backup-inventory/1/\(header.id.uuidString)/\(header.ring.libraryID.uuidString)/\(header.ring.generationID.uuidString)".utf8) }
    private static func budget(_ count: Int64) throws { guard count <= maximumTotal else { throw Failure.limit } }
    private static func newDirectory(_ url: URL) throws {
        guard url.isFileURL, url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
              url.deletingLastPathComponent().standardizedFileURL.path == url.deletingLastPathComponent().resolvingSymlinksInPath().path,
              mkdir(url.path, 0o700) == 0 else { throw Failure.invalid }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
    }
    private static func regularSize(_ descriptor: Int32, maximum: Int) throws -> Int {
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
              info.st_size >= 0, info.st_size <= maximum else { throw Failure.invalid }
        return Int(info.st_size)
    }
    private static func names(_ descriptor: Int32) throws -> Set<String> {
        guard let stream = fdopendir(dup(descriptor)) else { throw Failure.invalid }
        defer { closedir(stream) }
        var result: Set<String> = []
        while true {
            errno = 0
            guard let value = readdir(stream) else { guard errno == 0 else { throw Failure.invalid }; break }
            let name = withUnsafePointer(to: &value.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: 1024) { String(cString: $0) }
            }
            if name != "." && name != ".." { guard result.insert(name).inserted else { throw Failure.invalid } }
        }
        return result
    }
    private static func read(_ directory: Int32, name: String, maximum: Int) throws -> Data {
        let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw Failure.invalid }
        defer { Darwin.close(descriptor) }
        let size = try regularSize(descriptor, maximum: maximum)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        let bytes = try handle.read(upToCount: size + 1) ?? Data()
        guard bytes.count == size else { throw Failure.invalid }
        return bytes
    }
    private static func copy(_ input: Int32, size: Int, to destination: URL) throws -> Data {
        guard FileManager.default.createFile(atPath: destination.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete]) else { throw Failure.invalid }
        let source = FileHandle(fileDescriptor: input, closeOnDealloc: false), output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        var hash = SHA256(), remaining = size
        while remaining > 0 {
            try Task.checkCancellation()
            guard let bytes = try source.read(upToCount: min(1024 * 1024, remaining)), !bytes.isEmpty else { throw Failure.invalid }
            remaining -= bytes.count; hash.update(data: bytes); try output.write(contentsOf: bytes)
        }
        guard try source.read(upToCount: 1)?.isEmpty != false else { throw Failure.invalid }
        try output.synchronize()
        return Data(hash.finalize())
    }
}
