import AppKit
import PDFKit
import Vision
import XCTest
@testable import SuiviSante

final class DocumentReaderTests: XCTestCase {
    private var dir: URL!
    private let sentence = "Docteur Jeanne Fictive compte rendu du 12 mars 2019"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func textImage() -> NSImage {
        let img = NSImage(size: NSSize(width: 1400, height: 300))
        img.lockFocus()
        NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 1400, height: 300).fill()
        (sentence as NSString).draw(at: NSPoint(x: 20, y: 130), withAttributes: [.font: NSFont.systemFont(ofSize: 34),
                                                                                 .foregroundColor: NSColor.black])
        img.unlockFocus()
        return img
    }

    private func writePDF(_ name: String, draw: (CGContext) -> Void) -> URL {
        let url = dir.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let ctx = CGContext(url as CFURL, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        draw(ctx)
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage()
        ctx.closePDF()
        return url
    }

    func testPDFWithText() async throws {
        let url = writePDF("texte.pdf") { _ in
            (self.sentence as NSString).draw(at: NSPoint(x: 40, y: 700), withAttributes: [.font: NSFont.systemFont(ofSize: 14)])
        }
        let r = try await DocumentReader.read(url)
        XCTAssertFalse(r.usedOCR)
        XCTAssertTrue(r.text.contains("Jeanne Fictive"))
    }

    func testScannedPDFUsesOCR() async throws {
        let cg = textImage().cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let url = writePDF("scan.pdf") { ctx in ctx.draw(cg, in: CGRect(x: 0, y: 500, width: 595, height: 128)) }
        let r = try await DocumentReader.read(url)
        XCTAssertTrue(r.usedOCR)
        XCTAssertTrue(r.text.localizedCaseInsensitiveContains("Fictive"), r.text)
    }

    func testImageOCR() async throws {
        let url = dir.appendingPathComponent("photo.png")
        let rep = NSBitmapImageRep(data: textImage().tiffRepresentation!)!
        try rep.representation(using: .png, properties: [:])!.write(to: url)
        let r = try await DocumentReader.read(url)
        XCTAssertTrue(r.usedOCR)
        XCTAssertTrue(r.text.contains("12 mars 2019"), r.text)
    }

    func testOrientedJPEG() async throws {
        let cg = textImage().cgImage(forProposedRect: nil, context: nil, hints: nil)!
        // pixels stockés = image droite tournée de 90° anti-horaire ; orientation EXIF 6 la redresse
        let ctx = CGContext(data: nil, width: 300, height: 1400, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 300, y: 0)
        ctx.rotate(by: .pi / 2)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1400, height: 300))
        let url = dir.appendingPathComponent("orientee.jpg")
        let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        let r = try await DocumentReader.read(url)
        XCTAssertTrue(r.text.localizedCaseInsensitiveContains("Fictive"), r.text)
    }

    func testRotatedScannedPDF() async throws {
        let cg = textImage().cgImage(forProposedRect: nil, context: nil, hints: nil)!
        // contenu tourné de 90° anti-horaire ; la rotation de page à 90° le redresse à l'affichage
        let raw = writePDF("tournee-brut.pdf") { ctx in
            ctx.translateBy(x: 300, y: 100)
            ctx.rotate(by: .pi / 2)
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 595, height: 128))
        }
        let doc = PDFDocument(url: raw)!
        doc.page(at: 0)!.rotation = 90
        let url = dir.appendingPathComponent("tournee.pdf")
        XCTAssertTrue(doc.write(to: url))
        let rendered = DocumentReader.render(PDFDocument(url: url)!.page(at: 0)!)!
        XCTAssertGreaterThan(rendered.width, rendered.height * 1)  // 842 x 595 : largeur/hauteur échangées
        let r = try await DocumentReader.read(url)
        XCTAssertTrue(r.usedOCR)
        XCTAssertTrue(r.text.localizedCaseInsensitiveContains("Fictive"), r.text)
    }

    func testPasswordProtectedPDF() async throws {
        let plain = writePDF("clair.pdf") { _ in
            (self.sentence as NSString).draw(at: NSPoint(x: 40, y: 700), withAttributes: [.font: NSFont.systemFont(ofSize: 14)])
        }
        let url = dir.appendingPathComponent("protege.pdf")
        XCTAssertTrue(PDFDocument(url: plain)!.write(to: url, withOptions: [.userPasswordOption: "x", .ownerPasswordOption: "y"]))
        do { _ = try await DocumentReader.read(url); XCTFail() } catch DocumentReader.ReadError.passwordProtected {}
    }

    func testOCRLanguagesNeverEmpty() {
        let langs = DocumentReader.recognitionLanguages(for: RecognizeTextRequest())
        XCTAssertFalse(langs.isEmpty)
    }

    func testDocx() async throws {
        let url = dir.appendingPathComponent("lettre.docx")
        let s = NSAttributedString(string: sentence)
        let data = try s.data(from: NSRange(location: 0, length: s.length),
                              documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
        try data.write(to: url)
        let r = try await DocumentReader.read(url)
        XCTAssertEqual(r.text.trimmingCharacters(in: .whitespacesAndNewlines), sentence)
    }

    func testUnsupportedAndEmpty() async throws {
        let txt = dir.appendingPathComponent("a.xyz")
        try Data("x".utf8).write(to: txt)
        do { _ = try await DocumentReader.read(txt); XCTFail() } catch DocumentReader.ReadError.unsupported {}
        let blank = writePDF("vide.pdf") { _ in }
        do { _ = try await DocumentReader.read(blank); XCTFail() } catch DocumentReader.ReadError.empty {}
    }
}
