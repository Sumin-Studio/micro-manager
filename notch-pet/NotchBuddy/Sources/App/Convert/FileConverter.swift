import AppKit
import AVFoundation
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Quick conversions for a dropped file, with system frameworks only (ImageIO, PDFKit, Vision,
/// AVFoundation). Output lands next to the source, never overwriting it.
enum FileConverter {

    struct Target: Identifiable, Hashable, Sendable {
        let id: String        // stable key, e.g. "png"
        let title: String     // pill label
        let ext: String
    }

    enum Kind { case image, pdf, video, audio, text, other }

    static func kind(of url: URL) -> Kind {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return .other }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .text) { return .text }
        return .other
    }

    /// The targets offered for a file, source format excluded.
    static func targets(for url: URL) -> [Target] {
        let ext = url.pathExtension.lowercased()
        switch kind(of: url) {
        case .image:
            var t = [Target(id: "png", title: "PNG", ext: "png"),
                     Target(id: "jpg", title: "JPG", ext: "jpg"),
                     Target(id: "heic", title: "HEIC", ext: "heic"),
                     Target(id: "tiff", title: "TIFF", ext: "tiff")]
            if webpSupported { t.append(Target(id: "webp", title: "WebP", ext: "webp")) }
            t.removeAll { $0.ext == ext || ($0.ext == "jpg" && ext == "jpeg") || ($0.ext == "tiff" && ext == "tif") }
            t.append(Target(id: "half", title: "Half size", ext: ext.isEmpty ? "png" : ext))
            return t
        case .pdf:
            return [Target(id: "txt", title: "Text", ext: "txt"),
                    Target(id: "md", title: "Markdown", ext: "md"),
                    Target(id: "pdfpng", title: "PNG (page 1)", ext: "png")]
        case .video:
            var t = [Target(id: "gif", title: "GIF", ext: "gif"),
                     Target(id: "m4a", title: "Audio only", ext: "m4a"),
                     Target(id: "poster", title: "Poster frame", ext: "jpg")]
            if ext != "mp4" { t.insert(Target(id: "mp4", title: "MP4", ext: "mp4"), at: 0) }
            return t
        case .audio:
            return [Target(id: "m4a", title: "M4A", ext: "m4a")].filter { $0.ext != ext }
        case .text:
            return [Target(id: "pdf", title: "PDF", ext: "pdf")]
        case .other:
            return []
        }
    }

    static let webpSupported: Bool = {
        ((CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []).contains("org.webmproject.webp")
    }()

    /// Where the output goes: beside the source, `name.ext`, or `name-2.ext` if taken.
    static func outputURL(for source: URL, ext: String, suffix: String? = nil) -> URL {
        // A file that only exists in the app's inbox (screen capture, voice attachment) has no
        // folder of its own: those go to Downloads.
        var dir = source.deletingLastPathComponent()
        if dir.path.hasPrefix(HookServer.supportDir.path) {
            dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? dir
        }
        let base = source.deletingPathExtension().lastPathComponent + (suffix.map { "-\($0)" } ?? "")
        var candidate = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-\(n)").appendingPathExtension(ext)
            n += 1
        }
        return candidate
    }

    enum ConvertError: LocalizedError {
        case unreadable, unsupported(String), export(String)
        var errorDescription: String? {
            switch self {
            case .unreadable: return "Couldn't read the file."
            case .unsupported(let s): return "Can't make \(s) from this file."
            case .export(let s): return s
            }
        }
    }

    /// Runs off the main thread; returns the written file.
    static func convert(_ source: URL, to target: Target) async throws -> URL {
        switch target.id {
        case "png", "jpg", "heic", "tiff", "webp":
            return try await Task.detached { try encodeImage(source, ext: target.ext, scale: 1) }.value
        case "half":
            return try await Task.detached { try encodeImage(source, ext: target.ext, scale: 0.5, suffix: "half") }.value
        case "txt", "md":
            return try await Task.detached { try pdfToText(source, ext: target.ext) }.value
        case "pdfpng":
            return try await Task.detached { try pdfFirstPage(source) }.value
        case "pdf":
            return try await Task.detached { try textToPDF(source) }.value
        case "mp4":
            return try await exportMovie(source, preset: AVAssetExportPresetHighestQuality, type: .mp4, ext: "mp4")
        case "m4a":
            return try await exportMovie(source, preset: AVAssetExportPresetAppleM4A, type: .m4a, ext: "m4a")
        case "gif":
            return try await movieToGIF(source)
        case "poster":
            return try await posterFrame(source)
        default:
            throw ConvertError.unsupported(target.title)
        }
    }

    // MARK: Images

    private static func loadImage(_ url: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { throw ConvertError.unreadable }
        return img
    }

    private static func utType(forExt ext: String) -> UTType {
        switch ext {
        case "png": return .png
        case "jpg", "jpeg": return .jpeg
        case "heic": return .heic
        case "tiff", "tif": return .tiff
        case "gif": return .gif
        case "webp": return UTType("org.webmproject.webp") ?? .png
        default: return UTType(filenameExtension: ext) ?? .png
        }
    }

    private static func write(_ image: CGImage, to url: URL, type: UTType, quality: Double = 0.9) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
        else { throw ConvertError.unsupported(type.preferredFilenameExtension ?? "image") }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ConvertError.export("The image could not be written.") }
    }

    private static func scaled(_ image: CGImage, by scale: CGFloat) -> CGImage {
        guard scale != 1 else { return image }
        let w = max(1, Int(CGFloat(image.width) * scale)), h = max(1, Int(CGFloat(image.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? image
    }

    private static func encodeImage(_ source: URL, ext: String, scale: CGFloat, suffix: String? = nil) throws -> URL {
        let img = scaled(try loadImage(source), by: scale)
        let out = outputURL(for: source, ext: ext, suffix: suffix)
        try write(img, to: out, type: utType(forExt: ext))
        return out
    }

    // MARK: PDF

    private static func pdfToText(_ source: URL, ext: String) throws -> URL {
        guard let doc = PDFDocument(url: source) else { throw ConvertError.unreadable }
        var pages: [String] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var text = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.isEmpty { text = ocr(page) }
            pages.append(text)
        }
        let joined: String
        if ext == "md" {
            joined = pages.enumerated().map { "## Page \($0.offset + 1)\n\n\($0.element)" }.joined(separator: "\n\n")
        } else {
            joined = pages.joined(separator: "\n\n")
        }
        let out = outputURL(for: source, ext: ext)
        try joined.write(to: out, atomically: true, encoding: .utf8)
        return out
    }

    /// Scanned page: render and run Vision's text recognizer.
    private static func ocr(_ page: PDFPage) -> String {
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2
        let img = page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
        guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        try? handler.perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }

    private static func pdfFirstPage(_ source: URL) throws -> URL {
        guard let doc = PDFDocument(url: source), let page = doc.page(at: 0) else { throw ConvertError.unreadable }
        let bounds = page.bounds(for: .mediaBox)
        let img = page.thumbnail(of: CGSize(width: bounds.width * 2, height: bounds.height * 2), for: .mediaBox)
        guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw ConvertError.unreadable }
        let out = outputURL(for: source, ext: "png", suffix: "page1")
        try write(cg, to: out, type: .png)
        return out
    }

    private static func textToPDF(_ source: URL) throws -> URL {
        let text = try String(contentsOf: source, encoding: .utf8)
        let out = outputURL(for: source, ext: "pdf")
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        var mediaBox = pageRect
        guard let consumer = CGDataConsumer(url: out as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { throw ConvertError.export("Couldn't create the PDF.") }
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.black]
        let storage = NSTextStorage(string: text, attributes: attrs)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        var glyph = 0
        while glyph < layout.numberOfGlyphs || layout.numberOfGlyphs == 0 {
            let container = NSTextContainer(size: CGSize(width: 512, height: 692))
            layout.addTextContainer(container)
            ctx.beginPDFPage(nil)
            let range = layout.glyphRange(for: container)
            ctx.saveGState()
            NSGraphicsContext.saveGraphicsState()
            // Flipped: NSLayoutManager draws top-down; the PDF context is bottom-up.
            ctx.translateBy(x: 50, y: 742)
            ctx.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            layout.drawGlyphs(forGlyphRange: range, at: .zero)
            NSGraphicsContext.restoreGraphicsState()
            ctx.restoreGState()
            ctx.endPDFPage()
            if range.length == 0 { break }
            glyph = NSMaxRange(range)
        }
        ctx.closePDF()
        return out
    }

    // MARK: Video / audio

    private static func exportMovie(_ source: URL, preset: String, type: AVFileType, ext: String) async throws -> URL {
        let asset = AVURLAsset(url: source)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw ConvertError.unsupported(ext.uppercased())
        }
        let out = outputURL(for: source, ext: ext)
        try await session.export(to: out, as: type)
        return out
    }

    private static func posterFrame(_ source: URL) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        let duration = try await asset.load(.duration)
        let t = CMTime(seconds: min(1, duration.seconds / 2), preferredTimescale: 600)
        let (img, _) = try await gen.image(at: t)
        let out = outputURL(for: source, ext: "jpg", suffix: "poster")
        try write(img, to: out, type: .jpeg)
        return out
    }

    /// Up to 10 s at 12 fps, 480 px wide: a share-sized GIF, not a transcode.
    private static func movieToGIF(_ source: URL) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration).seconds
        let fps = 12.0, maxSeconds = 10.0
        let seconds = min(duration, maxSeconds)
        let count = max(1, Int(seconds * fps))
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 480, height: 480)
        // Nearest frame either way: screen recordings and low-rate clips have gaps longer than a GIF frame.
        gen.requestedTimeToleranceBefore = CMTime(seconds: 1 / fps, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 1 / fps, preferredTimescale: 600)
        let out = outputURL(for: source, ext: "gif")
        guard let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, count, nil)
        else { throw ConvertError.export("Couldn't create the GIF.") }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary
        for i in 0..<count {
            let t = CMTime(seconds: Double(i) / fps, preferredTimescale: 600)
            let (img, _) = try await gen.image(at: t)
            CGImageDestinationAddImage(dest, img, frameProps)
        }
        guard CGImageDestinationFinalize(dest) else { throw ConvertError.export("The GIF could not be written.") }
        return out
    }
}
