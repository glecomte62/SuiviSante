import AppKit
import Foundation
import PDFKit
import Vision

/// Texte d'un document : PDF (couche texte, sinon OCR page par page), image (OCR), Word (.docx).
enum DocumentReader {
    struct ReadResult: Sendable {
        var text: String
        var usedOCR: Bool
    }

    enum ReadError: LocalizedError, Equatable {
        case unsupported(String), unreadable, empty

        var errorDescription: String? {
            switch self {
            case .unsupported(let ext): "Format non pris en charge (.\(ext))"
            case .unreadable: "Fichier illisible ou endommagé"
            case .empty: "Aucun texte trouvé, même par reconnaissance de caractères"
            }
        }
    }

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "tif", "tiff"]
    static let supportedExtensions: Set<String> = imageExtensions.union(["pdf", "docx"])
    static func isSupported(_ url: URL) -> Bool { supportedExtensions.contains(url.pathExtension.lowercased()) }

    /// Seuil sous lequel une page PDF est considérée comme scannée.
    static let minimumPageText = 50

    static func read(_ url: URL) async throws -> ReadResult {
        let ext = url.pathExtension.lowercased()
        let result: ReadResult
        switch ext {
        case "pdf": result = try await readPDF(url)
        case "docx": result = try readDocx(url)
        case _ where imageExtensions.contains(ext):
            guard let image = NSImage(contentsOf: url),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw ReadError.unreadable }
            result = ReadResult(text: try await ocr(cg), usedOCR: true)
        default: throw ReadError.unsupported(ext)
        }
        guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadError.empty }
        return result
    }

    private static func readPDF(_ url: URL) async throws -> ReadResult {
        guard let doc = PDFDocument(url: url) else { throw ReadError.unreadable }
        var pages: [String] = []
        var usedOCR = false
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let text = page.string ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimumPageText {
                pages.append(text)
            } else if let cg = render(page) {
                usedOCR = true
                pages.append(try await ocr(cg))
            }
        }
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

    /// Page rendue à 2× pour l'OCR.
    static func render(_ page: PDFPage) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let size = NSSize(width: bounds.width * 2, height: bounds.height * 2)
        return page.thumbnail(of: size, for: .mediaBox).cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    static func ocr(_ image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "fr-FR"), Locale.Language(identifier: "nl-BE"),
                                        Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
