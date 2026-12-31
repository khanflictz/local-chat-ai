import AppKit
import Foundation
import ImageIO
import PDFKit
import Vision

struct ChatError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct Attachment {
    var text = "", images = [String]()
    static func ocr(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
    static func raster(_ url: URL) throws -> CGImage {
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800,
        ]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
            let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
        else { throw ChatError("Cannot read image.") }
        return img
    }
    mutating func add(_ url: URL, vision: Bool) throws {
        guard url.isFileURL, let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes < 65_000_000 else {
            throw ChatError("Use a file under 65 MB.")
        }
        var body = ""
        switch url.pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "heic", "tiff", "tif", "webp", "bmp":
            let img = try Self.raster(url)
            if vision {
                guard images.count < 2,
                    let data = NSBitmapImageRep(cgImage: img).representation(using: .jpeg, properties: [.compressionFactor: 0.86])
                else { throw ChatError("Use at most two images per turn.") }
                images.append(data.base64EncodedString())
                body = "[Attached image]"
            } else {
                body = try Self.ocr(img)
            }
        case "pdf":
            guard let doc = PDFDocument(url: url), !doc.isLocked, doc.pageCount <= 80 else {
                throw ChatError("Choose an unlocked PDF of up to 80 pages.")
            }
            for i in 0..<doc.pageCount {
                guard let page = doc.page(at: i) else { throw ChatError("Unreadable page.") }
                var words = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if words.count < 8 {
                    let img = page.thumbnail(of: NSSize(width: 1650, height: 2150), for: .mediaBox)
                    if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                        let scan = try Self.ocr(cg)
                        if scan.count > words.count { words = scan }
                    }
                }
                body += "\nPage \(i+1)\n" + (words.isEmpty ? "[No readable text]" : words)
                guard body.count <= 100000 else { throw ChatError("PDF exceeds 100,000 characters. Choose fewer pages.") }
            }
        case "xlsx":
            let p = Process()
            let out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            p.arguments = ["-I", "-B", Bundle.main.url(forResource: "sheet", withExtension: "py")!.path, url.path]
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            try p.run()
            let bytes = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw ChatError("Could not extract this workbook. Try CSV.") }
            body = String(decoding: bytes, as: UTF8.self)
        case "docx", "doc", "rtf":
            let kind: NSAttributedString.DocumentType =
                url.pathExtension.lowercased() == "docx" ? .officeOpenXML : (url.pathExtension.lowercased() == "doc" ? .docFormat : .rtf)
            body = try NSAttributedString(data: Data(contentsOf: url), options: [.documentType: kind], documentAttributes: nil).string
        case "txt", "md", "csv", "tsv", "log", "json", "py", "sh", "yaml", "yml", "xml":
            var encoding = String.Encoding.utf8
            body = try String(contentsOf: url, usedEncoding: &encoding)
        default: throw ChatError("Choose a picture, PDF, Word document, XLSX, CSV or text file.")
        }
        if body.isEmpty {
            throw ChatError("No readable text in " + url.lastPathComponent + ". For pictures, pick a model marked with an eye.")
        }
        text += "\nFile: " + url.lastPathComponent + "\n" + body
        if text.count > 100000 { throw ChatError("Use up to 100,000 extracted characters per request.") }
    }
}
