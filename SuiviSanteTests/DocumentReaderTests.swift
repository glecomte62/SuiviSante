import AppKit
import PDFKit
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
