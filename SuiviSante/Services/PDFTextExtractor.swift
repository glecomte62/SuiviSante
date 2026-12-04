import Foundation
import PDFKit

enum PDFTextExtractor {
    static func text(of url: URL) -> String {
        guard url.pathExtension.lowercased() == "pdf", let doc = PDFDocument(url: url) else { return "" }
        return (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n")
    }
}
