import XCTest
@testable import SuiviSante

final class FolderScannerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fm = FileManager.default
        for dir in ["ORL", "DENTISTE", ".suivisante", "Vide"] {
            try fm.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        for file in ["ORL/b.pdf", "ORL/a.pdf", "ORL/.DS_Store", "DENTISTE/x.pdf", "racine.pdf", ".suivisante/db"] {
            try Data("x".utf8).write(to: root.appendingPathComponent(file))
        }
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func testScan() throws {
        let cats = try FolderScanner.scan(root: root)
        XCTAssertEqual(cats.map(\.name), ["DENTISTE", "ORL", "Vide"])
        XCTAssertEqual(cats[1].files.map(\.lastPathComponent), ["a.pdf", "b.pdf"])
        XCTAssertTrue(cats[2].files.isEmpty)
    }

    func testUniqueDestination() {
        let dir = root.appendingPathComponent("ORL")
        XCTAssertEqual(FolderScanner.uniqueDestination(for: "a.pdf", in: dir).lastPathComponent, "a (2).pdf")
        XCTAssertEqual(FolderScanner.uniqueDestination(for: "c.pdf", in: dir).lastPathComponent, "c.pdf")
    }

    func testRelativePath() {
        let f = root.appendingPathComponent("ORL/a.pdf")
        XCTAssertEqual(FolderScanner.relativePath(of: f, root: root), "ORL/a.pdf")
    }
}
