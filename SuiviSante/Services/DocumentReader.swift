import AppKit
import Foundation
import ImageIO
import PDFKit
import Vision

/// Texte d'un document : PDF (couche texte, sinon OCR page par page), image (OCR), Word (.docx).
enum DocumentReader {
    struct ReadResult: Sendable {
        var text: String
        var usedOCR: Bool
    }

    enum ReadError: LocalizedError, Equatable {
        case unsupported(String), unreadable, empty, passwordProtected, notDownloaded

        var errorDescription: String? {
            switch self {
            case .unsupported(let ext): "Format non pris en charge (.\(ext))"
            case .unreadable: "Fichier illisible ou endommagé"
            case .empty: "Aucun texte trouvé, même par reconnaissance de caractères"
            case .passwordProtected: "PDF protégé par mot de passe"
            case .notDownloaded: "Fichier iCloud non téléchargé"
            }
        }
    }

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff"]
    static let supportedExtensions: Set<String> = imageExtensions.union(["pdf", "docx"])
    static func isSupported(_ url: URL) -> Bool { supportedExtensions.contains(url.pathExtension.lowercased()) }

    /// Seuil sous lequel une page PDF est considérée comme scannée.
    static let minimumPageText = 50

    static func read(_ url: URL) async throws -> ReadResult {
        let ext = url.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else { throw ReadError.unsupported(ext) }
        try await ensureDownloaded(url)
        let result: ReadResult
        switch ext {
        case "pdf": result = try await readPDF(url)
        case "docx": result = try await MainActor.run { try readDocx(url) }
        default:
            guard let cg = loadImage(url) else { throw ReadError.unreadable }
            result = ReadResult(text: try await ocr(cg), usedOCR: true)
        }
        guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadError.empty }
        return result
    }

    /// Fichier iCloud non encore local : lance le téléchargement et attend (60 s au plus).
    private static func ensureDownloaded(_ url: URL) async throws {
        func isLocal() -> Bool {
            guard let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
                  v.isUbiquitousItem == true else { return true }
            guard let status = v.ubiquitousItemDownloadingStatus else { return true }
            return status == .current
        }
        guard !isLocal() else { return }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        for _ in 0..<120 {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 500_000_000)
            if isLocal() { return }
        }
        throw ReadError.notDownloaded
    }

    /// Image décodée avec l'orientation EXIF appliquée, côté le plus long limité à 4096 px.
    static func loadImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096,
            kCGImageSourceShouldCache: false,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func readPDF(_ url: URL) async throws -> ReadResult {
        guard let doc = PDFDocument(url: url) else { throw ReadError.unreadable }
        if doc.isLocked, !doc.unlock(withPassword: "") { throw ReadError.passwordProtected }
        var pages: [String] = []
        var usedOCR = false
        var renderFailures = 0
        var ocrPages = 0
        for i in 0..<doc.pageCount {
            try Task.checkCancellation()
            guard let page = doc.page(at: i) else { continue }
            let text = page.string ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimumPageText {
                pages.append(text)
            } else {
                ocrPages += 1
                if let cg = render(page) {
                    usedOCR = true
                    pages.append(try await ocr(cg))
                } else {
                    renderFailures += 1
                }
            }
        }
        if ocrPages > 0, renderFailures == ocrPages, pages.isEmpty { throw ReadError.unreadable }
        return ReadResult(text: pages.joined(separator: "\n\n"), usedOCR: usedOCR)
    }

    private static func readDocx(_ url: URL) throws -> ReadResult {
        do {
            let s = try NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
                                           documentAttributes: nil)
            return ReadResult(text: s.string, usedOCR: false)
        } catch {
            throw ReadError.unreadable
        }
    }

    /// Page rendue pour l'OCR (CoreGraphics pur) : zone visible, rotation de la page prise en compte,
    /// échelle 2× limitée à 4096 px, fond blanc.
    static func render(_ page: PDFPage) -> CGImage? {
        guard let pageRef = page.pageRef else { return nil }
        let box = page.bounds(for: .cropBox)
        let rotated = page.rotation % 180 != 0
        let width = rotated ? box.height : box.width
        let height = rotated ? box.width : box.height
        guard width > 0, height > 0 else { return nil }
        let scale = min(2, 4096 / max(width, height))
        let pixelW = max(1, Int((width * scale).rounded())), pixelH = max(1, Int((height * scale).rounded()))
        guard let ctx = CGContext(data: nil, width: pixelW, height: pixelH, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: pixelW, height: pixelH))
        ctx.scaleBy(x: CGFloat(pixelW) / width, y: CGFloat(pixelH) / height)
        let target = CGRect(x: 0, y: 0, width: width, height: height)
        ctx.concatenate(pageRef.getDrawingTransform(.cropBox, rect: target, rotate: 0, preserveAspectRatio: true))
        ctx.drawPDFPage(pageRef)
        return ctx.makeImage()
    }

    /// Langues d'OCR souhaitées, filtrées selon ce que Vision gère ; ne fait jamais échouer la requête.
    static func recognitionLanguages(for request: RecognizeTextRequest) -> [Locale.Language] {
        let supported = request.supportedRecognitionLanguages
        func isSupported(_ l: Locale.Language) -> Bool {
            supported.contains { $0.minimalIdentifier == l.minimalIdentifier || $0 == l }
        }
        var wanted = [Locale.Language(identifier: "fr-FR")]
        let dutch = ["nl-BE", "nl-NL"].map { Locale.Language(identifier: $0) }.first(where: isSupported)
        if let dutch { wanted.append(dutch) }
        wanted.append(Locale.Language(identifier: "en-US"))
        let filtered = wanted.filter(isSupported)
        return filtered.isEmpty ? [Locale.Language(identifier: "fr-FR")] : filtered
    }

    static func ocr(_ image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = recognitionLanguages(for: request)
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
