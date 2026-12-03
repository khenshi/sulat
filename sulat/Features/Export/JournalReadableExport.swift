import CryptoKit
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

enum JournalReadableExport {
    struct Item: Sendable {
        let value: ProtectedEntryValue
        let mediaRoot: URL
    }
    enum Failure: Error { case empty, invalid, limit }
    static func create(_ items: [Item], options: JournalAuthorization.Export, directory: URL) async throws -> URL {
        guard !items.isEmpty, Set(items.map { $0.value.entry.id }) == options.ids,
              items.allSatisfy({ $0.value.entry.deletedAt == nil }) else { throw Failure.empty }
        for item in items { try item.value.validate() }
        var sections: [String] = [], images: [URL] = []
        let companion = directory.appendingPathComponent("Sulat export", isDirectory: true)
        try FileManager.default.createDirectory(at: companion, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
        var mediaStores: [AttachmentStore] = []
        defer { for store in mediaStores { store.revoke() } }
        for item in items {
            try Task.checkCancellation()
            let entry = item.value.entry
            var lines = [entry.displayTitle, date(entry), entry.draft ? "Draft" : "Journal entry", "", entry.body]
            for mood in item.value.moods where mood.deletedAt == nil {
                lines += ["", "Emotion: \(MoodCheckIn.emojis[mood.level - 1]) \(MoodCheckIn.levels[mood.level - 1]) (\(mood.level)/5)", mood.note]
                if options.tags {
                    let ids = mood.emotionIDs.union(mood.activityIDs)
                    lines.append((MoodVocabulary.builtIns + item.value.vocabulary).filter { ids.contains($0.id) }.map(\.name).joined(separator: ", "))
                }
            }
            if let guided = entry.guided { lines += ["", guided.name]; for prompt in guided.prompts { lines += ["", prompt.text, prompt.response] } }
            if options.tags {
                let names = item.value.labels.filter { entry.tagIDs.contains($0.id) || entry.categoryID == $0.id }.map(\.name)
                if !names.isEmpty { lines += ["", "Labels: " + names.joined(separator: ", ")] }
            }
            if options.location, let location = entry.location {
                lines += ["", "Place: " + location.title]
                if options.coordinates, let point = location.point { lines.append("Coordinates: " + point.label) }
            }
            let store = AttachmentStore(directory: item.mediaRoot, keyID: UUID(), key: SymmetricKey(size: .bits256)); mediaStores.append(store)
            if !entry.activeAttachments.isEmpty { lines += ["", "Attachments"] }
            var references: [String] = []
            for attachment in entry.activeAttachments {
                try Task.checkCancellation()
                lines.append("\(attachment.kind.rawValue.capitalized): \(attachment.name)")
                if let url = attachment.url { lines.append(url.absoluteString) }
                if options.attachments, attachment.kind != .link {
                    let preview = try await store.preview(attachment)
                    do {
                        let ext = UTType(attachment.type)?.preferredFilenameExtension ?? "bin"
                        let relative = UUID().uuidString + "." + ext.filter { $0.isASCII && $0.isLetter || $0.isNumber }.prefix(12)
                        let target = companion.appendingPathComponent(relative)
                        try await JournalBackground.run { try FileManager.default.copyItem(at: preview, to: target); try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path) }
                        references.append(relative)
                        lines.append("Original file: " + relative)
                    } catch { await store.removePreview(preview); throw error }
                    await store.removePreview(preview)
                }
                if options.format == .pdf, let thumbnail = attachment.thumbnail, [.photo, .drawing].contains(attachment.kind) {
                    let preview = try await store.preview(thumbnail.descriptor)
                    let target = directory.appendingPathComponent(UUID().uuidString + ".jpg")
                    do { try FileManager.default.copyItem(at: preview, to: target); images.append(target) }
                    catch { await store.removePreview(preview); throw error }
                    await store.removePreview(preview)
                }
            }
            var section = lines.joined(separator: "\n")
            guard section.utf8.count <= 32 * 1024 * 1024 else { throw Failure.limit }
            if options.format == .markdown {
                section = escapedMarkdown(section)
                section += references.map { "\n\n[Original attachment](\($0))" }.joined()
            }
            sections.append(section)
        }
        try Task.checkCancellation()
        let suffix = options.format == .markdown ? "md" : options.format == .text ? "txt" : "pdf"
        let target = companion.appendingPathComponent("Journal." + suffix)
        let text = sections.joined(separator: "\n\n————\n\n")
        let imageFiles = images
        if options.format == .pdf { try await JournalBackground.run { try pdf(text, images: imageFiles, to: target) } }
        else { try await JournalBackground.run { try Data(text.utf8).write(to: target, options: [.atomic, .completeFileProtection]) } }
        for image in images { try FileManager.default.removeItem(at: image) }
        try Task.checkCancellation()
        return options.attachments ? companion : target
    }
    static func escapedMarkdown(_ text: String) -> String {
        // Escape user syntax, including remote images and HTML; generated relative attachment links are appended separately.
        var result = ""
        for scalar in text {
            if scalar == "&" { result += "&amp;" }
            else if scalar == "<" { result += "&lt;" }
            else if scalar == ">" { result += "&gt;" }
            else { if "\\`*_{}[]()#+-.!|".contains(scalar) { result += "\\" }; result.append(scalar) }
        }
        return result
    }
    private static func date(_ entry: JournalEntry) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: entry.timeZoneID) ?? .gmt; formatter.dateFormat = "yyyy-MM-dd HH:mm zzz"
        return formatter.string(from: entry.eventDate)
    }
    static func pdf(_ text: String, images: [URL], to target: URL) throws {
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842), inset: CGFloat = 48
        let area = bounds.insetBy(dx: inset, dy: inset)
        let storage = NSTextStorage(string: text, attributes: [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black])
        let layout = NSLayoutManager(); storage.addLayoutManager(layout)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        var failure: (any Error)?
        try renderer.writePDF(to: target) { context in
            var end = 0, pages = 0
            while end < layout.numberOfGlyphs || pages == 0 {
                do { try Task.checkCancellation(); guard pages < 10_000 else { throw Failure.limit } }
                catch { failure = error; return }
                let container = NSTextContainer(size: area.size); container.lineFragmentPadding = 0; layout.addTextContainer(container)
                let range = layout.glyphRange(for: container)
                if range.length == 0, layout.numberOfGlyphs > end { failure = Failure.invalid; return }
                context.beginPage(); layout.drawBackground(forGlyphRange: range, at: area.origin); layout.drawGlyphs(forGlyphRange: range, at: area.origin)
                end = NSMaxRange(range); pages += 1
            }
            for url in images {
                do { try Task.checkCancellation() } catch { failure = error; return }
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1400] as CFDictionary) else { failure = Failure.invalid; return }
                context.beginPage()
                let scale = min(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
                UIImage(cgImage: image).draw(in: CGRect(x: inset, y: inset, width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale))
            }
        }
        if let failure { throw failure }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
    }
}
