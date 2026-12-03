import CryptoKit
import Foundation
import Security

/// Owns one local security transition. Live-session callers must revoke access and hold their mutation barrier.
@MainActor final class JournalSecurityStorage {
    enum Failure: Error { case authenticationRequired, pending, busy, invalid, stale }
    struct Opened { let ring: SecurityKeyring; let directory: URL; let ordinaryKey: Data }
    let directory: URL
    let keys: any JournalKeyAccess
    let publisher: JournalGenerationPublisher
    private let service: String
    private let ownershipKeys: any JournalKeyAccess
    private var busy = false
    private var epoch: UInt64 = 0
    init(directory: URL, service: String, keys: (any JournalKeyAccess)? = nil, ownershipKeys: (any JournalKeyAccess)? = nil) {
        self.directory = directory; self.service = service
        self.keys = keys ?? DeviceKeyStore(service: service)
        self.ownershipKeys = ownershipKeys ?? DeviceKeyStore(service: service + ".ownership.operations")
        publisher = JournalGenerationPublisher(root: directory)
    }
    func cancel() { epoch &+= 1 }
    private func check(_ token: UInt64) throws {
        try Task.checkCancellation()
        guard token == epoch else { throw Failure.stale }
    }
    func load(interaction: Bool) async throws -> Opened? {
        guard !busy else { throw Failure.busy }
        let token = epoch
        guard let ring = try publisher.keyring() else { return nil }
        guard try publisher.selection()?.phase == .complete else { throw Failure.pending }
        if ring.policy.appLock && !interaction { throw Failure.authenticationRequired }
        let key = try await keys.read(ring.ordinaryID, reason: "Unlock your journal", interaction: interaction)
        try check(token)
        let active = try publisher.active(ordinaryKey: key)
        return Opened(ring: active.0, directory: active.1, ordinaryKey: key)
    }
    func recoverCurrent(code: String) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch
        guard let ring = try publisher.keyring() else { throw Failure.invalid }
        let material = try ring.recover(code: code)
        if try publisher.selection()?.phase == .complete {
            _ = try await JournalGenerationStage.validateActive(directory: publisher.directory(ring.generationID), ring: ring, material: material)
        } else {
            _ = try await JournalGenerationStage.verifyAsync(directory: publisher.directory(ring.generationID), libraryID: ring.libraryID, generationID: ring.generationID,
                                                            ordinaryKey: material.ordinary, protectedKey: material.protected, maintenanceKey: material.maintenance)
        }
        try check(token)
        let authenticated: DeviceKeyStore.Access = ring.policy.biometrics ? .userPresence : .passcode
        for (id, bytes, access) in [(ring.maintenanceID, material.maintenance, authenticated), (ring.protectedID, material.protected, authenticated),
                                    (ring.ordinaryID, material.ordinary, ring.policy.appLock ? authenticated : .unlocked)] {
            do { try await keys.insert(bytes, id: id, access: access) }
            catch DeviceKeyStore.Failure.keychain(let status) where status == errSecDuplicateItem {
                let actual = try await keys.read(id, reason: "Verify recovered journal keys", interaction: true)
                guard actual == bytes else { throw Failure.invalid }
            }
            try check(token)
        }
        let proof = try await keys.read(ring.maintenanceID, reason: "Authorize journal recovery on this device", interaction: true)
        guard proof == material.maintenance else { throw Failure.invalid }
        try check(token)
        if try publisher.selection()?.phase != .complete {
            try await publisher.resume(ordinaryKey: material.ordinary, protectedKey: material.protected, maintenanceKey: material.maintenance, retire: { try self.check(token); try self.keys.remove($0) })
        }
    }
    func resume() async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch
        guard let ring = try publisher.keyring() else { throw Failure.invalid }
        let maintenance = try await keys.read(ring.maintenanceID, reason: "Finish the interrupted security change", interaction: true)
        try check(token)
        let material = try ring.unwrap(maintenance: maintenance)
        try await publisher.resume(ordinaryKey: material.ordinary, protectedKey: material.protected, maintenanceKey: material.maintenance, retire: { try self.keys.remove($0) })
        try check(token)
    }
    func upgrade(code: String, policy: JournalSecurityPolicy) async throws {
        try await upgrade(code: code, policy: policy, replaceRecovery: false)
    }
    func upgradeWithNewCode(_ code: String, policy: JournalSecurityPolicy) async throws {
        try await upgrade(code: code, policy: policy, replaceRecovery: true)
    }
    private func upgrade(code: String, policy: JournalSecurityPolicy, replaceRecovery: Bool) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch
        guard try publisher.currentBytes() == nil else { throw Failure.invalid }
        let vault = JournalVault(directory: directory, service: service)
        guard let manifest = try vault.manifest(), manifest.verified, manifest.libraryCreated else { throw Failure.invalid }
        let recovered: (UUID, SymmetricKey)
        if replaceRecovery {
            try await authenticateOwnership("Create a new recovery code for the available local journal", token: token)
            let bytes = try await keys.read(manifest.keyID, reason: "Read the available local journal", interaction: false)
            try check(token); recovered = (manifest.keyID, SymmetricKey(data: bytes))
        } else { recovered = try vault.recover(code: code) }
        let repository = try JournalRepository(url: vault.storeURL, keyID: recovered.0, key: recovered.1, allowsSave: false)
        let documents = try await repository.loadDocuments()
        try JournalLibrary.validate(documents); try check(token)
        let material = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: policy, recoveryCode: code, material: material)
        if replaceRecovery {
            let stage = try makeMediaStage(); defer { try? FileManager.default.removeItem(at: stage) }
            let source = AttachmentStore(directory: directory, keyID: manifest.keyID, key: recovered.1)
            let destination = AttachmentStore(directory: stage, keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
            var converted: [JournalDocument] = []
            for document in documents {
                try check(token)
                switch document {
                case .entry(let entry): converted.append(.entry(try await source.reencryptAttachments(of: entry, into: destination)))
                case .reflection: break
                case .sealed: throw Failure.invalid
                case .mood, .catalog, .vocabulary, .template: converted.append(document)
                }
            }
            converted.append(.reflection(ReflectionState()))
            try await install(documents: converted, mediaSource: stage, ring: ring, material: material,
                              previous: nil, existingIDs: [manifest.keyID], retiringIDs: [manifest.keyID], token: token)
        } else {
            try await install(documents: documents, mediaSource: directory, ring: ring, material: material,
                              previous: nil, existingIDs: [manifest.keyID], retiringIDs: [manifest.keyID], token: token)
        }
    }
    /// Changing lock/timeout without changing biometric policy preserves the recoverable maintenance root.
    func updatePolicy(_ policy: JournalSecurityPolicy) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, previous = try publisher.currentBytes()
        guard let old = try publisher.keyring(), old.policy.biometrics == policy.biometrics else { throw Failure.invalid }
        let material = try await maintenance(old, reason: "Change journal security settings", token: token)
        let source = try publisher.active(ordinaryKey: material.ordinary).1
        let retained = try existingRetention(source: source, ring: old, maintenance: material.maintenance)
        let repository = try JournalRepository(url: source.appendingPathComponent("journal.store"), keyID: old.ordinaryID, key: SymmetricKey(data: material.ordinary), allowsSave: false)
        let documents = try await repository.loadDocuments(); try check(token)
        let (ring, next) = try old.advancingOrdinaryKey(maintenance: material.maintenance, policy: policy)
        try await install(documents: documents, mediaSource: source, ring: ring, material: next, previous: previous,
                          existingIDs: [old.ordinaryID, old.protectedID, old.maintenanceID], retiringIDs: [old.ordinaryID], token: token, retained: retained, privacy: try JournalGenerationStage.privacy(directory: source, ring: old, ordinaryKey: material.ordinary), resetPersonalization: false)
    }
    func protection(entryID: UUID, protect: Bool) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, previous = try publisher.currentBytes()
        guard let old = try publisher.keyring() else { throw Failure.invalid }
        let material = try await maintenance(old, reason: protect ? "Protect the selected journal entry" : "Remove protection from the selected entry", token: token)
        let source = try publisher.active(ordinaryKey: material.ordinary).1
        let retained = try existingRetention(source: source, ring: old, maintenance: material.maintenance)
        let repository = try JournalRepository(url: source.appendingPathComponent("journal.store"), keyID: old.ordinaryID, key: SymmetricKey(data: material.ordinary), allowsSave: false)
        let documents = try await repository.loadDocuments(); try check(token)
        let (ring, next) = try old.advancingOrdinaryKey(maintenance: material.maintenance)
        let mediaStage = try makeMediaStage()
        defer { try? FileManager.default.removeItem(at: mediaStage) }
        // This media-only scratch copy has no SQLite handles and is never selected as active storage.
        try await JournalBackground.run { try Self.copyMediaRoot(source: source, destination: mediaStage) }
        let ordinary = AttachmentStore(directory: source, keyID: old.ordinaryID, key: SymmetricKey(data: material.ordinary))
        let protectedStore = AttachmentStore(directory: source.appendingPathComponent("protected"), keyID: old.protectedID, key: SymmetricKey(data: material.protected))
        let targetOrdinary = AttachmentStore(directory: mediaStage, keyID: ring.ordinaryID, key: SymmetricKey(data: next.ordinary))
        let targetProtected = AttachmentStore(directory: mediaStage.appendingPathComponent("protected"), keyID: ring.protectedID, key: SymmetricKey(data: next.protected))
        let changed: [JournalDocument]
        if protect {
            guard let entry = documents.compactMap({ if case .entry(let e) = $0, e.id == entryID { return e }; return nil }).first else { throw Failure.invalid }
            let converted = try await ordinary.reencryptAttachments(of: entry, into: targetProtected)
            try check(token)
            changed = try JournalProtectionChange.protect(documents, convertedEntry: converted, ring: ring, protectedKey: material.protected)
        } else {
            guard let sealed = documents.compactMap({ if case .sealed(let s) = $0, s.id == entryID { return s }; return nil }).first else { throw Failure.invalid }
            let value = try sealed.open(expectedEntryID: entryID, libraryID: old.libraryID, protectedKeyID: old.protectedID, protectedKey: material.protected)
            let converted = try await protectedStore.reencryptAttachments(of: value.entry, into: targetOrdinary)
            try check(token)
            changed = try JournalProtectionChange.unprotect(documents, value: value, convertedEntry: converted)
        }
        try await install(documents: changed, mediaSource: mediaStage, ring: ring, material: next, previous: previous,
                          existingIDs: [old.ordinaryID, old.protectedID, old.maintenanceID], retiringIDs: [old.ordinaryID], token: token, retained: retained, privacy: try JournalGenerationStage.privacy(directory: source, ring: old, ordinaryKey: material.ordinary))
    }
    /// Recovery rotation and biometric-policy changes both replace every cryptographic root and media key.
    func rotateRecovery(newCode: String, policy: JournalSecurityPolicy) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, previous = try publisher.currentBytes()
        guard let old = try publisher.keyring() else { throw Failure.invalid }
        let material = try await maintenance(old, reason: "Rotate recovery and security keys", token: token)
        let source = try publisher.active(ordinaryKey: material.ordinary).1
        let retained = try existingRetention(source: source, ring: old, maintenance: material.maintenance)
        let repository = try JournalRepository(url: source.appendingPathComponent("journal.store"), keyID: old.ordinaryID, key: SymmetricKey(data: material.ordinary), allowsSave: false)
        let documents = try await repository.loadDocuments(); try check(token)
        let next = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: old.libraryID, policy: policy, recoveryCode: newCode, material: next)
        let mediaStage = try makeMediaStage()
        defer { try? FileManager.default.removeItem(at: mediaStage) }
        let ordinary = AttachmentStore(directory: source, keyID: old.ordinaryID, key: SymmetricKey(data: material.ordinary))
        let protectedStore = AttachmentStore(directory: source.appendingPathComponent("protected"), keyID: old.protectedID, key: SymmetricKey(data: material.protected))
        let targetOrdinary = AttachmentStore(directory: mediaStage, keyID: ring.ordinaryID, key: SymmetricKey(data: next.ordinary))
        let targetProtected = AttachmentStore(directory: mediaStage.appendingPathComponent("protected"), keyID: ring.protectedID, key: SymmetricKey(data: next.protected))
        var changed: [JournalDocument] = []
        for document in documents {
            try check(token)
            switch document {
            case .entry(let entry): changed.append(.entry(try await ordinary.reencryptAttachments(of: entry, into: targetOrdinary)))
            case .sealed(let sealed):
                var value = try sealed.open(expectedEntryID: sealed.id, libraryID: old.libraryID, protectedKeyID: old.protectedID, protectedKey: material.protected)
                value.entry = try await protectedStore.reencryptAttachments(of: value.entry, into: targetProtected)
                changed.append(.sealed(try SealedJournalEntry.seal(value, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: next.protected)))
            case .reflection: break
            case .mood, .catalog, .vocabulary, .template: changed.append(document)
            }
        }
        changed.append(.reflection(ReflectionState()))
        try check(token)
        try await install(documents: changed, mediaSource: mediaStage, ring: ring, material: next, previous: previous,
                          existingIDs: [old.ordinaryID, old.protectedID, old.maintenanceID],
                          retiringIDs: [old.ordinaryID, old.protectedID, old.maintenanceID], token: token, retained: retained, privacy: try JournalGenerationStage.privacy(directory: source, ring: old, ordinaryKey: material.ordinary))
    }
    func duplicateProtected(_ id: UUID) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, previous = try publisher.currentBytes()
        guard let old = try publisher.keyring() else { throw Failure.invalid }
        let material = try await maintenance(old, reason: "Duplicate the selected protected entry", token: token)
        let source = try publisher.active(ordinaryKey: material.ordinary).1
        let retained = try existingRetention(source: source, ring: old, maintenance: material.maintenance)
        var documents = try await JournalRepository(url: source.appendingPathComponent("journal.store"), keyID: old.ordinaryID, key: SymmetricKey(data: material.ordinary), allowsSave: false).loadDocuments()
        guard let sealed = documents.compactMap({ if case .sealed(let s) = $0, s.id == id { return s }; return nil }).first else { throw Failure.invalid }
        var value = try sealed.open(expectedEntryID: id, libraryID: old.libraryID, protectedKeyID: old.protectedID, protectedKey: material.protected)
        value.entry.id = UUID(); value.entry.createdAt = Date(); value.entry.modifiedAt = value.entry.createdAt
        value.entry.deletedAt = nil
        value.entry.attachments = value.entry.activeAttachments.map { item in var copy = item; copy.id = UUID(); return copy }
        value.moods = value.moods.filter { $0.deletedAt == nil }.map { item in
            var copy = item; copy.id = UUID(); copy.createdAt = value.entry.createdAt; copy.modifiedAt = copy.createdAt
            if copy.entryID != nil { copy.entryID = value.entry.id }; if copy.pendingEntryID != nil { copy.pendingEntryID = value.entry.id }
            return copy
        }
        let (ring, next) = try old.advancingOrdinaryKey(maintenance: material.maintenance)
        let copy = try SealedJournalEntry.seal(value, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.protected)
        let editing = try copy.editingMaterial(expectedEntryID: copy.id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.protected)
        let mediaStage = try makeMediaStage(); defer { try? FileManager.default.removeItem(at: mediaStage) }
        try await JournalBackground.run { try Self.copyMediaRoot(source: source, destination: mediaStage) }
        let original = AttachmentStore(directory: source.appendingPathComponent("protected"), keyID: old.protectedID, key: SymmetricKey(data: material.protected))
        let target = AttachmentStore(directory: mediaStage.appendingPathComponent("protected"), keyID: copy.contentKeyID, key: SymmetricKey(data: editing.key))
        value.entry = try await original.reencryptAttachments(of: value.entry, into: target)
        documents.removeAll { if case .reflection = $0 { return true }; return false }
        documents += [.sealed(try copy.replacing(value, contentKey: editing.key)), .reflection(ReflectionState())]
        try check(token)
        try await install(documents: documents, mediaSource: mediaStage, ring: ring, material: next, previous: previous,
                          existingIDs: [old.ordinaryID, old.protectedID, old.maintenanceID], retiringIDs: [old.ordinaryID], token: token, retained: retained, privacy: try JournalGenerationStage.privacy(directory: source, ring: old, ordinaryKey: material.ordinary))
    }
    func readableExport(_ options: JournalAuthorization.Export, directory target: URL, authorized: () throws -> Void = {}) async throws -> URL {
        guard !busy, !options.ids.isEmpty else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, previous = try publisher.currentBytes()
        guard let ring = try publisher.keyring() else { throw Failure.invalid }
        let ordinary = try await keys.read(ring.ordinaryID, reason: "Export selected journal entries", interaction: true)
        try check(token)
        let source = try publisher.active(ordinaryKey: ordinary).1
        let documents = try await JournalRepository(url: source.appendingPathComponent("journal.store"), keyID: ring.ordinaryID, key: SymmetricKey(data: ordinary), allowsSave: false).loadDocuments()
        try JournalLibrary.validate(documents)
        let sealed = documents.compactMap { if case .sealed(let s) = $0, options.ids.contains(s.id) { return s }; return nil }
        var selected: [JournalReadableExport.Item] = []
        let labels = documents.compactMap { document -> [JournalLabel]? in if case .catalog(let c) = document { return c.labels }; return nil }.first ?? []
        let vocabulary = documents.compactMap { document -> [MoodLabel]? in if case .vocabulary(let v) = document { return v.labels }; return nil }.first ?? []
        let moods = documents.compactMap { if case .mood(let m) = $0 { return m }; return nil }
        for document in documents {
            if case .entry(let entry) = document, options.ids.contains(entry.id), entry.deletedAt == nil {
                selected.append(.init(value: .init(entry: entry, moods: moods.filter { $0.entryID == entry.id || $0.pendingEntryID == entry.id }, labels: labels, vocabulary: vocabulary), mediaRoot: source))
            }
        }
        if !sealed.isEmpty {
            let protected = try await keys.read(ring.protectedID, reason: "Export only the selected protected entries in \(options.format.rawValue) format", interaction: true)
            try check(token)
            for entry in sealed {
                let value = try entry.open(expectedEntryID: entry.id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: protected)
                guard value.entry.deletedAt == nil else { throw Failure.invalid }
                selected.append(.init(value: value, mediaRoot: source.appendingPathComponent("protected")))
            }
        }
        try authorized()
        guard Set(selected.map { $0.value.entry.id }) == options.ids else { throw Failure.invalid }
        let result = try await JournalReadableExport.create(selected.sorted { $0.value.entry.eventDate < $1.value.entry.eventDate }, options: options, directory: target)
        try check(token); guard try publisher.currentBytes() == previous else { throw Failure.stale }
        return result
    }
    struct PreparedRestore {
        let backup: JournalBackupPackage.Validated
        let expected: JournalGenerationPublisher.SelectorStamp?
        let token: UInt64
    }
    func createBackup(at target: URL, authorized: () throws -> Void = {}) async throws -> URL {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, previous = try publisher.currentBytes()
        guard let ring = try publisher.keyring() else { throw Failure.invalid }
        let material = try await maintenance(ring, reason: "Create an encrypted journal backup", token: token)
        let source = try publisher.active(ordinaryKey: material.ordinary).1
        try authorized()
        let documents = try await JournalGenerationStage.validateActive(directory: source, ring: ring, material: material)
        let snapshot = JournalBackupPackage.Snapshot(ring: ring, material: material, documents: documents, mediaRoot: source)
        let result = try await JournalBackground.run { try JournalBackupPackage.create(snapshot, directory: target) }
        do { try check(token); guard try publisher.currentBytes() == previous else { throw Failure.stale } }
        catch { try? FileManager.default.removeItem(at: target); throw error }
        return result
    }
    private func authenticateOwnership(_ reason: String, token: UInt64) async throws {
        let id = UUID(), bytes = SecurityKeyring.Material().maintenance
        try await ownershipKeys.insert(bytes, id: id, access: .passcode)
        defer { try? ownershipKeys.remove(id) }
        let proof = try await ownershipKeys.read(id, reason: reason, interaction: true)
        try check(token); guard proof == bytes else { throw Failure.invalid }
    }
    func prepareRestore(from source: URL, code: String, staging: URL, authorized: () throws -> Void = {}) async throws -> PreparedRestore {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, stamp = try publisher.selectorStamp()
        try await authenticateOwnership("Validate a journal backup for replacement restore", token: token)
        try authorized()
        let backup = try await JournalBackground.run { try JournalBackupPackage.validate(source, code: code, staging: staging) }
        try check(token); guard try publisher.selectorStamp() == stamp else { throw Failure.stale }
        return PreparedRestore(backup: backup, expected: stamp, token: token)
    }
    func commitRestore(_ prepared: PreparedRestore, newCode: String, authorized: () throws -> Void = {}) async throws {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = prepared.token
        try check(token)
        guard try publisher.selectorStamp() == prepared.expected else { throw Failure.stale }
        try await authenticateOwnership("Replace the local journal with the verified backup", token: token)
        let retiring = try await keys.identities()
        var captured: [UUID: Data] = [:]
        var prior: JournalRetainedKeys.Contents?
        var oldRing: SecurityKeyring?
        if let ring = try? publisher.keyring() {
            oldRing = ring
            // An inaccessible old library must not prevent restoring a code-verified backup.
            if let bytes = try? await keys.read(ring.maintenanceID, reason: "Retain recovery access to the previous journal", interaction: true),
               let material = try? ring.unwrap(maintenance: bytes) {
                captured[ring.maintenanceID] = material.maintenance; captured[ring.ordinaryID] = material.ordinary; captured[ring.protectedID] = material.protected
                prior = try existingRetention(source: publisher.directory(ring.generationID), ring: ring, maintenance: bytes)
            }
        }
        for id in retiring where captured[id] == nil {
            do { captured[id] = try await keys.read(id, reason: "Retain the previous journal before replacement", interaction: true) }
            catch DeviceKeyStore.Failure.keychain(let status) where status == errSecItemNotFound { continue }
            // Cancellation/authentication denial never authorizes retirement of a still-present key.
            try check(token)
        }
        for key in prior?.keys ?? [] {
            if let existing = captured[key.id], existing != key.bytes { throw Failure.invalid }
            captured[key.id] = key.bytes
        }
        var archives = prior?.archives ?? []
        if oldRing != nil || FileManager.default.fileExists(atPath: directory.appendingPathComponent("vault.json").path) || prepared.expected != nil {
            archives.append(.init(id: UUID(), generationID: oldRing?.generationID, legacy: oldRing == nil && prepared.expected == nil,
                                  selector: try? publisher.currentBytes()))
        }
        let retained = JournalRetainedKeys.Contents(archives: archives, keys: captured.map { .init(id: $0.key, bytes: $0.value) })
        var policy = JournalSecurityPolicy(); policy.appLock = true
        let next = SecurityKeyring.Material()
        let ring = try SecurityKeyring.create(libraryID: UUID(), policy: policy, recoveryCode: newCode, material: next)
        let mediaStage = try makeMediaStage(); defer { try? FileManager.default.removeItem(at: mediaStage) }
        let changed = try await rekey(prepared.backup.snapshot, ring: ring, material: next, mediaStage: mediaStage, token: token)
        try await install(documents: changed, mediaSource: mediaStage, ring: ring, material: next, previous: nil, existingIDs: [],
                          retiringIDs: retiring, token: token, retained: retained, replacement: prepared.expected, replacing: true, publicationAuthorized: authorized)
    }
    func retainedArchives() async throws -> [UUID] {
        guard !busy, let ring = try publisher.keyring() else { throw Failure.busy }
        let token = epoch
        let material = try await maintenance(ring, reason: "Review retained previous journals", token: token)
        return try existingRetention(source: publisher.directory(ring.generationID), ring: ring, maintenance: material.maintenance)?.archives.map(\.id) ?? []
    }
    func prepareRetained(_ id: UUID, authorized: () throws -> Void = {}) async throws -> PreparedRestore {
        guard !busy else { throw Failure.busy }; busy = true; defer { busy = false }
        let token = epoch, stamp = try publisher.selectorStamp()
        guard let current = try publisher.keyring() else { throw Failure.invalid }
        let material = try await maintenance(current, reason: "Validate the selected previous journal", token: token)
        guard let retained = try existingRetention(source: publisher.directory(current.generationID), ring: current, maintenance: material.maintenance),
              let archive = retained.archives.first(where: { $0.id == id }) else { throw Failure.invalid }
        try authorized()
        let keyMap = Dictionary(uniqueKeysWithValues: retained.keys.map { ($0.id, $0.bytes) })
        let snapshot: JournalBackupPackage.Snapshot
        if let generation = archive.generationID {
            let source = publisher.directory(generation)
            let ring = try JSONDecoder().decode(SecurityKeyring.self, from: JournalGenerationStage.readMetadata(source.appendingPathComponent("keyring.json")))
            guard ring.generationID == generation, let maintenance = keyMap[ring.maintenanceID] else { throw Failure.invalid }
            let keys = try ring.unwrap(maintenance: maintenance)
            let documents = try await JournalGenerationStage.validateActive(directory: source, ring: ring, material: keys)
            snapshot = .init(ring: ring, material: keys, documents: documents, mediaRoot: source)
        } else if archive.legacy {
            let vault = JournalVault(directory: directory, service: service)
            guard let manifest = try vault.manifest(), let ordinary = keyMap[manifest.keyID] else { throw Failure.invalid }
            let documents = try await JournalRepository(url: vault.storeURL, keyID: manifest.keyID, key: SymmetricKey(data: ordinary), allowsSave: false).loadDocuments()
            try JournalLibrary.validate(documents)
            // This temporary logical ring is only a validated conversion source, never published or exported.
            let keys = SecurityKeyring.Material(ordinary: ordinary, protected: SecurityKeyring.Material().protected, maintenance: SecurityKeyring.Material().maintenance)
            let ring = try SecurityKeyring.create(libraryID: UUID(), policy: JournalSecurityPolicy(), recoveryCode: SecurityKeyring.newRecoveryCode(), material: keys)
            snapshot = .init(ring: ring, material: keys, documents: documents, mediaRoot: directory)
        } else { throw Failure.invalid }
        try await JournalBackground.run { try JournalMediaSnapshot.validate(snapshot.documents, ring: snapshot.ring, ordinaryKey: snapshot.material.ordinary, protectedKey: snapshot.material.protected, root: snapshot.mediaRoot) }
        try check(token); guard try publisher.selectorStamp() == stamp else { throw Failure.stale }
        return .init(backup: .init(snapshot: snapshot, backupID: id, objectCount: 0), expected: stamp, token: token)
    }
    private func rekey(_ snapshot: JournalBackupPackage.Snapshot, ring: SecurityKeyring, material: SecurityKeyring.Material, mediaStage: URL, token: UInt64) async throws -> [JournalDocument] {
        let source = snapshot.mediaRoot, old = snapshot.ring, previous = snapshot.material
        let ordinary = AttachmentStore(directory: source, keyID: old.ordinaryID, key: SymmetricKey(data: previous.ordinary))
        let protectedStore = AttachmentStore(directory: source.appendingPathComponent("protected"), keyID: old.protectedID, key: SymmetricKey(data: previous.protected))
        let target = AttachmentStore(directory: mediaStage, keyID: ring.ordinaryID, key: SymmetricKey(data: material.ordinary))
        let privateTarget = AttachmentStore(directory: mediaStage.appendingPathComponent("protected"), keyID: ring.protectedID, key: SymmetricKey(data: material.protected))
        var changed: [JournalDocument] = []
        for document in snapshot.documents {
            try check(token)
            switch document {
            case .entry(let entry): changed.append(.entry(try await ordinary.reencryptAttachments(of: entry, into: target)))
            case .sealed(let sealed):
                var value = try sealed.open(expectedEntryID: sealed.id, libraryID: old.libraryID, protectedKeyID: old.protectedID, protectedKey: previous.protected)
                value.entry = try await protectedStore.reencryptAttachments(of: value.entry, into: privateTarget)
                changed.append(.sealed(try SealedJournalEntry.seal(value, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: material.protected)))
            case .reflection: break
            case .mood, .catalog, .vocabulary, .template: changed.append(document)
            }
        }
        changed.append(.reflection(ReflectionState())); return changed
    }
    private func existingRetention(source: URL, ring: SecurityKeyring, maintenance: Data) throws -> JournalRetainedKeys.Contents? {
        try JournalGenerationStage.retainedContents(directory: source, ring: ring, material: ring.unwrap(maintenance: maintenance))
    }
    private func maintenance(_ ring: SecurityKeyring, reason: String, token: UInt64) async throws -> SecurityKeyring.Material {
        let bytes = try await keys.read(ring.maintenanceID, reason: reason, interaction: true)
        try check(token)
        return try ring.unwrap(maintenance: bytes)
    }
    private func install(documents: [JournalDocument], mediaSource: URL, ring: SecurityKeyring, material: SecurityKeyring.Material,
                         previous: Data?, existingIDs: Set<UUID>, retiringIDs: Set<UUID>, token: UInt64,
                         retained: JournalRetainedKeys.Contents? = nil, privacy: JournalPrivacyReset = JournalPrivacyReset(), resetPersonalization: Bool = true, replacement: JournalGenerationPublisher.SelectorStamp? = nil, replacing: Bool = false, publicationAuthorized: () throws -> Void = {}) async throws {
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("generations"), withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        try await JournalGenerationStage.prepareAsync(documents: documents, directory: publisher.directory(ring.generationID), ring: ring,
                                                     ordinaryKey: material.ordinary, mediaSource: mediaSource, protectedKey: material.protected)
        var nextPrivacy = privacy
        if resetPersonalization { nextPrivacy.personalization = UUID() }
        if replacing { nextPrivacy.ownership = UUID() }
        try JournalGenerationStage.attachPrivacy(nextPrivacy, directory: publisher.directory(ring.generationID), ring: ring, ordinaryKey: material.ordinary)
        if let retained { try JournalGenerationStage.attachRetention(retained, directory: publisher.directory(ring.generationID), ring: ring, material: material) }
        try check(token)
        var installed: Set<UUID> = []
        var succeeded = false
        defer {
            if !succeeded {
                // An unreadable selector is ambiguous: preserve the new keys rather than risk an active generation.
                do {
                    if try publisher.selection()?.generationID != ring.generationID {
                        for id in installed { try? keys.remove(id) }
                    }
                } catch { /* Preserve recoverability; the failed operation remains visible to the caller. */ }
            }
        }
        let protectedAccess: DeviceKeyStore.Access = ring.policy.biometrics ? .userPresence : .passcode
        for (id, bytes, access) in [(ring.maintenanceID, material.maintenance, protectedAccess), (ring.protectedID, material.protected, protectedAccess),
                                    (ring.ordinaryID, material.ordinary, ring.policy.appLock ? protectedAccess : .unlocked)] where !existingIDs.contains(id) {
            try check(token); try await keys.insert(bytes, id: id, access: access); installed.insert(id)
        }
        if installed.contains(ring.maintenanceID) {
            let authenticated = try await keys.read(ring.maintenanceID, reason: "Authorize journal security setup", interaction: true)
            guard authenticated == material.maintenance else { throw Failure.invalid }
        }
        try check(token)
        try publicationAuthorized()
        if replacing {
            try await publisher.replaceFromBackup(ring: ring, material: material, expected: replacement, retiringIDs: retiringIDs,
                                                   retire: { try self.check(token); try self.keys.remove($0) })
        } else {
            try await publisher.publish(ring: ring, ordinaryKey: material.ordinary, protectedKey: material.protected, maintenanceKey: material.maintenance, expectedActive: previous,
                                        retiringIDs: retiringIDs, retire: { try self.check(token); try self.keys.remove($0) })
        }
        succeeded = true
    }
    private func makeMediaStage() throws -> URL {
        let root = directory.appendingPathComponent("security-staging", isDirectory: true)
        let url = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        return url
    }
    nonisolated private static func copyMediaRoot(source: URL, destination: URL) throws {
        // Reuse the staging validator's owned-media copier; only immutable ciphertext object directories are copied.
        try JournalGenerationStage.copyMedia(from: source, to: destination)
    }
}
