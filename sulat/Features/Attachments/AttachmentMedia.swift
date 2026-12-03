import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import Foundation
import UIKit
import PencilKit

@MainActor enum AttachmentMedia {
    @concurrent static func thumbnail(_ source: URL, kind: JournalAttachment.Kind, maximum: CGFloat = 320) async throws -> URL? {
        var image: UIImage?
        if kind == .photo {
            guard let data = CGImageSourceCreateWithURL(source as CFURL, nil), let cg = CGImageSourceCreateThumbnailAtIndex(data, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maximum, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { throw AttachmentStore.Failure.invalid }
            image = UIImage(cgImage: cg)
        } else if kind == .video {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
            generator.appliesPreferredTrackTransform = true; generator.maximumSize = CGSize(width: maximum, height: maximum)
            let result = try await generator.image(at: .zero)
            image = UIImage(cgImage: result.image)
        } else if kind == .drawing {
            let drawing = try PKDrawing(data: Data(contentsOf: source))
            if !drawing.bounds.isEmpty {
                image = drawing.image(from: drawing.bounds, scale: min(1, maximum / max(drawing.bounds.width, drawing.bounds.height)))
            }
        }
        guard let bytes = image?.jpegData(compressionQuality: 0.8) else { return nil }
        let url = try AttachmentWorkingFiles.directory().appendingPathComponent("Thumbnail.jpg")
        try bytes.write(to: url, options: [.atomic, .completeFileProtection]); return url
    }
    static func prepare(_ source: URL, kind: JournalAttachment.Kind, smaller: Bool) async throws -> URL {
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= JournalAttachment.maximumBytes else { throw AttachmentStore.Failure.tooLarge }
        if kind == .photo {
            return try await Task.detached {
                guard let image = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(image) > 0 else { throw AttachmentStore.Failure.invalid }
                guard smaller else { return source }
                try Task.checkCancellation()
                guard let scaled = CGImageSourceCreateThumbnailAtIndex(image, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2048, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { throw AttachmentStore.Failure.invalid }
                let target = try AttachmentWorkingFiles.directory().appendingPathComponent("Image.jpg")
                guard let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw AttachmentStore.Failure.invalid }
                CGImageDestinationAddImage(destination, scaled, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
                guard CGImageDestinationFinalize(destination) else { AttachmentWorkingFiles.remove(target); throw AttachmentStore.Failure.invalid }
                return target
            }.value
        }
        if kind == .video || kind == .audio {
            let asset = AVURLAsset(url: source)
            let tracks = try await asset.loadTracks(withMediaType: kind == .video ? .video : .audio)
            guard !tracks.isEmpty else { throw AttachmentStore.Failure.invalid }
            guard smaller && kind == .video else { return source }
            guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality), exporter.supportedFileTypes.contains(.mp4) else { throw AttachmentStore.Failure.unavailable }
            let target = try AttachmentWorkingFiles.directory().appendingPathComponent("Video.mp4")
            var completed = false
            defer { if !completed { AttachmentWorkingFiles.remove(target) } }
            exporter.outputURL = target; exporter.outputFileType = .mp4
            exporter.exportAsynchronously {}
            do {
                while exporter.status == .waiting || exporter.status == .exporting || exporter.status == .unknown {
                    try await Task.sleep(for: .milliseconds(100))
                    try Task.checkCancellation()
                }
            } catch { exporter.cancelExport(); throw error }
            guard exporter.status == .completed else { throw AttachmentStore.Failure.unavailable }
            completed = true; return target
        }
        return source
    }
}
