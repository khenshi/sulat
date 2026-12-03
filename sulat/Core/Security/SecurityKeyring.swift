import CryptoKit
import Foundation

struct JournalSecurityPolicy: Codable, Equatable, Sendable {
    var appLock = false
    var biometrics = false
    var idleSeconds = 60
    func validate() throws {
        guard [60, 300].contains(idleSeconds) else { throw SecurityKeyring.Failure.invalid }
    }
}

/// Version 2 is additive to the v1 reader; it is never written over a v1 library without verified generation publication.
struct SecurityKeyring: Codable, Sendable {
    enum Failure: Error { case invalid, unsupported, wrongIdentity }
    struct Material: Sendable {
        let ordinary: Data
        let protected: Data
        let maintenance: Data
        init(ordinary: Data = Self.random(), protected: Data = Self.random(), maintenance: Data = Self.random()) {
            self.ordinary = ordinary; self.protected = protected; self.maintenance = maintenance
        }
        static func random() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
        func validate() throws {
            guard ordinary.count == 32, protected.count == 32, maintenance.count == 32,
                  ordinary != protected, ordinary != maintenance, protected != maintenance else { throw Failure.invalid }
        }
    }
    let version: Int
    let libraryID: UUID
    let generationID: UUID
    let recoveryGenerationID: UUID?
    let ordinaryID: UUID
    let protectedID: UUID
    let maintenanceID: UUID
    let policy: JournalSecurityPolicy
    let recoveryWrapper: Data
    let ordinaryWrapper: Data
    let protectedWrapper: Data
    let authentication: Data

    static func create(libraryID: UUID, policy: JournalSecurityPolicy, recoveryCode: String,
                       material: Material = Material()) throws -> Self {
        try policy.validate(); try material.validate()
        let recovery = try recoveryKey(recoveryCode)
        let generation = UUID(), ordinary = UUID(), protected = UUID(), maintenance = UUID()
        func aad(_ role: String, _ id: UUID) -> Data {
            Data("sulat.keyring/2/\(libraryID.uuidString)/\(generation.uuidString)/\(role)/\(id.uuidString)".utf8)
        }
        let root = try seal(material.maintenance, key: recovery, aad: aad("maintenance", maintenance))
        let ordinaryWrapper = try seal(material.ordinary, key: material.maintenance, aad: aad("ordinary", ordinary))
        let protectedWrapper = try seal(material.protected, key: material.maintenance, aad: aad("protected", protected))
        let unsigned = Self(version: 2, libraryID: libraryID, generationID: generation, recoveryGenerationID: nil, ordinaryID: ordinary,
                            protectedID: protected, maintenanceID: maintenance, policy: policy, recoveryWrapper: root,
                            ordinaryWrapper: ordinaryWrapper, protectedWrapper: protectedWrapper, authentication: Data())
        return Self(version: 2, libraryID: libraryID, generationID: generation, recoveryGenerationID: nil, ordinaryID: ordinary,
                    protectedID: protected, maintenanceID: maintenance, policy: policy, recoveryWrapper: root,
                    ordinaryWrapper: ordinaryWrapper, protectedWrapper: protectedWrapper,
                    authentication: try seal(Data(), key: material.ordinary, aad: unsigned.header()))
    }
    func validate() throws {
        guard version == 2 else { throw Failure.unsupported }
        try policy.validate()
        guard Set([ordinaryID, protectedID, maintenanceID]).count == 3,
              recoveryWrapper.count == 60, ordinaryWrapper.count == 60, protectedWrapper.count == 60,
              authentication.count == 28 else { throw Failure.invalid }
    }
    func verify(ordinaryKey: Data) throws {
        try validate()
        guard try Self.open(authentication, key: ordinaryKey, aad: header()).isEmpty else { throw Failure.invalid }
    }
    func recover(code: String) throws -> Material {
        try validate()
        let maintenance = try Self.open(recoveryWrapper, key: Self.recoveryKey(code), aad: aad("maintenance", maintenanceID))
        return try unwrap(maintenance: maintenance)
    }
    func unwrap(maintenance: Data) throws -> Material {
        try validate()
        let material = try Material(ordinary: Self.open(ordinaryWrapper, key: maintenance, aad: aad("ordinary", ordinaryID)),
                                    protected: Self.open(protectedWrapper, key: maintenance, aad: aad("protected", protectedID)), maintenance: maintenance)
        try material.validate(); try verify(ordinaryKey: material.ordinary)
        return material
    }
    /// Advance ordinary storage without retaining or re-entering the user-held recovery secret.
    /// Its wrapper keeps its authenticated creation generation; the new header authenticates that binding.
    func advancingOrdinaryKey(maintenance: Data, policy: JournalSecurityPolicy? = nil) throws -> (SecurityKeyring, Material) {
        let old = try unwrap(maintenance: maintenance)
        let policy = policy ?? self.policy; try policy.validate()
        let material = Material(ordinary: Material.random(), protected: old.protected, maintenance: old.maintenance)
        try material.validate()
        let generation = UUID(), ordinary = UUID()
        func aad(_ role: String, _ id: UUID) -> Data {
            Data("sulat.keyring/2/\(libraryID.uuidString)/\(generation.uuidString)/\(role)/\(id.uuidString)".utf8)
        }
        let ordinaryWrapper = try Self.seal(material.ordinary, key: maintenance, aad: aad("ordinary", ordinary))
        let protectedWrapper = try Self.seal(material.protected, key: maintenance, aad: aad("protected", protectedID))
        let rootGeneration = recoveryGenerationID ?? generationID
        let draft = Self(version: 2, libraryID: libraryID, generationID: generation, recoveryGenerationID: rootGeneration,
                         ordinaryID: ordinary, protectedID: protectedID, maintenanceID: maintenanceID, policy: policy,
                         recoveryWrapper: recoveryWrapper, ordinaryWrapper: ordinaryWrapper, protectedWrapper: protectedWrapper, authentication: Data())
        let result = Self(version: 2, libraryID: libraryID, generationID: generation, recoveryGenerationID: rootGeneration,
                          ordinaryID: ordinary, protectedID: protectedID, maintenanceID: maintenanceID, policy: policy,
                          recoveryWrapper: recoveryWrapper, ordinaryWrapper: ordinaryWrapper, protectedWrapper: protectedWrapper,
                          authentication: try Self.seal(Data(), key: material.ordinary, aad: draft.header()))
        try result.verify(ordinaryKey: material.ordinary)
        return (result, material)
    }
    static func newRecoveryCode() -> String { Material.random().base64EncodedString() }
    static func recoveryKey(_ code: String) throws -> Data {
        guard code.utf8.count <= 128, let bytes = Data(base64Encoded: code.trimmingCharacters(in: .whitespacesAndNewlines)), bytes.count == 32 else { throw Failure.invalid }
        return bytes
    }
    private func aad(_ role: String, _ id: UUID) -> Data {
        Data("sulat.keyring/2/\(libraryID.uuidString)/\((role == "maintenance" ? recoveryGenerationID ?? generationID : generationID).uuidString)/\(role)/\(id.uuidString)".utf8)
    }
    private func header() throws -> Data {
        guard let timeout = UInt16(exactly: policy.idleSeconds) else { throw Failure.invalid }
        // Fixed UUID fields, NUL separators, two booleans, big-endian timeout, then three fixed-length wrappers.
        // Do not authenticate re-encoded JSON: serializer changes must not invalidate an existing keyring.
        var bytes = Data("sulat.keyring-header/2/".utf8)
        for id in [libraryID, generationID, ordinaryID, protectedID, maintenanceID] {
            bytes.append(contentsOf: id.uuidString.utf8); bytes.append(0)
        }
        bytes.append(policy.appLock ? 1 : 0); bytes.append(policy.biometrics ? 1 : 0)
        bytes.append(UInt8(timeout >> 8)); bytes.append(UInt8(timeout & 255))
        bytes.append(recoveryWrapper); bytes.append(ordinaryWrapper); bytes.append(protectedWrapper)
        if let recoveryGenerationID { bytes.append(contentsOf: "root-generation/".utf8); bytes.append(contentsOf: recoveryGenerationID.uuidString.utf8) }
        return bytes
    }
    static func seal(_ bytes: Data, key: Data, aad: Data) throws -> Data {
        guard key.count == 32 else { throw Failure.invalid }
        guard let value = try AES.GCM.seal(bytes, using: SymmetricKey(data: key), authenticating: aad).combined else { throw Failure.invalid }
        return value
    }
    static func open(_ bytes: Data, key: Data, aad: Data) throws -> Data {
        guard key.count == 32 else { throw Failure.invalid }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: bytes), using: SymmetricKey(data: key), authenticating: aad)
    }
}
