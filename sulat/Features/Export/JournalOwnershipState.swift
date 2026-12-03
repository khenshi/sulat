import Foundation

enum JournalOwnershipPresentation: String, Identifiable { case importBackup, exportFile, restoreCredentials, restoreConfirmation, retainedJournals, exportChoices, shareFile; var id: Self { self } }

extension JournalSession {
    func requestBackup() {
        guard status == .ready, securityPolicy != nil else { return }
        runOwnership(.backup) { request, token in
            let folder = try JournalTransferFiles.create(); self.transferDirectory = folder
            var handed = false
            defer { if !handed { try? JournalTransferFiles.remove(folder) } }
            let url = try await self.securityStorage.createBackup(at: folder.appendingPathComponent("Journal-" + UUID().uuidString + ".sulatbackup")) { try self.completeOwnership(request, token: token) }
            try self.validateOwnership(.backup, token: token)
            self.transferURL = url; self.ownershipPresentation = .exportChoices; handed = true
        }
    }
    func requestExport(_ options: JournalAuthorization.Export) {
        guard status == .ready, options.revision == revision, securityPolicy != nil else { return }
        runOwnership(.export(options)) { request, token in
            let folder = try JournalTransferFiles.create(); self.transferDirectory = folder
            var handed = false
            defer { if !handed { try? JournalTransferFiles.remove(folder) } }
            let url = try await self.securityStorage.readableExport(options, directory: folder) { try self.completeOwnership(request, token: token) }
            try self.validateOwnership(.export(options), token: token)
            self.transferURL = url; self.ownershipPresentation = .exportChoices; handed = true
        }
    }
    func reviewRetainedJournals() {
        guard status == .ready else { return }
        runOwnership(.maintenance) { request, token in
            let ids = try await self.securityStorage.retainedArchives()
            try self.completeOwnership(request, token: token)
            self.retainedArchiveIDs = ids; self.ownershipPresentation = .retainedJournals
        }
    }
    func selectRetainedJournal(_ id: UUID) {
        guard authorization.permits(.maintenance), retainedArchiveIDs.contains(id) else { cancelOwnership(); return }
        let token = accessEpoch
        retainedSelection = id
        transitionOwnership(to: .restoreCredentials, token: token)
        // The chooser grant never authorizes restore; validation obtains a separate fresh native key read.
        securityOperationActive = false
    }
    func publishTransfer(as presentation: JournalOwnershipPresentation) {
        guard [.exportFile, .shareFile].contains(presentation), let purpose = ownershipPurpose, authorization.permits(purpose), transferURL != nil else { cancelOwnership(); return }
        let token = accessEpoch
        transitionOwnership(to: presentation, token: token)
    }
    func transitionOwnership(to presentation: JournalOwnershipPresentation, token: UInt64) {
        guard token == accessEpoch else { return }
        queuedOwnershipPresentation = (presentation, token)
        ownershipPresentation = nil
        if !ownershipSheetVisible { showQueuedOwnership() }
    }
    func ownershipSheetDidAppear() { ownershipSheetVisible = true }
    func ownershipSheetDidDismiss() { ownershipSheetVisible = false; showQueuedOwnership() }
    private func showQueuedOwnership() {
        guard let (presentation, token) = queuedOwnershipPresentation else { return }
        queuedOwnershipPresentation = nil
        Task { await Task.yield(); guard token == accessEpoch else { return }; ownershipPresentation = presentation }
    }
    func validateOwnership(_ purpose: JournalAuthorization.Purpose, token: UInt64) throws {
        guard token == accessEpoch, !Task.isCancelled, authorization.permits(purpose) else { throw CancellationError() }
    }
    func requestBackupImport() {
        guard !securityOperationActive, status != .deletion else { return }
        importRequestID = UUID(); ownershipPresentation = .importBackup
    }
    func receivedBackup(_ result: Result<URL, any Error>, token: UInt64, requestID: UUID? = nil) {
        guard token == accessEpoch, let requestID, importRequestID == requestID else { return }
        importRequestID = nil
        if case .success(let url) = result {
            restoreSource = url
            transitionOwnership(to: .restoreCredentials, token: token)
        } else { ownershipPresentation = nil }
    }
    func validateBackup(code: String, newCode: String) {
        guard restoreSource != nil || retainedSelection != nil else { return }
        let source = restoreSource, retainedID = retainedSelection
        ownershipPresentation = nil
        securityOperationActive = false
        runOwnership(.restore) { request, token in
            let folder = try JournalTransferFiles.create(); self.transferDirectory = folder
            var handed = false
            defer { if !handed { try? JournalTransferFiles.remove(folder) } }
            let prepared: JournalSecurityStorage.PreparedRestore
            if let id = retainedID {
                prepared = try await self.securityStorage.prepareRetained(id) { try self.completeOwnership(request, token: token) }
            } else if let source {
                let access = source.startAccessingSecurityScopedResource(); defer { if access { source.stopAccessingSecurityScopedResource() } }
                prepared = try await self.securityStorage.prepareRestore(from: source, code: code, staging: folder.appendingPathComponent("validated")) { try self.completeOwnership(request, token: token) }
            } else { throw CancellationError() }
            try self.validateOwnership(.restore, token: token)
            self.preparedRestore = prepared; self.replacementCode = newCode
            self.restoreEntryCount = prepared.backup.snapshot.documents.filter { if case .entry = $0 { return true }; if case .sealed = $0 { return true }; return false }.count
            self.ownershipPresentation = .restoreConfirmation; handed = true
        }
    }
    func confirmRestore() {
        guard let prepared = preparedRestore, let code = replacementCode, authorization.permits(.restore), securityOperationActive else { cancelOwnership(); return }
        ownershipPresentation = nil
        let token = accessEpoch, request = authorization.begin(.restore)
        securityTask = Task {
            defer { securityTask = nil }
            do {
                try await securityStorage.commitRestore(prepared, newCode: code) { try self.completeOwnership(request, token: token) }
                try validateOwnership(.restore, token: token)
                restoreRevision += 1; recoveryRevision += 1
                finishOwnership(notice: "The backup was restored with new security keys and app lock enabled. Keep the new recovery code separately. Previous local journals remain encrypted on this device.")
            } catch {
                guard token == accessEpoch else { return }
                finishOwnership(notice: "Restore did not finish. Encrypted files are preserved. A pending security change must be completed before opening the journal.")
            }
        }
    }
    func finishFileTransfer(_ result: Result<URL, any Error>, token: UInt64) {
        guard token == accessEpoch, securityOperationActive else { return }
        guard let purpose = ownershipPurpose, authorization.permits(purpose) else { cancelOwnership(); return }
        let success: Bool
        if case .success = result { success = true } else { success = false }
        finishOwnership(notice: success ? "The copy was handed to Files. Copies outside Sulat cannot be recalled or removed by deleting the local journal." : "Transfer was cancelled or failed. No completed external copy is claimed.")
    }
    func cancelOwnership() {
        let previousTask = securityTask
        lock(); securityOperationActive = false
        let token = accessEpoch
        Task { await previousTask?.value; guard token == accessEpoch else { return }; await start() }
    }
    func finishOwnership(notice: String) {
        clearOwnershipFiles(); securityOperationActive = false
        let token = accessEpoch
        Task { guard token == accessEpoch else { return }; await start(); if token == accessEpoch { securityNotice = notice } }
    }
    func completeOwnership(_ request: JournalAuthorization.Request, token: UInt64) throws {
        guard token == accessEpoch, !Task.isCancelled, authorization.complete(request, seconds: TimeInterval(securityPolicy?.idleSeconds ?? 60)) else { throw CancellationError() }
    }
    func runOwnership(_ purpose: JournalAuthorization.Purpose, operation: @escaping @MainActor (JournalAuthorization.Request, UInt64) async throws -> Void) {
        guard !securityOperationActive else { return }
        unlockTask?.cancel(); securityStorage.cancel(); clearSession()
        status = .loading; hasOpenedLibrary = true; securityOperationActive = true; lastInteraction = now()
        ownershipPurpose = purpose
        let token = accessEpoch, request = authorization.begin(purpose)
        securityTask = Task {
            defer { securityTask = nil }
            do { try await operation(request, token) }
            catch {
                guard token == accessEpoch else { return }
                finishOwnership(notice: "The operation did not finish. Journal files are preserved. Check authentication, recovery code, file completeness and available storage before retrying.")
            }
        }
    }
    func clearOwnershipFiles() {
        queuedOwnershipPresentation = nil; importRequestID = nil
        ownershipPresentation = nil; transferURL = nil; restoreSource = nil; preparedRestore = nil; replacementCode = nil; ownershipPurpose = nil; restoreEntryCount = 0; retainedSelection = nil; retainedArchiveIDs = []
        if let folder = transferDirectory {
            transferDirectory = nil
            do { try JournalTransferFiles.remove(folder) }
            catch { securityNotice = "Temporary transfer files could not be removed. Sulat will retry cleanup at next launch." }
        }
    }
}
