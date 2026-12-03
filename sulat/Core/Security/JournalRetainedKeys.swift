import Foundation

/// Previous ciphertext stays at its original path. Only encrypted key custody changes; no live SQLite copy occurs.
enum JournalRetainedKeys {
    struct Key: Codable, Sendable { let id: UUID; let bytes: Data }
    struct Archive: Codable, Sendable { let id: UUID; let generationID: UUID?; let legacy: Bool; let selector: Data? }
    struct Contents: Codable, Sendable { let archives: [Archive]; let keys: [Key] }
    struct Envelope: Codable, Sendable {
        let version: Int
        let libraryID: UUID
        let generationID: UUID
        let maintenanceID: UUID
        let ciphertext: Data
    }
    static func seal(_ contents: Contents, ring: SecurityKeyring, maintenance: Data) throws -> Data {
        try validate(contents)
        let value = try Envelope(version: 1, libraryID: ring.libraryID, generationID: ring.generationID, maintenanceID: ring.maintenanceID,
                                 ciphertext: SecurityKeyring.seal(JSONEncoder().encode(contents), key: maintenance, aad: aad(ring)))
        let data = try JSONEncoder().encode(value)
        guard data.count <= 1024 * 1024 else { throw SecurityKeyring.Failure.invalid }
        return data
    }
    static func open(_ data: Data, ring: SecurityKeyring, maintenance: Data) throws -> Contents {
        guard data.count <= 1024 * 1024 else { throw SecurityKeyring.Failure.invalid }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.version == 1, envelope.libraryID == ring.libraryID, envelope.generationID == ring.generationID,
              envelope.maintenanceID == ring.maintenanceID else { throw SecurityKeyring.Failure.wrongIdentity }
        let bytes = try SecurityKeyring.open(envelope.ciphertext, key: maintenance, aad: aad(ring))
        let contents = try JSONDecoder().decode(Contents.self, from: bytes)
        try validate(contents)
        return contents
    }
    private static func validate(_ value: Contents) throws {
        guard value.keys.count <= 1024, Set(value.keys.map(\.id)).count == value.keys.count,
              value.keys.allSatisfy({ $0.bytes.count == 32 }), value.archives.count <= 128,
              Set(value.archives.map(\.id)).count == value.archives.count, value.archives.allSatisfy({ ($0.selector?.count ?? 0) <= 65_536 }) else { throw SecurityKeyring.Failure.invalid }
    }
    private static func aad(_ ring: SecurityKeyring) -> Data {
        Data("sulat.retained-keys/1/\(ring.libraryID.uuidString)/\(ring.generationID.uuidString)/\(ring.maintenanceID.uuidString)".utf8)
    }
}
