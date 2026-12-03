#if DEBUG
import CryptoKit
import Darwin
import SwiftUI

/// Synthetic checkpoint only, inaccessible without a validated test-library UUID and explicit launch flag.
struct M7ValidationView: View {
    static var enabled: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--sulat-test-security-validation"), let index = args.firstIndex(of: "--sulat-test-library"),
              args.indices.contains(index + 1), UUID(uuidString: args[index + 1]) != nil else { return false }
        return true
    }
    @Environment(\.scenePhase) private var phase
    @State private var keyID = UUID()
    @State private var key = SecurityKeyring.Material.random()
    @State private var keyStore = DeviceKeyStore(service: "sulat.m7.probe." + UUID().uuidString)
    @State private var status = "Synthetic validation only. No journal content is used."
    @State private var keyReady = false
    @State private var biometrics = false
    @State private var authTask: Task<Void, Never>?
    @State private var transfer: Transfer?
    @State private var expected: Data?
    @State private var package: URL?
    private struct Transfer: Identifiable {
        let id = UUID()
        let mode: NativeDocumentTransfer.Mode
    }
    var body: some View {
        Form {
            #if !targetEnvironment(simulator)
            Section("Physical data-protection checkpoint") {
                Button("Prepare physical lock check") { M7ProtectedDataProbe.shared.start() }
                Text(M7ProtectedDataProbe.shared.status).accessibilityIdentifier("m7PhysicalProtectionStatus")
            }
            #endif
            Section("Native authentication checkpoint") {
                Toggle("Use Face ID for synthetic key", isOn: $biometrics).disabled(keyReady)
                Button("Create protected test key") { Task {
                    do { try await keyStore.insert(key, id: keyID, access: biometrics ? .userPresence : .passcode); keyReady = true; status = "Protected test key created." }
                    catch { status = "Test key creation failed." }
                }}.disabled(keyReady)
                Button("Authenticate test key") {
                    status = "Authenticating test key…"
                    authTask = Task {
                        do {
                            let bytes = try await keyStore.read(keyID, reason: "Validate a synthetic journal key")
                            try Task.checkCancellation()
                            status = bytes == key ? "Authenticated test key." : "Test key mismatch."
                        } catch { status = "Test authentication cancelled or unavailable." }
                    }
                }.disabled(!keyReady)
                Button("Cancel test authentication") { authTask?.cancel() }
            }
            Section("Native package checkpoint") {
                Button("Export synthetic package") {
                    do {
                        let root = URL.temporaryDirectory.appendingPathComponent("SulatM7Probe-" + UUID().uuidString, isDirectory: true)
                        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
                        let url = root.appendingPathComponent("Sulat probe " + UUID().uuidString + ".sulatbackup", isDirectory: true)
                        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
                        let payload = try SecurityKeyring.seal(Data("synthetic package transfer".utf8), key: SecurityKeyring.Material.random(), aad: Data("sulat.package-probe/1".utf8))
                        try payload.write(to: url.appendingPathComponent("payload"), options: [.atomic, .completeFileProtection])
                        try Data("SLAT-PROBE-1".utf8).write(to: url.appendingPathComponent("format"), options: [.atomic, .completeFileProtection])
                        expected = Data(SHA256.hash(data: payload)); package = url
                        transfer = Transfer(mode: .export(url))
                    } catch { status = "Synthetic package creation failed." }
                }
                Button("Import synthetic package") { transfer = Transfer(mode: .openBackup) }.disabled(expected == nil)
            }
            if let package { Text(package.lastPathComponent).accessibilityIdentifier("m7ProbeFilename") }
            Text(status).accessibilityIdentifier("m7ValidationStatus")
        }.navigationTitle("M7 synthetic validation")
        .sheet(item: $transfer) { value in
            NativeDocumentTransfer(mode: value.mode) { result in
                transfer = nil
                switch result {
                case .failure: status = "Synthetic file transfer cancelled or failed."
                case .success(let url):
                    switch value.mode {
                    case .export: status = "Synthetic package exported."
                    case .openBackup:
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        do {
                            let bytes = try Self.readProbe(url)
                            status = Data(SHA256.hash(data: bytes)) == expected ? "Synthetic package round trip verified." : "Synthetic package mismatch."
                        } catch { status = "Synthetic package verification failed." }
                    }
                }
            }
        }
        .onChange(of: phase) { _, value in if value == .background { authTask?.cancel() } }
        .onDisappear {
            guard transfer == nil else { return }
            authTask?.cancel()
            let store = keyStore, id = keyID
            Task { try? store.remove(id) }
            if let package { try? FileManager.default.removeItem(at: package.deletingLastPathComponent()) }
        }
    }
    /// Prototype reads only two bounded regular files through a directory descriptor; external symlinks are never followed.
    private static func readProbe(_ url: URL) throws -> Data {
        let folder = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard folder >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { Darwin.close(folder) }
        func read(_ name: String) throws -> Data {
            let descriptor = openat(folder, name, O_RDONLY | O_NOFOLLOW)
            guard descriptor >= 0 else { throw CocoaError(.fileReadCorruptFile) }
            defer { Darwin.close(descriptor) }
            var info = stat()
            guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size >= 0, info.st_size <= 1024 else { throw CocoaError(.fileReadCorruptFile) }
            var buffer = [UInt8](repeating: 0, count: 1025)
            let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, $0.count) }
            guard count >= 0, count <= 1024 else { throw CocoaError(.fileReadCorruptFile) }
            return Data(buffer.prefix(count))
        }
        guard try read("format") == Data("SLAT-PROBE-1".utf8) else { throw CocoaError(.fileReadCorruptFile) }
        return try read("payload")
    }
}
#endif
