import AVFoundation
import PencilKit
import UIKit
import PDFKit
import UniformTypeIdentifiers
import Testing
@testable import sulat

@MainActor struct AttachmentMediaTests {
    @Test func nativeVideoConversionAndPDFPreviewFixtures() async throws {
        let root = try AttachmentWorkingFiles.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let video = root.appendingPathComponent("Synthetic.mov")
        let writer = try AVAssetWriter(outputURL: video, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        writer.add(input); #expect(writer.startWriting()); writer.startSession(atSourceTime: .zero)
        var pixel: CVPixelBuffer?
        #expect(CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32ARGB, nil, &pixel) == kCVReturnSuccess)
        let buffer = try #require(pixel)
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddress(buffer), 127, CVPixelBufferGetDataSize(buffer))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        for frame in 0..<10 {
            var waits = 0
            while !input.isReadyForMoreMediaData, waits < 100 { try await Task.sleep(for: .milliseconds(10)); waits += 1 }
            #expect(input.isReadyForMoreMediaData)
            #expect(adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)))
        }
        input.markAsFinished(); await writer.finishWriting()
        #expect(writer.status == .completed)
        #expect(try await AttachmentMedia.prepare(video, kind: .video, smaller: false) == video)
        let converted = try await AttachmentMedia.prepare(video, kind: .video, smaller: true)
        defer { AttachmentWorkingFiles.remove(converted) }
        #expect(converted.pathExtension == "mp4")
        #expect(!(try await AVURLAsset(url: converted).loadTracks(withMediaType: .video)).isEmpty)
        let thumbnail = try #require(try await AttachmentMedia.thumbnail(video, kind: .video))
        defer { AttachmentWorkingFiles.remove(thumbnail) }
        #expect(UIImage(contentsOfFile: thumbnail.path) != nil)
        let pdf = PDFDocument()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200)).image { context in UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 200, height: 200)) }
        pdf.insert(try #require(PDFPage(image: image)), at: 0)
        let document = root.appendingPathComponent("Synthetic.pdf"); #expect(pdf.write(to: document))
        #expect(PDFDocument(url: document)?.pageCount == 1)
    }
    @Test func nativeImageAudioAndDrawingFixturesValidate() async throws {
        let root = try AttachmentWorkingFiles.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let imageURL = root.appendingPathComponent("Synthetic.png")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 1800)).image { context in
            UIColor.systemBlue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 3000, height: 1800))
        }
        try #require(image.pngData()).write(to: imageURL)
        let original = try await AttachmentMedia.prepare(imageURL, kind: .photo, smaller: false)
        #expect(original == imageURL)
        let small = try await AttachmentMedia.prepare(imageURL, kind: .photo, smaller: true)
        defer { AttachmentWorkingFiles.remove(small) }
        let decoded = try #require(UIImage(contentsOfFile: small.path))
        #expect(max(decoded.size.width, decoded.size.height) <= 2048)
        let invalid = root.appendingPathComponent("Invalid.png"); try Data("Synthetic invalid media".utf8).write(to: invalid)
        await #expect(throws: (any Error).self) { try await AttachmentMedia.prepare(invalid, kind: .photo, smaller: false) }
        let audio = root.appendingPathComponent("Synthetic.caf")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4410)); buffer.frameLength = 4410
        buffer.floatChannelData![0].initialize(repeating: 0, count: 4410)
        do { let file = try AVAudioFile(forWriting: audio, settings: format.settings); try file.write(from: buffer) }
        #expect(try await AttachmentMedia.prepare(audio, kind: .audio, smaller: false) == audio)
        let drawing = PKDrawing()
        #expect(try PKDrawing(data: drawing.dataRepresentation()).strokes.isEmpty)
    }
}
