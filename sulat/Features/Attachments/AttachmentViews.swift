import SwiftUI
import Combine
import Observation
import PhotosUI
import UniformTypeIdentifiers
import CoreTransferable
import AVKit
import PencilKit
import PDFKit

struct PickedMedia: Transferable, Sendable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .data) { received in
            let size = try received.file.resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard let size, size <= JournalAttachment.maximumBytes else { throw AttachmentStore.Failure.tooLarge }
            let folder = try AttachmentWorkingFiles.directory()
            let target = folder.appendingPathComponent("import").appendingPathExtension(received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: target)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
            return Self(url: target)
        }
    }
}
enum AttachmentWorkingFiles {
    static func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SulatMedia", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var mutable = root; var values = URLResourceValues(); values.isExcludedFromBackup = true
        try mutable.setResourceValues(values)
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        return folder
    }
    static func remove(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    static func clear() { try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("SulatMedia")) }
}

struct AttachmentManager: View {
    @Binding var entry: JournalEntry
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) { AttachmentSection(entry: $entry) }
                    .padding(24)
            }.background(palette.background.color).foregroundStyle(palette.text.color)
                .navigationTitle("Attachments").navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("attachmentManagerDone")
                        .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true)).padding(16).background(palette.surface.color)
                }
        }
    }
}

struct AttachmentSection: View {
    @Binding var entry: JournalEntry
    @Environment(JournalSession.self) private var journal
    @Environment(\.scenePhase) private var phase
    @Environment(\.journalPalette) private var palette
    @State private var photos: [PhotosPickerItem] = []
    @State private var showPhotos = false
    @State private var importer = false
    @State private var drawing = false
    @State private var recording = false
    @State private var link = false
    @FocusState private var linkFocused: Bool
    @State private var linkText = ""
    @State private var linkTitle = ""
    @State private var opening: JournalAttachment?
    @State private var editingDrawing: JournalAttachment?
    @State private var task: Task<Void, Never>?
    @State private var busy = false
    @State private var message: String?
    @State private var smallerCopy = false
    @State private var failedImports = 0
    var body: some View {
        content
        .photosPicker(isPresented: $showPhotos, selection: $photos, maxSelectionCount: max(1, 20 - entry.activeAttachments.count), matching: .any(of: [.images, .videos]))
        .fileImporter(isPresented: $importer, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): begin { for url in urls { if Task.isCancelled { break }; await importOne(url, name: url.lastPathComponent) } }
            case .failure: message = "Import cancelled or unavailable. Existing attachments are preserved."
            }
        }
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            begin {
                for item in items {
                    do {
                        try Task.checkCancellation()
                        guard let media = try await item.loadTransferable(type: PickedMedia.self) else { throw AttachmentStore.Failure.unavailable }
                        defer { AttachmentWorkingFiles.remove(media.url) }
                        await importOne(media.url, name: "Photo or video." + media.url.pathExtension, forced: item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) ? .video : .photo)
                    } catch { failedImports += 1; message = "A selected item could not be imported. Retry while unlocked; previous items are preserved." }
                }
                if failedImports > 0 { message = "Some selected items could not be imported. Check the 100 MiB/20-item limit, storage and file availability. Successful attachments are preserved." }
                photos = []
            }
        }
        .sheet(isPresented: $link) { linkEditor }
        .sheet(isPresented: $drawing) { drawingEditor(nil) }
        .sheet(item: $editingDrawing) { drawingEditor($0) }
        .sheet(isPresented: $recording) {
            AudioRecordingView(entryID: entry.id) { value in
                do { try entry.attach(value); message = "Attachment ready. Save the entry to finish." }
                catch { message = "The entry already has 20 attachments. Remove one and record again." }
                recording = false
            }.modifier(JournalPrivacyCover(locked: journal.status != .ready))
        }
        .sheet(item: $opening) { AttachmentPreview(attachment: $0).modifier(JournalPrivacyCover(locked: journal.status != .ready)) }
        .onChange(of: phase) { _, value in
            if value != .active { task?.cancel(); opening = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sulatSecurityRevoked)) { _ in
            task?.cancel(); opening = nil; recording = false; drawing = false; editingDrawing = nil
            importer = false; showPhotos = false; link = false; linkText = ""; linkTitle = ""
        }
        .onDisappear { task?.cancel() }
    }
    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(entry.activeAttachments) { item in
                VStack(alignment: .leading) {
                    Button { opening = item } label: {
                        HStack(alignment: .top) { if let thumbnail = item.thumbnail { AttachmentThumbnailView(thumbnail: thumbnail) }; Text(item.name).fixedSize(horizontal: false, vertical: true) }.font(.body).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.borderless)
                    Text(item.kind == .link ? "Link" : ByteCountFormatter.string(fromByteCount: Int64(item.size), countStyle: .file)).font(.caption).foregroundStyle(palette.secondary.color)
                    Menu {
                        if item.kind == .drawing { Button("Edit drawing") { editingDrawing = item } }
                        Button("Move up", systemImage: "arrow.up") { entry.moveAttachment(item.id, by: -1) }
                        Button("Move down", systemImage: "arrow.down") { entry.moveAttachment(item.id, by: 1) }
                        Button("Remove", role: .destructive) { entry.removeAttachment(item.id) }
                    } label: { actionLabel("Actions", icon: "ellipsis.circle") }
                        .accessibilityLabel("Actions for " + item.name).accessibilityIdentifier("attachmentActions-" + item.id.uuidString)
                }
            }
            if busy {
                ProgressView("Preparing encrypted attachment…")
                Button("Cancel import") { task?.cancel() }
            } else {
                Button { showPhotos = true } label: { actionLabel("Photos or videos", icon: "photo") }.accessibilityIdentifier("addPhotos").disabled(entry.activeAttachments.count >= 20)
                Button { importer = true } label: { actionLabel("Import document", icon: "doc") }.accessibilityIdentifier("addDocument").disabled(entry.activeAttachments.count >= 20)
                Button { recording = true } label: { actionLabel("Record audio", icon: "mic") }.accessibilityIdentifier("addRecording").disabled(entry.activeAttachments.count >= 20)
                Button { drawing = true } label: { actionLabel("Draw or write", icon: "pencil.tip") }.accessibilityIdentifier("addDrawing").disabled(entry.activeAttachments.count >= 20)
                Button { link = true } label: { actionLabel("Add link", icon: "link") }.accessibilityIdentifier("addLink").disabled(entry.activeAttachments.count >= 20)
                Toggle("Smaller image/video copy", isOn: $smallerCopy)
                if smallerCopy { Text("Images: up to 2,048 pixels, JPEG at 80%. Videos: native medium-quality MP4. Final size depends on content and is checked before saving.").font(.footnote) }
                Text("Up to 20 attachments, 100 MiB each. Originals are preserved unless you choose a smaller copy. Removed encrypted files are retained; removal does not immediately free storage.").font(.footnote)
            }
            if let message { Text(message).font(.footnote).foregroundStyle(palette.secondary.color).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("attachmentStatus") }
        }.buttonStyle(.plain)
    }
    nonisolated private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).frame(width: 24).accessibilityHidden(true)
            Text(title).fixedSize(horizontal: false, vertical: true)
        }.font(.body).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }
    private var linkEditor: some View {
            NavigationStack {
                Form {
                    TextField("Title (optional)", text: $linkTitle, prompt: Text("Title (optional)").foregroundColor(palette.secondary.color))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Website URL").font(.footnote).foregroundStyle(palette.secondary.color)
                        TextEditor(text: $linkText).frame(minHeight: 120).scrollContentBackground(.hidden).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("Website URL").accessibilityIdentifier("attachmentURL").focused($linkFocused)
                    }
                    Text("No website is contacted until you choose to open the link.").fixedSize(horizontal: false, vertical: true)
                    if let message { Text(message) }
                }.listRowBackground(palette.surface.color).scrollContentBackground(.hidden).background(palette.background.color).foregroundStyle(palette.text.color)
                .navigationTitle("Add link").toolbar {
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done editing") { linkFocused = false }.accessibilityIdentifier("linkKeyboardDone") }
                }
                .safeAreaInset(edge: .bottom) {
                    HStack {
                        Button("Cancel") { link = false }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
                        Button("Save link") { saveLink() }.accessibilityIdentifier("saveLink").buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true))
                    }.padding(16).background(palette.surface.color)
                }
            }.modifier(JournalPrivacyCover(locked: journal.status != .ready))
    }
    private func saveLink() {
                        do {
                            guard journal.status == .ready, entry.activeAttachments.count < 20, let url = URL(string: linkText.trimmingCharacters(in: .whitespacesAndNewlines)) else { throw AttachmentStore.Failure.invalid }
                            let value = JournalAttachment(kind: .link, name: linkTitle.isEmpty ? (url.host ?? "Link") : linkTitle, type: "public.url", url: url)
                            try entry.attach(value); link = false; linkText = ""; linkTitle = ""; message = nil
                        } catch { message = "Enter an HTTP or HTTPS link without credentials, within the attachment limit." }
    }
    private func drawingEditor(_ existing: JournalAttachment?) -> some View {
        DrawingEditor(attachment: existing) { url in
            drawing = false; editingDrawing = nil
            begin {
                defer { AttachmentWorkingFiles.remove(url) }
                await importOne(url, name: "Drawing.drawing", forced: .drawing, replacing: existing)
            }
        }.modifier(JournalPrivacyCover(locked: journal.status != .ready))
    }
    private func begin(_ work: @escaping @MainActor () async -> Void) {
        guard !busy, journal.status == .ready else { return }; busy = true; message = nil; failedImports = 0
        task = Task { await work(); busy = false }
    }
    @discardableResult private func importOne(_ url: URL, name: String, forced: JournalAttachment.Kind? = nil, replacing: JournalAttachment? = nil) async -> Bool {
        let epoch = journal.accessEpoch
        do {
            try Task.checkCancellation()
            guard journal.status == .ready else { throw CancellationError() }
            guard entry.activeAttachments.count < 20 || replacing != nil else { throw AttachmentStore.Failure.invalid }
            guard let store = journal.attachmentStore else { throw AttachmentStore.Failure.invalid }
            let type = UTType(filenameExtension: url.pathExtension) ?? .data
            let kind = forced ?? (type.conforms(to: .image) ? .photo : type.conforms(to: .movie) ? .video : type.conforms(to: .audio) ? .audio : .document)
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let processed = try await AttachmentMedia.prepare(url, kind: kind, smaller: smallerCopy)
            defer { if processed != url { AttachmentWorkingFiles.remove(processed) } }
            try Task.checkCancellation()
            guard journal.status == .ready, epoch == journal.accessEpoch else { throw CancellationError() }
            let actualType = UTType(filenameExtension: processed.pathExtension) ?? type
            let actualName = processed == url ? name : (name as NSString).deletingPathExtension + "." + processed.pathExtension
            var value = try await store.importFile(processed, entryID: entry.id, kind: kind, name: actualName, type: actualType.identifier)
            if let thumbnail = try? await AttachmentMedia.thumbnail(processed, kind: kind) {
                defer { AttachmentWorkingFiles.remove(thumbnail) }
                let saved = try await store.importFile(thumbnail, entryID: entry.id, kind: .photo, name: "Thumbnail.jpg", type: "public.jpeg")
                value.thumbnail = AttachmentThumbnail(id: saved.objectID!, key: saved.key!, size: saved.size)
            }
            try Task.checkCancellation()
            guard journal.status == .ready, epoch == journal.accessEpoch else { throw CancellationError() }
            try entry.attach(value, replacing: replacing?.id); message = failedImports == 0 ? "Attachment ready. Save the entry to finish." : "Some items failed to import. Successful attachments are ready; retry the remaining items."
            return true
        } catch is CancellationError { failedImports += 1; message = "Import cancelled. Existing attachments are preserved." }
        catch { failedImports += 1; message = "Import failed. Check the 100 MiB/20 attachment limit, available storage and file access. Previous items are preserved." }
        return false
    }

}

struct AttachmentPreview: View {
    let attachment: JournalAttachment
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @Environment(\.scenePhase) private var phase
    @State private var file: URL?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var previewFailed = false
    @State private var confirmOpen = false
    var body: some View {
        NavigationStack {
            Group {
                if attachment.kind == .link {
                    VStack(spacing: 24) {
                        Text(attachment.url?.absoluteString ?? "")
                        Button("Open in browser") { confirmOpen = true }
                        Text("Opening contacts the website through your browser.").font(.footnote)
                    }.padding()
                } else if previewFailed { ContentUnavailableView("Preview unavailable", systemImage: "doc", description: Text("The file may be unsupported, missing or damaged. Its journal entry is preserved.")) }
                else if let image { Image(uiImage: image).resizable().scaledToFit() }
                else if let player { VideoPlayer(player: player) }
                else if let file, attachment.type == UTType.pdf.identifier { PDFPreview(url: file) }
                else { ProgressView("Opening encrypted attachment…") }
            }
            .navigationTitle(attachment.name).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Done") { dismiss() }.accessibilityIdentifier("attachmentPreviewDone")
                    .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true)).padding(16).background(palette.surface.color)
            }
            .confirmationDialog("Open this website in your browser?", isPresented: $confirmOpen, titleVisibility: .visible) {
                Button("Open website") { if journal.status == .ready, let url = attachment.url { UIApplication.shared.open(url) } }
            }
        }
        .task {
            let epoch = journal.accessEpoch
            guard journal.status == .ready, attachment.kind != .link else { return }
            do {
                guard let store = journal.attachmentStore else { throw AttachmentStore.Failure.unavailable }
                let url = try await store.preview(attachment)
                if Task.isCancelled || journal.status != .ready || epoch != journal.accessEpoch { await store.removePreview(url); return }; file = url
                if attachment.kind == .photo || attachment.kind == .drawing {
                    guard let rendered = try await AttachmentMedia.thumbnail(url, kind: attachment.kind, maximum: 2048) else { throw AttachmentStore.Failure.invalid }
                    defer { AttachmentWorkingFiles.remove(rendered) }
                    guard !Task.isCancelled, journal.status == .ready, epoch == journal.accessEpoch else { throw CancellationError() }
                    image = UIImage(data: try Data(contentsOf: rendered))
                } else if attachment.kind == .video || attachment.kind == .audio { player = AVPlayer(url: url); player?.allowsExternalPlayback = false }
                else if attachment.type != UTType.pdf.identifier { previewFailed = true }
            } catch { previewFailed = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sulatSecurityRevoked)) { _ in cleanup(); dismiss() }
        .onDisappear { cleanup() }
        .onChange(of: phase) { _, value in if value != .active { cleanup(); dismiss() } }
    }
    private func cleanup() {
        player?.pause(); player?.replaceCurrentItem(with: nil); player = nil; image = nil
        let prior = file; file = nil
        if let prior { Task { await journal.attachmentStore?.removePreview(prior) } }
    }
}
final class JournalPDFView: PDFView, PDFViewDelegate {
    func pdfViewWillClick(onLink sender: PDFView, with url: URL) {}
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
    override func perform(_ action: PDFAction) {
        // Preview navigation stays local; imported PDF actions cannot open URLs or execute scripts.
        if action is PDFActionGoTo { super.perform(action) }
    }
}
struct PDFPreview: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> JournalPDFView {
        let view = JournalPDFView(); view.delegate = view; view.autoScales = true; view.enableDataDetectors = false
        view.document = PDFDocument(url: url); return view
    }
    func updateUIView(_ uiView: JournalPDFView, context: Context) {}
    static func dismantleUIView(_ uiView: JournalPDFView, coordinator: ()) { uiView.document = nil }
}

@MainActor @Observable final class DrawingModel: NSObject, PKCanvasViewDelegate {
    @ObservationIgnored let canvas = PKCanvasView()
    var hasStrokes = false
    override init() { super.init(); canvas.delegate = self }
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { hasStrokes = !canvasView.drawing.strokes.isEmpty }
}

struct DrawingEditor: View {
    var attachment: JournalAttachment?
    let save: (URL) -> Void
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @State private var model = DrawingModel()
    @State private var ready = false
    @State private var problem: String?
    var body: some View {
        NavigationStack {
            VStack {
                DrawingCanvas(canvas: model.canvas).frame(maxWidth: .infinity, minHeight: 100, maxHeight: .infinity).layoutPriority(1)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Drawing canvas. Use a finger to draw or write.").accessibilityIdentifier("drawingCanvas")
                Text(model.hasStrokes ? "Drawing ready" : "Use a finger to draw or write on the canvas.").font(.footnote)
                if let problem { Text(problem) }
                HStack {
                    Button("Pen") { model.canvas.tool = PKInkingTool(.pen, color: .black, width: 3) }
                    Button("Eraser") { model.canvas.tool = PKEraserTool(.bitmap) }
                    Button("Undo") { model.canvas.undoManager?.undo() }
                }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false)).padding(.horizontal, 16)
            }.navigationTitle("Draw or write")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button("Cancel") { dismiss() }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
                    Button("Save drawing") { saveDrawing() }.disabled(!ready || !model.hasStrokes)
                        .buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true))
                }.padding(16).background(palette.surface.color)
            }
        }.task {
            let epoch = journal.accessEpoch
            do {
                guard journal.status == .ready else { throw CancellationError() }
                if let attachment, let store = journal.attachmentStore {
                    let url = try await store.preview(attachment)
                    if Task.isCancelled || journal.status != .ready || epoch != journal.accessEpoch { await store.removePreview(url); throw CancellationError() }
                    model.canvas.drawing = try PKDrawing(data: Data(contentsOf: url))
                    await store.removePreview(url)
                }
                model.hasStrokes = !model.canvas.drawing.strokes.isEmpty
                ready = true
            } catch { problem = "The saved drawing could not be opened. The original is preserved." }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sulatSecurityRevoked)) { _ in model.canvas.drawing = PKDrawing(); ready = false; dismiss() }
    }
    private func saveDrawing() {
        do {
            guard journal.status == .ready, !model.canvas.drawing.strokes.isEmpty else { throw AttachmentStore.Failure.invalid }
            let url = try AttachmentWorkingFiles.directory().appendingPathComponent("Drawing.drawing")
            try model.canvas.drawing.dataRepresentation().write(to: url, options: [.atomic, .completeFileProtection]); save(url)
        } catch { problem = "Draw something before saving, or check available storage." }
    }

}
struct DrawingCanvas: UIViewRepresentable {
    let canvas: PKCanvasView
    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput; canvas.tool = PKInkingTool(.pen, color: .black, width: 3)
        canvas.backgroundColor = .white; return canvas
    }
    func updateUIView(_ uiView: PKCanvasView, context: Context) {}
}

struct AudioRecordingView: View {
    let entryID: UUID
    let save: (JournalAttachment) -> Void
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.journalPalette) private var palette
    @State private var revoked = false
    @State private var recorder: AVAudioRecorder?
    @State private var file: URL?
    @State private var seconds = 0
    @State private var playback: AVPlayer?
    @State private var playbackURL: URL?
    @State private var secured: JournalAttachment?
    @State private var encryption: Task<Void, Never>?
    @State private var previewTask: Task<Void, Never>?
    @State private var stopped = false
    @State private var problem: String?
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        NavigationStack {
            ScrollView {
            VStack(spacing: 24) {
                Text("\(seconds / 60):\(String(format: "%02d", seconds % 60))").font(.largeTitle).monospacedDigit()
                Text(stopped ? "Recording stopped. Save or discard." : "Audio is recorded locally.")
                Text("Save recording to keep it. Leaving this screen discards unsaved audio.").font(.footnote)
                if let problem { Text(problem) }
                Button("Stop recording") { stop() }.disabled(recorder?.isRecording != true)
                if secured != nil { Button("Play recording") { play() } }
                if stopped && secured == nil {
                    if encryption != nil { ProgressView("Encrypting recording…") }
                    else { Button("Retry encryption") { secure() } }
                }
                Button("Save recording") { if let secured { save(secured) } }.disabled(secured == nil)
                Button("Discard", role: .destructive) { dismiss() }
            }.frame(maxWidth: .infinity).padding(24).buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
            }.background(palette.background.color).foregroundStyle(palette.text.color).navigationTitle("Record audio")
        }.task {
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard !Task.isCancelled, !revoked, journal.status == .ready else { return }
            guard allowed else { problem = "Microphone access is off. Enable it in Settings to record; writing still works."; return }
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker]); try session.setActive(true)
                let url = try AttachmentWorkingFiles.directory().appendingPathComponent("Recording.m4a")
                file = url
                let value = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 128000, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
                guard value.prepareToRecord() else { throw AttachmentStore.Failure.unavailable }
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
                guard value.record() else { throw AttachmentStore.Failure.unavailable }; recorder = value
            } catch { problem = "Recording could not start. Check microphone access and storage." }
        }
        .onReceive(timer) { _ in
            guard recorder?.isRecording == true else { return }
            seconds += 1
            let size = file.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0
            if seconds >= 1800 || size >= JournalAttachment.maximumBytes - 65536 { stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sulatSecurityRevoked)) { _ in
            revoked = true; recorder?.stop(); encryption?.cancel(); clearPlayback(); secured = nil
            if let file { AttachmentWorkingFiles.remove(file); self.file = nil }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            dismiss()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in stop() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { notification in
            let raw = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue ?? 0
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
            if recorder != nil && reason != .categoryChange { stop(); clearPlayback() }
        }
        .onChange(of: phase) { _, value in
            if value != .active { stop(); clearPlayback() }
            else if stopped && secured == nil { secure() }
        }
        .onDisappear {
            recorder?.stop(); encryption?.cancel(); clearPlayback()
            if let file { AttachmentWorkingFiles.remove(file) }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    private func stop() {
        recorder?.stop(); if recorder != nil { stopped = true; secure() }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    private func secure() {
        guard !revoked, journal.status == .ready, encryption == nil, secured == nil, let file, let store = journal.attachmentStore else { return }
        let epoch = journal.accessEpoch
        let token = UIApplication.shared.beginBackgroundTask(withName: "Encrypt recording")
        encryption = Task {
            defer { encryption = nil; if token != .invalid { UIApplication.shared.endBackgroundTask(token) } }
            do {
                _ = try await AttachmentMedia.prepare(file, kind: .audio, smaller: false)
                try Task.checkCancellation()
                guard !revoked, journal.status == .ready, epoch == journal.accessEpoch else { throw CancellationError() }
                let value = try await store.importFile(file, entryID: entryID, kind: .audio, name: "Recording.m4a", type: UTType.mpeg4Audio.identifier)
                try Task.checkCancellation()
                guard !revoked, journal.status == .ready, epoch == journal.accessEpoch else { throw CancellationError() }
                secured = value
                AttachmentWorkingFiles.remove(file); self.file = nil; problem = nil
            } catch { problem = "Recording is not saved yet. Unlock your device and retry encryption, or discard." }
        }
    }
    private func play() {
        guard !revoked, journal.status == .ready, let secured, let store = journal.attachmentStore else { return }
        clearPlayback()
        let epoch = journal.accessEpoch
        previewTask = Task {
            do {
                let url = try await store.preview(secured)
                if Task.isCancelled || revoked || journal.status != .ready || epoch != journal.accessEpoch { await store.removePreview(url); return }
                playbackURL = url; playback = AVPlayer(url: url); playback?.allowsExternalPlayback = false; playback?.play()
            } catch { problem = "The recording could not be previewed. Its encrypted file is preserved." }
        }
    }
    private func clearPlayback() {
        previewTask?.cancel(); playback?.pause(); playback?.replaceCurrentItem(with: nil); playback = nil
        let prior = playbackURL; playbackURL = nil
        if let prior { Task { await journal.attachmentStore?.removePreview(prior) } }
    }
}

struct AttachmentThumbnailView: View {
    let thumbnail: AttachmentThumbnail
    @Environment(JournalSession.self) private var journal
    @Environment(\.scenePhase) private var phase
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit() } else { Image(systemName: "photo") } }
            .frame(width: 56, height: 56).accessibilityHidden(true)
            .task(id: phase) {
                let epoch = journal.accessEpoch
                guard phase == .active, let store = journal.attachmentStore else { return }
                do {
                    let url = try await store.preview(thumbnail.descriptor)
                    if !Task.isCancelled, journal.status == .ready, epoch == journal.accessEpoch { image = UIImage(data: try Data(contentsOf: url)) }
                    await store.removePreview(url)
                } catch { image = nil }
            }
            .onReceive(NotificationCenter.default.publisher(for: .sulatSecurityRevoked)) { _ in image = nil }
            .onDisappear { image = nil }
            .onChange(of: phase) { _, value in if value != .active { image = nil } }
    }
}
