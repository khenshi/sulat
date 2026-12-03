import CryptoKit
import Foundation
import Observation
import Security

@MainActor @Observable
final class JournalSession {
    enum Status: Equatable { case loading, enrollment, verification, recovery, ready, locked, pending, deletion, failed }
    private(set) var pendingOrdinaryEditorID: UUID?
    var resumedOrdinaryEditorID: UUID?
    private var ordinaryEditorOwner: UUID?
    var importRequestID: UUID?
    var ownershipSheetVisible = false
    var queuedOwnershipPresentation: (JournalOwnershipPresentation, UInt64)?
    var ownershipPresentation: JournalOwnershipPresentation?
    var transferURL: URL?
    var restoreSource: URL?
    var transferDirectory: URL?
    var preparedRestore: JournalSecurityStorage.PreparedRestore?
    var replacementCode: String?
    var ownershipPurpose: JournalAuthorization.Purpose?
    var restoreEntryCount = 0
    var retainedArchiveIDs: [UUID] = []
    var retainedSelection: UUID?
    var privacyReset = JournalPrivacyReset()
    var restoreRevision = 0
    private(set) var revision = 0
    var recoveryRevision = 0
    private(set) var reflectionState = ReflectionState()
    var status: Status = .loading
    var entries: [JournalEntry] = []
    var catalog = JournalCatalog()
    var moods: [MoodCheckIn] = []
    var vocabulary = MoodVocabulary()
    var customTemplates: [JournalTemplate] = []
    private(set) var recoveryDeferred = false
    private let automaticSetup: Bool
    var recoveryCode: String?
    var problem: String?
    private var repository: JournalRepository?
    private(set) var attachmentStore: AttachmentStore?
    private let vault: JournalVault
    let deletion: JournalDeletion
    private var coldLaunchAllowed: Bool
    let securityStorage: JournalSecurityStorage
    private(set) var securityPolicy: JournalSecurityPolicy?
    private(set) var sealedEntries: [SealedJournalEntry] = []
    private(set) var accessEpoch: UInt64 = 0
    var securityOperationActive = false
    var securityNotice: String?
    var hasOpenedLibrary = false
    private var activeRing: SecurityKeyring?
    private var activeDirectory: URL?
    private(set) var protectedChild: JournalSession?
    private(set) var isProtectedEditing = false
    private weak var protectedParent: JournalSession?
    private var protectedContentKey: Data?
    private var protectedTemplate: SealedJournalEntry?
    private var protectedRequest: JournalAuthorization.Request?
    private var protectedTask: Task<Void, Never>?
    var isProtectedAuthenticationPending: Bool { protectedTask != nil }
    private var protectedTaskID = UUID()
    private var commitForward: (@MainActor ([JournalDocument]) throws -> Void)?
    var securityTask: Task<Void, Never>?
    var unlockTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var loadID = UUID()
    private var recoveryTask: Task<Void, Never>?
    private var recoveryID = UUID()
    private var unlockID = UUID()
    private var securityOperationID = UUID()
    private var lastNativeSuccessRevision: UInt64
    var lastInteraction: ContinuousClock.Instant
    let now: @MainActor () -> ContinuousClock.Instant
    let authorization: JournalAuthorization
    var requiresPrivacyGate: Bool { status == .locked || status == .pending || status == .deletion || securityOperationActive || (hasOpenedLibrary && status != .ready) }
    init(directory: URL, service: String, keys: (any JournalKeyAccess)? = nil, coldLaunch: Bool = false, automaticSetup: Bool = false, now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock().now }) {
        self.automaticSetup = automaticSetup
        coldLaunchAllowed = coldLaunch
        var proofKeys: (any JournalKeyAccess)?
        #if DEBUG && targetEnvironment(simulator)
        if keys is SimulatorJournalKeys { proofKeys = keys }
        #endif
        deletion = JournalDeletion(root: directory, service: service, keys: keys ?? DeviceKeyStore(service: service), proofKeys: proofKeys)
        self.now = now; lastInteraction = now(); authorization = JournalAuthorization(now: now)
        lastNativeSuccessRevision = JournalNativeAuthentication.shared.successRevision
        vault = JournalVault(directory: directory, service: service)
        securityStorage = JournalSecurityStorage(directory: directory, service: service, keys: keys, ownershipKeys: proofKeys)
    }
    func start() async {
        guard !securityOperationActive else { return }
        loadTask?.cancel(); let id = UUID(); loadID = id
        let task = Task { await startImpl() }; loadTask = task
        await task.value
        if loadID == id { loadTask = nil }
    }
    private func startImpl() async {
        status = .loading
        let token = accessEpoch
        problem = nil
        do {
            if try deletion.isPending() { status = .deletion; return }
            coldLaunchAllowed = false
            try vault.prepareDirectory()
            let library = vault.directory
            try await JournalBackground.run { try JournalPreviewCleanup.clear(library: library) }
            guard token == accessEpoch, !Task.isCancelled else { throw CancellationError() }
            if let opened = try await securityStorage.load(interaction: false) {
                try await openSecured(opened, token: token); return
            }
            if try vault.manifest() == nil {
                guard automaticSetup else { status = .enrollment; return }
                try vault.enrollOnDevice()
            }
            guard let manifest = try vault.manifest() else { throw JournalVault.Failure.incompleteLibrary }
            recoveryDeferred = manifest.version == 2
            guard manifest.verified else { status = .verification; return }
            do { try await open(vault.unlock(), token: token) }
            catch JournalVault.Failure.missingKey { status = .recovery; problem = manifest.version == 2
                ? "This journal’s device key is missing and recovery was not set up. Existing encrypted files are preserved; a recovery code cannot be created without access to the journal."
                : "The device key is missing. Enter your recovery code to recover this library." }
            catch JournalVault.Failure.keychain { status = .failed; problem = "The device key is unavailable. Unlock your device and retry. Your encrypted files have been preserved." }
        } catch JournalSecurityStorage.Failure.authenticationRequired { if token == accessEpoch && !Task.isCancelled { hasOpenedLibrary = true; status = .locked } }
        catch JournalSecurityStorage.Failure.pending { if token == accessEpoch && !Task.isCancelled { hasOpenedLibrary = true; status = .pending } }
        catch DeviceKeyStore.Failure.keychain(let code) {
            if token == accessEpoch && !Task.isCancelled {
                status = code == errSecItemNotFound ? .recovery : .locked
                problem = "The journal key is unavailable. Authenticate or use your recovery code. Encrypted files are preserved."
            }
        } catch {
            if token == accessEpoch && !Task.isCancelled { status = .failed; problem = "The library could not be opened. Your encrypted files have been preserved. Retry when your device is unlocked; recovery may be required." }
        }
    }
    var canFinishDeletion: Bool { coldLaunchAllowed && status == .deletion }
    func requestDeletion() {
        guard !securityOperationActive else { return }
        runOwnership(.maintenance) { request, token in
            try await self.deletion.request()
            try self.completeOwnership(request, token: token)
            self.restoreRevision += 1; self.recoveryRevision += 1
            self.securityOperationActive = false; self.status = .deletion
            self.securityNotice = "Deletion is confirmed but files have not been removed. Close Sulat and reopen it to finish safely. You may cancel before removal."
        }
    }
    func cancelDeletion() {
        guard status == .deletion, !securityOperationActive else { return }
        securityOperationActive = true
        securityTask = Task {
            defer { securityTask = nil; securityOperationActive = false }
            do { try await deletion.cancel(); securityOperationActive = false; await start() }
            catch { securityNotice = "Pending deletion could not be cancelled. Authenticate with the device passcode; files are preserved." }
        }
    }
    func finishDeletion() {
        guard canFinishDeletion, !securityOperationActive else { return }
        securityOperationActive = true
        securityTask = Task {
            defer { securityTask = nil; securityOperationActive = false }
            do {
                try await deletion.finishAtColdLaunch()
                restoreRevision += 1; recoveryRevision += 1; securityOperationActive = false
                await start(); securityNotice = "Local journals and their scoped device keys were deleted. Exported files and device backups were not removed."
            } catch { securityNotice = "Deletion did not finish. Its durable marker is retained. Retry after authenticating; no new empty library has been opened." }
        }
    }
    func enroll() {
        do { recoveryCode = try vault.enroll(); status = .verification }
        catch { status = .failed; problem = "Setup could not finish. Existing files have been preserved. Retry to resume." }
    }
    func restartSetup() {
        do { recoveryCode = try vault.restartUnverifiedEnrollment(); problem = nil; status = .verification }
        catch { problem = "Setup cannot be restarted because a library may already exist. Existing files have been preserved; use the original recovery code." }
    }
    func recover(_ code: String) async {
        guard !securityOperationActive else { return }
        securityOperationActive = true; lastInteraction = now()
        recoveryTask?.cancel(); let id = UUID(); recoveryID = id
        let task = Task { await recoverImpl(code) }; recoveryTask = task
        await task.value
        if recoveryID == id { recoveryTask = nil; securityOperationActive = false }
    }
    private func recoverImpl(_ code: String) async {
        let token = accessEpoch
        status = .loading
        let hasSecuredLibrary: Bool
        do { hasSecuredLibrary = try securityStorage.publisher.currentBytes() != nil }
        catch { status = .failed; problem = "The security selector is unreadable. Encrypted files have been preserved; restore a complete backup."; return }
        if hasSecuredLibrary {
            do {
                try await securityStorage.recoverCurrent(code: code)
                guard token == accessEpoch else { return }
                recoveryCode = nil; recoveryRevision += 1; securityOperationActive = false
                await start()
            } catch {
                if token == accessEpoch && !Task.isCancelled { status = .recovery; problem = "Recovery could not finish. Check the code and authenticate on this device. Your encrypted library is preserved." }
            }
            return
        }
        let material: (UUID, SymmetricKey)
        do { material = try vault.recover(code: code) }
        catch { status = .recovery; problem = "Recovery did not succeed. Check the code and try again. No journal files were replaced."; return }
        do { try await open(material, recovered: true, token: accessEpoch); recoveryCode = nil; problem = nil }
        catch { if token == accessEpoch && !Task.isCancelled { status = .failed; problem = "The code was accepted, but the encrypted library could not be opened. Its files have been preserved. Retry or restore a complete backup." } }
    }

    func requestRecovery() {
        unlockTask?.cancel(); securityStorage.cancel(); clearSession()
        hasOpenedLibrary = true; status = .recovery; problem = nil
    }
    private func open(_ material: (UUID, SymmetricKey), recovered: Bool = false, token: UInt64) async throws {
        let candidate = try JournalRepository(url: vault.storeURL, keyID: material.0, key: material.1)
        try await adopt(candidate, material: material, directory: vault.directory, ring: nil, recovered: recovered, token: token)
    }
    private func openSecured(_ opened: JournalSecurityStorage.Opened, token: UInt64) async throws {
        let material = (opened.ring.ordinaryID, SymmetricKey(data: opened.ordinaryKey))
        let candidate = try JournalRepository(url: opened.directory.appendingPathComponent("journal.store"), keyID: material.0, key: material.1)
        try await adopt(candidate, material: material, directory: opened.directory, ring: opened.ring, recovered: false, token: token)
    }
    private func adopt(_ candidate: JournalRepository, material: (UUID, SymmetricKey), directory: URL, ring: SecurityKeyring?, recovered: Bool, token: UInt64) async throws {
        // Publish nothing unless the entire library authenticates successfully.
        var values = try await candidate.loadDocuments()
        guard token == accessEpoch, !Task.isCancelled else { throw CancellationError() }
        try JournalLibrary.validate(values)
        let integration = Self.integrateEmotionLogs(values)
        if !integration.isEmpty {
            let ids = Set(integration.map(\.id))
            let integrated = values.filter { !ids.contains($0.id) } + integration
            try JournalLibrary.validate(integrated)
            try candidate.saveDocuments(integration)
            values = integrated
        }
        var sealed: [SealedJournalEntry] = []
        var loadedMoods: [MoodCheckIn] = []
        var loadedVocabulary = MoodVocabulary()
        var templates: [JournalTemplate] = []
        var loaded: [JournalEntry] = []
        var labels = JournalCatalog()
        var reflections = ReflectionState()
        for value in values {
            switch value {
            case .sealed(let value):
                guard let ring, value.libraryID == ring.libraryID, value.protectedKeyID == ring.protectedID else { throw JournalVault.Failure.unsupportedVersion }
                sealed.append(value)
            case .entry(let entry): loaded.append(entry)
            case .catalog(let catalog): labels = catalog
            case .mood(let mood): loadedMoods.append(mood)
            case .vocabulary(let value): loadedVocabulary = value
            case .template(let template): templates.append(template)
            case .reflection(let value): reflections = value
            }
        }
        let media = AttachmentStore(directory: directory, keyID: material.0, key: material.1)
        let ownership: AttachmentOwnership
        if sealed.isEmpty { ownership = try AttachmentOwnership.ordinaryLibrary(documents: values) }
        else {
            let ordinary = values.filter { if case .sealed = $0 { return false }; return true }
            ownership = try AttachmentOwnership.incompleteLibrary(ordinaryDocuments: ordinary, unresolvedProtectedEntries: Set(sealed.map(\.id)))
        }
        try await media.reconcile(ownership: ownership)
        guard token == accessEpoch, !Task.isCancelled else { throw CancellationError() }
        attachmentStore = media
        if ring == nil {
            if recovered { try vault.activateRecoveredKey(material); recoveryRevision += 1 }
            else { try vault.markLibraryCreated() }
        }
        reflectionState = reflections
        repository = candidate; entries = loaded; catalog = labels
        moods = loadedMoods; vocabulary = loadedVocabulary; customTemplates = templates
        if let ring { privacyReset = try JournalGenerationStage.privacy(directory: directory, ring: ring, ordinaryKey: material.1.withUnsafeBytes { Data($0) }) }
        sealedEntries = sealed.sorted { $0.id.uuidString < $1.id.uuidString }
        activeRing = ring; activeDirectory = directory; securityPolicy = ring?.policy
        if ring == nil { recoveryDeferred = try vault.manifest()?.version == 2 }
        else { recoveryDeferred = false }
        hasOpenedLibrary = true; lastInteraction = now()
        let grant = authorization.begin(.app); _ = authorization.complete(grant, seconds: TimeInterval(ring?.policy.idleSeconds ?? 60))
        revision += 1; status = .ready
        if let id = pendingOrdinaryEditorID {
            if loaded.contains(where: { $0.id == id && $0.deletedAt == nil }) { resumedOrdinaryEditorID = id }
            else { pendingOrdinaryEditorID = nil; ordinaryEditorOwner = nil }
        }
    }
    func ordinaryEditorOpened(_ id: UUID, owner: UUID) {
        guard !isProtectedEditing, status == .ready else { return }
        pendingOrdinaryEditorID = id; ordinaryEditorOwner = owner
    }
    func ordinaryEditorClosed(owner: UUID, token: UInt64? = nil) {
        guard token == nil || token == accessEpoch else { return }
        guard ordinaryEditorOwner == owner, status == .ready, !securityOperationActive else { return }
        pendingOrdinaryEditorID = nil; ordinaryEditorOwner = nil
    }
    func resumedOrdinaryEditorClosed(token: UInt64? = nil) {
        guard token == nil || token == accessEpoch else { return }
        resumedOrdinaryEditorID = nil
        if status == .ready { pendingOrdinaryEditorID = nil; ordinaryEditorOwner = nil }
    }
    func save(_ original: JournalEntry, draft: Bool) throws -> JournalEntry {
        guard repository != nil, status == .ready else { throw JournalVault.Failure.missingKey }
        var entry = original; entry.draft = draft; entry.modifiedAt = Date()
        if let existing = entries.first(where: { $0.id == entry.id }) { entry.createdAt = existing.createdAt }
        let changed = moods.filter { !draft && $0.deletedAt == nil && ($0.draft || $0.pendingEntryID != nil) && ($0.entryID == entry.id || $0.pendingEntryID == entry.id) }.map { original in
            var mood = original
            if !draft { mood.entryID = entry.id; mood.pendingEntryID = nil; mood.draft = false }
            mood.modifiedAt = Date(); return mood
        }
        try commit([.entry(entry)] + changed.map(JournalDocument.mood))
        return entry
    }
    func delete(_ entry: JournalEntry, deleteMood: Bool = true) throws {
        if isProtectedEditing { try deleteProtectedDraft(entry, keepCommittedEmotion: !deleteMood); return }
        var tombstone = entry; tombstone.deletedAt = Date(); tombstone.modifiedAt = Date()
        let changed = moods.filter { $0.deletedAt == nil && ($0.entryID == entry.id || $0.pendingEntryID == entry.id) }.map { original in
            var mood = original
            if mood.draft || deleteMood { mood.deletedAt = Date() }
            mood.entryID = nil; mood.pendingEntryID = nil; mood.modifiedAt = Date()
            return mood
        }
        let retained = Self.integrateEmotionLogs(changed.map(JournalDocument.mood))
        let retainedIDs = Set(retained.map(\.id))
        try commit([.entry(tombstone)] + changed.filter { !retainedIDs.contains($0.id) }.map(JournalDocument.mood) + retained)
    }
    func duplicate(_ entry: JournalEntry) throws {
        guard entry.activeAttachments.allSatisfy({ $0.kind == .link }) else { throw AttachmentStore.Failure.unavailable }
        var copy = entry; copy.attachments = entry.activeAttachments.map { original in var value = original; value.id = UUID(); return value }; copy.id = UUID(); copy.createdAt = Date(); copy.modifiedAt = copy.createdAt
        var emotion = mood(for: entry.id)
        if emotion != nil {
            emotion!.id = UUID(); emotion!.createdAt = copy.createdAt; emotion!.modifiedAt = copy.createdAt
            emotion!.entryID = copy.id; emotion!.pendingEntryID = nil; emotion!.draft = copy.draft
        }
        _ = try saveEntry(copy, emotion: emotion, draft: copy.draft)
    }
    func duplicateWithAttachments(_ entry: JournalEntry) async throws {
        guard let store = attachmentStore else { throw AttachmentStore.Failure.unavailable }
        let copyID = UUID()
        var attachments: [JournalAttachment] = []
        for item in entry.activeAttachments {
            try Task.checkCancellation()
            if item.kind == .link { var value = item; value.id = UUID(); attachments.append(value) }
            else {
                let url = try await store.preview(item)
                do {
                    var value = try await store.importFile(url, entryID: copyID, kind: item.kind, name: item.name, type: item.type)
                    if let thumbnail = item.thumbnail {
                        let thumbURL = try await store.preview(thumbnail.descriptor)
                        do {
                            let saved = try await store.importFile(thumbURL, entryID: copyID, kind: .photo, name: "Thumbnail.jpg", type: "public.jpeg")
                            value.thumbnail = AttachmentThumbnail(id: saved.objectID!, key: saved.key!, size: saved.size)
                            await store.removePreview(thumbURL)
                        } catch { await store.removePreview(thumbURL); throw error }
                    }
                    await store.removePreview(url)
                    attachments.append(value)
                } catch { await store.removePreview(url); throw error }
            }
        }
        var copy = entry; copy.id = copyID; copy.attachments = attachments
        copy.createdAt = Date(); copy.modifiedAt = copy.createdAt
        var emotion = mood(for: entry.id)
        if emotion != nil {
            emotion!.id = UUID(); emotion!.createdAt = copy.createdAt; emotion!.modifiedAt = copy.createdAt
            emotion!.entryID = copy.id; emotion!.pendingEntryID = nil; emotion!.draft = copy.draft
        }
        try Task.checkCancellation()
        _ = try saveEntry(copy, emotion: emotion, draft: copy.draft)
    }
    /// Upgrade only previously standalone active records, preserving their original metadata and identity.
    static func integrateEmotionLogs(_ documents: [JournalDocument]) -> [JournalDocument] {
        documents.compactMap { document -> [JournalDocument]? in
            guard case .mood(var mood) = document, mood.deletedAt == nil,
                  mood.entryID == nil, mood.pendingEntryID == nil, !mood.draft else { return nil }
            var entry = JournalEntry()
            entry.eventDate = mood.eventDate; entry.timeZoneID = mood.timeZoneID
            entry.createdAt = mood.createdAt; entry.modifiedAt = mood.modifiedAt; entry.draft = false
            mood.entryID = entry.id
            return [.entry(entry), .mood(mood)]
        }.flatMap { $0 }
    }
    @discardableResult func logEmotion(_ level: Int, at instant: Date = Date()) throws -> JournalEntry {
        var entry = JournalEntry(); entry.eventDate = instant; entry.createdAt = instant; entry.modifiedAt = instant
        var emotion = MoodCheckIn(level: level); emotion.eventDate = instant
        emotion.createdAt = instant; emotion.modifiedAt = instant; emotion.timeZoneID = entry.timeZoneID
        return try saveEntry(entry, emotion: emotion, draft: false, modifiedAt: instant)
    }
    func saveEntry(_ original: JournalEntry, emotion originalEmotion: MoodCheckIn?, draft: Bool,
                   modifiedAt: Date = Date()) throws -> JournalEntry {
        var entry = original; entry.draft = draft; entry.modifiedAt = modifiedAt
        if let prior = entries.first(where: { $0.id == entry.id }) { entry.createdAt = prior.createdAt }
        var updates: [JournalDocument] = [.entry(entry)]
        let priorEmotion = mood(for: entry.id)
        if var emotion = originalEmotion {
            guard priorEmotion == nil || priorEmotion?.id == emotion.id else { throw JournalLibrary.Failure.conflictingLink }
            guard emotion.entryID == nil || emotion.entryID == entry.id,
                  emotion.pendingEntryID == nil || emotion.pendingEntryID == entry.id else { throw JournalLibrary.Failure.conflictingLink }
            if draft && priorEmotion?.pendingEntryID == entry.id && priorEmotion?.draft == false {
                emotion.entryID = nil; emotion.pendingEntryID = entry.id; emotion.draft = false
            } else { emotion.entryID = entry.id; emotion.pendingEntryID = nil; emotion.draft = draft }
            let storedEntry = entries.first(where: { $0.id == entry.id })
            if !moods.contains(where: { $0.id == emotion.id }) ||
                storedEntry.map({ $0.eventDate != entry.eventDate || $0.timeZoneID != entry.timeZoneID }) == true {
                emotion.eventDate = entry.eventDate; emotion.timeZoneID = entry.timeZoneID
            }
            emotion.modifiedAt = modifiedAt
            if let prior = moods.first(where: { $0.id == emotion.id }) {
                emotion.createdAt = prior.createdAt
                var comparison = emotion; comparison.modifiedAt = prior.modifiedAt
                if comparison == prior { emotion.modifiedAt = prior.modifiedAt }
            }
            updates.append(.mood(emotion))
        } else if var removed = priorEmotion {
            if isProtectedEditing {
                guard removed.pendingEntryID == nil || removed.draft else { throw JournalLibrary.Failure.conflictingLink }
                removed.deletedAt = modifiedAt; removed.modifiedAt = modifiedAt
                removed.entryID = entry.id; removed.pendingEntryID = nil
                updates.append(.mood(removed)); try commit(updates); return entry
            }
            removed.entryID = nil; removed.pendingEntryID = nil
            if priorEmotion?.pendingEntryID != nil && !removed.draft {
                // A pre-unification committed log must survive cancellation of its pending draft association.
                updates += Self.integrateEmotionLogs([.mood(removed)])
            } else {
                removed.deletedAt = modifiedAt; removed.modifiedAt = modifiedAt; updates.append(.mood(removed))
            }
        }
        try commit(updates)
        return entry
    }
    func addLabel(_ name: String, isTag: Bool) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var updated = catalog
        guard !updated.labels.contains(where: { $0.isTag == isTag && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { return }
        updated.labels.append(JournalLabel(name: name, isTag: isTag))
        try persistCatalog(updated, entries: [])
    }
    func renameLabel(_ label: JournalLabel, name: String) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var updated = catalog
        guard !updated.labels.contains(where: { $0.id != label.id && $0.isTag == label.isTag && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { return }
        if let index = updated.labels.firstIndex(where: { $0.id == label.id }) { updated.labels[index].name = name }
        try persistCatalog(updated, entries: [])
    }
    func removeLabel(_ label: JournalLabel) throws {
        var updated = catalog; updated.labels.removeAll { $0.id == label.id }
        let changed = entries.filter { $0.categoryID == label.id || $0.tagIDs.contains(label.id) }.map { original in
            var entry = original
            if entry.categoryID == label.id { entry.categoryID = nil }
            entry.tagIDs.remove(label.id); entry.modifiedAt = Date(); return entry
        }
        try persistCatalog(updated, entries: changed)
    }
    private func persistCatalog(_ updated: JournalCatalog, entries changed: [JournalEntry]) throws {
        guard let repository, status == .ready else { throw JournalVault.Failure.missingKey }
        try repository.saveCatalog(updated, updating: changed)
        catalog = updated; revision += 1
        for entry in changed {
            if let index = entries.firstIndex(where: { $0.id == entry.id }) { entries[index] = entry }
        }
    }
    var active: [JournalEntry] { entries.filter { $0.deletedAt == nil }.sorted {
        if $0.eventDate != $1.eventDate { return $0.eventDate > $1.eventDate }
        return $0.id.uuidString < $1.id.uuidString
    } }
    var moodLabels: [MoodLabel] { MoodVocabulary.builtIns + vocabulary.labels }
    var moodHistory: [MoodCheckIn] { moods.filter { !$0.draft && $0.deletedAt == nil }.sorted { $0.eventDate == $1.eventDate ? $0.id.uuidString < $1.id.uuidString : $0.eventDate > $1.eventDate } }
    var templates: [JournalTemplate] { JournalTemplate.builtIns + customTemplates.filter { $0.deletedAt == nil } }
    func mood(for entryID: UUID) -> MoodCheckIn? { moods.first { $0.deletedAt == nil && ($0.entryID == entryID || $0.pendingEntryID == entryID) } }
    private var documents: [JournalDocument] {
        entries.map(JournalDocument.entry) + sealedEntries.map(JournalDocument.sealed) + [.catalog(catalog), .vocabulary(vocabulary)] + moods.map(JournalDocument.mood) + customTemplates.map(JournalDocument.template) + [.reflection(reflectionState)]
    }
    private func commit(_ updates: [JournalDocument]) throws {
        if securityPolicy?.appLock == true, !authorization.permits(.app) { lock(); throw CancellationError() }
        guard let repository, status == .ready else { throw JournalVault.Failure.missingKey }
        guard Set(updates.map(\.id)).count == updates.count else { throw JournalLibrary.Failure.invalidData }
        guard !updates.contains(where: { if case .sealed = $0 { return true }; return false }) else { throw JournalVault.Failure.unsupportedVersion }
        let ids = Set(updates.map(\.id))
        let existingObjects = Set(entries.flatMap { $0.attachments.flatMap { [$0.objectID, $0.thumbnail?.id].compactMap { $0 } } })
        for update in updates {
            if case .entry(let entry) = update {
                for attachment in entry.attachments where attachment.kind != .link {
                    let objects = [attachment.objectID, attachment.thumbnail?.id].compactMap { $0 }
                    if objects.contains(where: { !existingObjects.contains($0) }) {
                        guard let attachmentStore else { throw AttachmentStore.Failure.unavailable }
                        try attachmentStore.validatePublication(attachment)
                    }
                }
            }
        }
        let candidate = documents.filter { !ids.contains($0.id) } + updates
        try JournalLibrary.validate(candidate)
        try repository.saveDocuments(updates)
        try commitForward?(candidate)
        for update in updates {
            switch update {
            case .sealed: throw JournalVault.Failure.unsupportedVersion
            case .entry(let value): entries.removeAll { $0.id == value.id }; entries.append(value)
            case .mood(let value): moods.removeAll { $0.id == value.id }; moods.append(value)
            case .template(let value): customTemplates.removeAll { $0.id == value.id }; customTemplates.append(value)
            case .catalog(let value): catalog = value
            case .vocabulary(let value): vocabulary = value
            case .reflection(let value): reflectionState = value
            }
        }
        revision += 1
    }
    func saveMood(_ original: MoodCheckIn) throws {
        var value = original; value.modifiedAt = Date()
        if let existing = moods.first(where: { $0.id == value.id }) { value.createdAt = existing.createdAt }
        try commit([.mood(value)])
    }
    func linkMood(_ original: MoodCheckIn, to entry: JournalEntry) throws {
        guard let stored = entries.first(where: { $0.id == entry.id }), stored.deletedAt == nil else { throw JournalLibrary.Failure.invalidData }
        var value = original
        guard value.pendingEntryID == nil || value.pendingEntryID == entry.id else { throw JournalLibrary.Failure.conflictingLink }
        guard value.entryID == nil || value.entryID == entry.id else { throw JournalLibrary.Failure.conflictingLink }
        if stored.draft && !value.draft && moods.contains(where: { $0.id == value.id }) { value.pendingEntryID = entry.id; value.entryID = nil }
        else { value.entryID = entry.id; value.pendingEntryID = nil; value.draft = stored.draft }
        try saveMood(value)
    }
    func unlinkMood(_ original: MoodCheckIn) throws {
        var value = original
        if value.draft { value.deletedAt = Date() }
        value.entryID = nil; value.pendingEntryID = nil
        try saveMood(value)
    }
    func deleteMood(_ original: MoodCheckIn) throws {
        var value = original; value.deletedAt = Date(); value.entryID = nil; value.pendingEntryID = nil
        try saveMood(value)
    }
    func saveMoodLabel(_ original: MoodLabel) throws {
        var label = original; label.name = label.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !moodLabels.contains(where: { $0.id != label.id && $0.activity == label.activity && $0.name.localizedCaseInsensitiveCompare(label.name) == .orderedSame }) else { throw JournalLibrary.Failure.invalidData }
        guard !MoodVocabulary.builtIns.contains(where: { $0.id == label.id }) else { throw JournalLibrary.Failure.invalidData }
        var value = vocabulary; value.labels.removeAll { $0.id == label.id }; value.labels.append(label)
        try commit([.vocabulary(value)])
    }
    func removeMoodLabel(_ label: MoodLabel) throws {
        guard vocabulary.labels.contains(where: { $0.id == label.id }) else { throw JournalLibrary.Failure.invalidData }
        var value = vocabulary; value.labels.removeAll { $0.id == label.id }
        let changed = moods.filter { $0.emotionIDs.contains(label.id) || $0.activityIDs.contains(label.id) }.map { original in
            var mood = original; mood.emotionIDs.remove(label.id); mood.activityIDs.remove(label.id); mood.modifiedAt = Date(); return mood
        }
        try commit([.vocabulary(value)] + changed.map(JournalDocument.mood))
    }
    func saveTemplate(_ original: JournalTemplate) throws {
        guard !isProtectedEditing else { throw JournalLibrary.Failure.invalidData }
        guard !JournalTemplate.builtIns.contains(where: { $0.id == original.id }) else { throw JournalLibrary.Failure.invalidData }
        var value = original
        if let existing = customTemplates.first(where: { $0.id == value.id }) { value.createdAt = existing.createdAt; value.revision = existing.revision + 1 }
        value.modifiedAt = Date()
        value.prompts = value.prompts.map { GuidedPrompt(id: $0.id, text: $0.text) }
        try commit([.template(value)])
    }
    func deleteTemplate(_ original: JournalTemplate) throws { var value = original; value.deletedAt = Date(); try saveTemplate(value) }
    func duplicateTemplate(_ original: JournalTemplate) throws {
        var value = original; value.id = UUID(); value.name += " copy"; value.revision = 1; value.createdAt = Date()
        try saveTemplate(value)
    }

}


extension JournalSession {
    func analyticsInput(allowedEntryIDs: Set<UUID>? = nil) -> AnalyticsInput {
        guard status == .ready else { return AnalyticsInput(entries: [], moods: [], allowed: []) }
        let allowed = allowedEntryIDs ?? Set(entries.map(\.id))
        let visible = entries.filter { $0.deletedAt == nil && allowed.contains($0.id) }
        let ids = Set(visible.map(\.id))
        return AnalyticsInput(entries: visible.map(AnalyticsEntry.init), moods: moods.filter { value in
            guard let id = value.entryID ?? value.pendingEntryID else { return false }
            return ids.contains(id)
        }, allowed: ids, privacyExclusions: entries.contains { $0.deletedAt == nil && !$0.draft && !allowed.contains($0.id) })
    }
}


extension JournalSession {
    func saveReflectionState(_ value: ReflectionState) throws {
        try value.validate()
        if value != reflectionState { try commit([.reflection(value)]) }
    }
    func reflectionInput(allowedEntryIDs: Set<UUID>? = nil) -> ReflectionInput {
        guard status == .ready else { return ReflectionInput() }
        let allowed = allowedEntryIDs ?? Set(entries.map(\.id))
        let visible = entries.filter { $0.deletedAt == nil && allowed.contains($0.id) }
        let ids = Set(visible.map(\.id))
        let facts = visible.map { ReflectionEntryFact(id: $0.id, date: $0.eventDate,
            day: JournalDay($0.eventDate, zone: TimeZone(identifier: $0.timeZoneID) ?? .gmt), draft: $0.draft, milestone: $0.milestone) }
        let observed = moods.compactMap { mood -> ReflectionMoodFact? in
            guard !mood.draft, mood.deletedAt == nil, let parent = mood.entryID ?? mood.pendingEntryID, ids.contains(parent) else { return nil }
            return ReflectionMoodFact(id: mood.id, parent: parent, pending: mood.pendingEntryID != nil, date: mood.eventDate,
                day: JournalDay(mood.eventDate, zone: TimeZone(identifier: mood.timeZoneID) ?? .gmt), level: mood.level,
                tags: mood.emotionIDs.union(mood.activityIDs))
        }
        let known = Set(MoodVocabulary.builtIns.filter { original in moodLabels.contains { $0.id == original.id && $0.name == original.name && $0.activity == original.activity } }.map(\.id))
        return ReflectionInput(entries: facts, moods: observed, knownTags: known)
    }
}


extension JournalSession {
    func unlock() {
        guard !securityOperationActive else { return }
        unlockTask?.cancel(); unlockID = UUID()
        let id = unlockID, token = accessEpoch
        status = .loading; hasOpenedLibrary = true; problem = nil
        unlockTask = Task {
            defer { if unlockID == id { unlockTask = nil } }
            do {
                if let opened = try await securityStorage.load(interaction: true) { try await openSecured(opened, token: token) }
                else { try await open(vault.unlock(), token: token) }
            } catch JournalSecurityStorage.Failure.pending {
                if token == accessEpoch && !Task.isCancelled { status = .pending }
            } catch {
                if token == accessEpoch && !Task.isCancelled { status = .locked; problem = "Unlock was cancelled or unavailable. Your journal remains locked." }
            }
        }
    }
    func lock() {
        unlockTask?.cancel()
        securityTask?.cancel(); securityStorage.cancel()
        clearSession()
        securityOperationActive = false; status = .locked
    }
    func clearSession() {
        resumedOrdinaryEditorID = nil
        clearOwnershipFiles()
        loadTask?.cancel(); recoveryTask?.cancel(); attachmentStore?.revoke()
        NotificationCenter.default.post(name: .sulatSecurityRevoked, object: self)
        closeProtectedEntry()
        accessEpoch &+= 1; authorization.revoke()
        let store = attachmentStore
        Task {
            do { try await store?.clearPreviews() }
            catch { securityNotice = "Some temporary previews could not be removed. Encrypted entries are preserved." }
        }
        repository = nil; attachmentStore = nil; activeDirectory = nil; activeRing = nil
        entries = []; moods = []; customTemplates = []; sealedEntries = []
        catalog = JournalCatalog(); vocabulary = MoodVocabulary(); reflectionState = ReflectionState()
        recoveryCode = nil; revision += 1
    }
    func foreground() async {
        if status == .locked, !securityOperationActive, securityPolicy?.appLock != true { await start() }
    }
    func noteInteraction() {
        guard status == .ready || (securityOperationActive && status == .loading) else { return }
        if let protectedParent { protectedParent.noteInteraction(); return }
        if (securityPolicy?.appLock == true || securityOperationActive || protectedChild != nil),
           lastInteraction.duration(to: now()) >= .seconds(securityPolicy?.idleSeconds ?? 60) { checkIdle(); return }
        lastInteraction = now()
        if let selected = protectedTemplate?.id { authorization.touch(.entry(selected), seconds: TimeInterval(securityPolicy?.idleSeconds ?? 60)) }
        if let purpose = ownershipPurpose { authorization.touch(purpose, seconds: TimeInterval(securityPolicy?.idleSeconds ?? 60)) }
        authorization.touch(.app, seconds: TimeInterval(securityPolicy?.idleSeconds ?? 60))
    }
    func checkIdle() {
        guard status == .ready || (securityOperationActive && status == .loading) else { return }
        let native = JournalNativeAuthentication.shared
        if native.successRevision != lastNativeSuccessRevision { nativeAuthenticationDidSucceed(service: native.successfulService) }
        guard !native.isActive(service: vault.service) else { return }
        if let id = protectedTemplate?.id, !authorization.permits(.entry(id)) { closeProtectedEntry() }
        guard securityPolicy?.appLock == true || securityOperationActive else { return }
        let seconds = securityPolicy?.idleSeconds ?? 60
        if lastInteraction.duration(to: now()) >= .seconds(seconds) { lock() }
    }
    func configureSecurity(code: String, policy: JournalSecurityPolicy) {
        guard status == .ready else { return }
        performSecurity(invalidatePersonalization: securityPolicy == nil) {
            if try self.securityStorage.publisher.currentBytes() == nil { try await self.securityStorage.upgrade(code: code, policy: policy) }
            else { try await self.securityStorage.updatePolicy(policy) }
        }
    }
    func rotateRecovery(newCode: String, policy: JournalSecurityPolicy) {
        guard status == .ready else { return }
        performSecurity(invalidatePersonalization: true) {
            if try self.securityStorage.publisher.currentBytes() == nil { try await self.securityStorage.upgradeWithNewCode(newCode, policy: policy) }
            else { try await self.securityStorage.rotateRecovery(newCode: newCode, policy: policy) }
        }
    }
    func setProtection(_ id: UUID, protected: Bool) {
        guard status == .ready, securityPolicy != nil else { return }
        performSecurity(invalidatePersonalization: true) { try await self.securityStorage.protection(entryID: id, protect: protected) }
    }
    func duplicateProtected(_ id: UUID) {
        guard status == .ready else { return }
        performSecurity(invalidatePersonalization: true) { try await self.securityStorage.duplicateProtected(id) }
    }
    func resumeSecurityChange() {
        guard status == .pending else { return }
        performSecurity(invalidatePersonalization: true) { try await self.securityStorage.resume() }
    }
    private func performSecurity(invalidatePersonalization: Bool, operation: @escaping @MainActor () async throws -> Void) {
        guard !securityOperationActive else { return }
        unlockTask?.cancel(); securityStorage.cancel(); clearSession()
        status = .loading; hasOpenedLibrary = true; securityOperationActive = true; lastInteraction = now()
        let token = accessEpoch, id = UUID(); securityOperationID = id
        securityTask = Task {
            defer { if securityOperationID == id { securityOperationActive = false; securityTask = nil } }
            do {
                try await operation()
                guard token == accessEpoch else { return }
                if invalidatePersonalization { recoveryRevision += 1 }
                securityOperationActive = false
                await start()
                securityNotice = "The security change completed. Keep your recovery code separately from your backup."
            } catch {
                guard token == accessEpoch else { return }
                securityOperationActive = false
                await start()
                securityNotice = "The security change did not finish. Encrypted files are preserved. If a change is pending, authenticate to finish it."
            }
        }
    }
    func waitForSecurityOperation() async { await securityTask?.value }
    func waitForUnlock() async { await unlockTask?.value }
}


extension JournalSession {
    func openProtectedEntry(_ id: UUID) {
        if securityPolicy?.appLock == true, !authorization.permits(.app) { lock(); return }
        guard status == .ready, !securityOperationActive, protectedTask == nil, protectedChild == nil,
              let ring = activeRing, let directory = activeDirectory,
              let sealed = sealedEntries.first(where: { $0.id == id }) else { return }
        let token = accessEpoch, request = authorization.begin(.entry(id)), taskID = UUID()
        protectedRequest = request; protectedTaskID = taskID
        protectedTask = Task {
            defer { if protectedTaskID == taskID { protectedTask = nil } }
            do {
                let root = try await securityStorage.keys.read(ring.protectedID, reason: "Open the selected protected entry", interaction: true)
                guard token == accessEpoch, status == .ready, !Task.isCancelled else { throw CancellationError() }
                nativeAuthenticationDidSucceed(service: vault.service)
                let material = try sealed.editingMaterial(expectedEntryID: id, libraryID: ring.libraryID, protectedKeyID: ring.protectedID, protectedKey: root)
                guard authorization.complete(request, seconds: TimeInterval(ring.policy.idleSeconds)) else { throw CancellationError() }
                let temporary = try ProtectedEditingFiles.create()
                let child = JournalSession(directory: temporary, service: vault.service + ".private-editor." + UUID().uuidString, now: now)
                let repository = try JournalRepository(url: temporary.appendingPathComponent("journal.store"), keyID: sealed.contentKeyID, key: SymmetricKey(data: material.key))
                let value = material.value
                let documents: [JournalDocument] = [.entry(value.entry), .catalog(JournalCatalog(labels: value.labels)), .vocabulary(MoodVocabulary(labels: value.vocabulary))] + value.moods.map(JournalDocument.mood)
                try repository.saveDocuments(documents)
                guard token == accessEpoch, authorization.permits(.entry(id)) else { throw CancellationError() }
                child.repository = repository; child.entries = [value.entry]; child.moods = value.moods
                child.catalog = JournalCatalog(labels: value.labels); child.vocabulary = MoodVocabulary(labels: value.vocabulary)
                child.isProtectedEditing = true; child.protectedParent = self; child.hasOpenedLibrary = true; child.status = .ready
                child.attachmentStore = AttachmentStore(directory: directory.appendingPathComponent("protected"), keyID: sealed.contentKeyID, key: SymmetricKey(data: material.key))
                child.commitForward = { [weak self] documents in
                    guard let self else { throw CancellationError() }
                    try self.commitProtected(documents, entryID: id, token: token)
                }
                protectedContentKey = material.key; protectedTemplate = sealed; protectedChild = child
                lastInteraction = now(); noteInteraction()
            } catch {
                authorization.cancel(request)
                if token == accessEpoch && !Task.isCancelled { securityNotice = "The protected entry could not be opened. Authentication may have been cancelled. Its encrypted data is preserved." }
            }
        }
    }
    private func commitProtected(_ documents: [JournalDocument], entryID: UUID, token: UInt64) throws {
        if securityPolicy?.appLock == true, !authorization.permits(.app) { lock(); throw CancellationError() }
        guard status == .ready, token == accessEpoch, authorization.permits(.entry(entryID)),
              let key = protectedContentKey, let template = protectedTemplate, template.id == entryID, let repository,
              protectedChild?.status == .ready else { throw CancellationError() }
        try JournalLibrary.validate(documents)
        let privateEntries = documents.compactMap { if case .entry(let value) = $0 { return value }; return nil }
        guard privateEntries.count == 1, let entry = privateEntries.first, entry.id == entryID else { throw JournalLibrary.Failure.invalidData }
        let moods = documents.compactMap { if case .mood(let value) = $0 { return value }; return nil }
        let labels = documents.compactMap { if case .catalog(let value) = $0 { return value.labels }; return nil }.flatMap { $0 }
        let vocabulary = documents.compactMap { if case .vocabulary(let value) = $0 { return value.labels }; return nil }.flatMap { $0 }
        let value = ProtectedEntryValue(entry: entry, moods: moods, labels: labels, vocabulary: vocabulary)
        let sealed = try template.replacing(value, contentKey: key)
        try repository.saveDocuments([.sealed(sealed)])
        sealedEntries.removeAll { $0.id == entryID }; sealedEntries.append(sealed); sealedEntries.sort { $0.id.uuidString < $1.id.uuidString }
        protectedTemplate = sealed; revision += 1
    }
    func closeProtectedEntry() {
        protectedTask?.cancel()
        if let request = protectedRequest { authorization.cancel(request) }
        if let child = protectedChild {
            child.commitForward = nil; child.lock(); child.protectedParent = nil
        }
        protectedChild = nil; protectedContentKey = nil; protectedTemplate = nil; protectedRequest = nil
        revision += 1
    }
    func waitForProtectedEntry() async { await protectedTask?.value }
    private func deleteProtectedDraft(_ entry: JournalEntry, keepCommittedEmotion: Bool) throws {
        let instant = Date()
        if keepCommittedEmotion, var mood = moods.first(where: { $0.deletedAt == nil && !$0.draft && ($0.entryID == entry.id || $0.pendingEntryID == entry.id) }) {
            var retained = entry; retained.title = ""; retained.body = ""; retained.guided = nil; retained.draft = false
            retained.eventDate = mood.eventDate; retained.timeZoneID = mood.timeZoneID; retained.modifiedAt = instant
            retained.attachments = retained.attachments.map { item in var removed = item; if removed.deletedAt == nil { removed.deletedAt = instant }; return removed }
            mood.entryID = entry.id; mood.pendingEntryID = nil; mood.draft = false; mood.modifiedAt = instant
            try commit([.entry(retained), .mood(mood)])
        } else {
            var deleted = entry; deleted.deletedAt = instant; deleted.modifiedAt = instant
            let updates = moods.filter { $0.deletedAt == nil }.map { original in
                var value = original; value.deletedAt = instant; value.modifiedAt = instant; return JournalDocument.mood(value)
            }
            try commit([.entry(deleted)] + updates)
        }
    }
    func restoreProtectedEntry(_ entry: JournalEntry) throws {
        guard isProtectedEditing, let deletedAt = entry.deletedAt else { throw JournalLibrary.Failure.invalidData }
        var restored = entry; restored.deletedAt = nil; restored.modifiedAt = Date()
        let updates = moods.filter { $0.deletedAt == deletedAt }.map { original in
            var value = original; value.deletedAt = nil; value.modifiedAt = Date(); return JournalDocument.mood(value)
        }
        try commit([.entry(restored)] + updates)
    }
}


extension JournalSession {
    func nativeAuthenticationDidSucceed(service: String) {
        guard service == vault.service || service.hasPrefix(vault.service + ".ownership."),
              status == .ready || (securityOperationActive && status == .loading) else { return }
        lastNativeSuccessRevision = JournalNativeAuthentication.shared.successRevision
        lastInteraction = now()
        if status == .ready {
            let request = authorization.begin(.app)
            _ = authorization.complete(request, seconds: TimeInterval(securityPolicy?.idleSeconds ?? 60))
        }
    }
}
