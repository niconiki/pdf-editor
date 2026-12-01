import AppKit
import PDFKit
import XCTest
@testable import PDFOps

final class PDFOpsTests: XCTestCase {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pdfops-\(UUID().uuidString)")

    override func setUpWithError() throws { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    /// PDF con tre righe di testo a interlinea 18, come un paragrafo.
    func paragraphPDF(font name: String = "Helvetica") -> PDFDocument {
        var box = CGRect(x: 0, y: 0, width: 400, height: 300)
        let data = NSMutableData()
        let ctx = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        let font = NSFont(name: name, size: 14)!
        for (i, s) in ["Prima riga del blocco", "Seconda riga gp", "Terza riga finale"].enumerated() {
            ctx.textPosition = CGPoint(x: 50, y: 200 - CGFloat(i) * 18)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font])), ctx)
        }
        ctx.endPDFPage()
        ctx.closePDF()
        return PDFDocument(data: data as Data)!
    }

    func textImage(_ text: String) -> NSImage {
        let image = NSImage(size: NSSize(width: 900, height: 250))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 900, height: 250).fill()
        text.draw(at: NSPoint(x: 40, y: 80), withAttributes: [.font: NSFont.systemFont(ofSize: 80), .foregroundColor: NSColor.black])
        image.unlockFocus()
        return image
    }

    /// Riquadro dei pixel scuri, in pixel con y dall'alto.
    func ink(_ image: CGImage) -> CGRect {
        let rep = NSBitmapImageRep(cgImage: image)
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide where (rep.colorAt(x: x, y: y)?.brightnessComponent ?? 1) < 0.5 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    func testCombinePDFsAndImages() throws {
        let a = dir.appendingPathComponent("a.pdf"), b = dir.appendingPathComponent("b.png")
        XCTAssertTrue(paragraphPDF().write(to: a))
        try NSBitmapImageRep(data: textImage("x").tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: b)
        let doc = try PDFOps.combine([a, b, a], into: PDFDocument())
        XCTAssertEqual(doc.pageCount, 3)
        XCTAssertThrowsError(try PDFOps.combine([dir.appendingPathComponent("manca.pdf")], into: doc))
        XCTAssertEqual(doc.pageCount, 3)
    }

    func testRenderFollowsRotation() {
        let page = paragraphPDF().page(at: 0)!
        page.rotation = 90
        let image = PDFOps.render(page, dpi: 72)!
        XCTAssertEqual([image.width, image.height], [300, 400])
    }

    func testBlockDetectionAndFaithfulRedraw() {
        for font in ["Helvetica", "Times New Roman"] {
            let page = paragraphPDF(font: font).page(at: 0)!
            let before = ink(PDFOps.render(page, dpi: 288)!)
            let lines = PDFOps.textLines(on: page, at: CGPoint(x: 80, y: 186)) // clic sulla riga centrale
            XCTAssertEqual(lines.count, 3, font)
            let (block, cover) = PDFOps.makeBlock(from: lines, on: page)!
            XCTAssertEqual(block.text.string, "Prima riga del blocco\nSeconda riga gp\nTerza riga finale")
            page.addAnnotation(cover)
            page.addAnnotation(block)
            let after = ink(PDFOps.render(page, dpi: 288)!)
            // il testo sotto la copertura non torna modificabile
            XCTAssertTrue(PDFOps.textLines(on: page, at: CGPoint(x: 80, y: 186)).isEmpty)
            // a 288 dpi 4 px = 1 punto: il testo ridisegnato deve cadere sopra l'originale
            for (x, y) in [(before.minX, after.minX), (before.minY, after.minY), (before.maxX, after.maxX), (before.maxY, after.maxY)] {
                XCTAssertEqual(x, y, accuracy: 4, font)
            }
        }
    }

    func testBackgroundColorOnDarkPage() {
        var box = CGRect(x: 0, y: 0, width: 200, height: 200)
        let data = NSMutableData()
        let ctx = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(red: 0.1, green: 0.15, blue: 0.35, alpha: 1))
        ctx.fill(box)
        ctx.endPDFPage()
        ctx.closePDF()
        let color = PDFOps.backgroundColor(of: PDFDocument(data: data as Data)!.page(at: 0)!, near: CGRect(x: 50, y: 50, width: 100, height: 20))
        XCTAssertLessThan(color.brightnessComponent, 0.5)
        XCTAssertGreaterThan(color.blueComponent, color.redComponent)
    }

    func testTextBlockAndImageSurviveSave() {
        let doc = paragraphPDF(), page = doc.page(at: 0)!
        let text = NSAttributedString(string: "Nuovo testo", attributes: [.font: NSFont.boldSystemFont(ofSize: 16), .foregroundColor: NSColor.red])
        page.addAnnotation(TextBlock(bounds: CGRect(x: 50, y: 60, width: 200, height: 20), text: text))
        page.addAnnotation(ImageAnnotation(image: textImage("IMG"), bounds: CGRect(x: 50, y: 230, width: 180, height: 50)))

        let reopened = PDFDocument(data: doc.dataRepresentation()!)!
        PDFOps.restoreBlocks(in: reopened)
        let blocks = reopened.page(at: 0)!.annotations.compactMap { $0 as? TextBlock }
        XCTAssertEqual(blocks.map(\.text.string), ["Nuovo testo"])
        XCTAssertEqual(blocks[0].bounds, CGRect(x: 50, y: 60, width: 200, height: 20))
        // l'immagine è ancora disegnata: nella sua zona (alto della pagina) c'è inchiostro
        let rep = NSBitmapImageRep(cgImage: PDFOps.render(reopened.page(at: 0)!, dpi: 72)!)
        let dark = (0..<70).contains { y in (50..<230).contains { x in (rep.colorAt(x: x, y: y)?.brightnessComponent ?? 1) < 0.5 } }
        XCTAssertTrue(dark)
    }

    func testOCRMakesPageSearchable() throws {
        let scan = PDFDocument() // una pagina si può disegnare solo se appartiene a un documento
        scan.insert(PDFPage(image: textImage("Ciao mondo 123"))!, at: 0)
        let page = scan.page(at: 0)!
        XCTAssertTrue((scan.string ?? "").isEmpty)
        let lines = try PDFOps.recognize(PDFOps.render(page, dpi: 144)!)
        let doc = PDFDocument()
        doc.insert(PDFOps.searchablePage(from: page, lines: lines)!, at: 0)
        let text = PDFDocument(data: doc.dataRepresentation()!)!.string ?? ""
        XCTAssertTrue(text.contains("Ciao mondo 123"), text)
    }

    func testCompressProtectExport() throws {
        // immagine "rumorosa" salvata senza perdita più una riga di testo: come una scansione con OCR
        let side = 1200
        var px = [UInt8](repeating: 0, count: side * side * 4)
        for i in 0..<px.count { px[i] = UInt8((i / 7 + Int.random(in: 0..<24)) % 256) }
        let noise = px.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
        }
        var box = CGRect(x: 0, y: 0, width: 600, height: 600)
        let data = NSMutableData()
        let ctx = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        for _ in 0..<2 {
            ctx.beginPDFPage(nil)
            ctx.draw(noise, in: box)
            ctx.textPosition = CGPoint(x: 50, y: 200)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Seconda riga", attributes: [.font: NSFont(name: "Helvetica", size: 14)!])), ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        let doc = PDFDocument(data: data as Data)!

        let plain = dir.appendingPathComponent("plain.pdf"), small = dir.appendingPathComponent("small.pdf")
        XCTAssertTrue(doc.write(to: plain))
        XCTAssertTrue(doc.write(to: small, withOptions: PDFOps.compressOptions))
        let size = { (u: URL) in try u.resourceValues(forKeys: [.fileSizeKey]).fileSize! }
        XCTAssertLessThan(try size(small), try size(plain))
        XCTAssertTrue(PDFDocument(url: small)!.string!.contains("Seconda riga")) // il testo resta testo

        let locked = dir.appendingPathComponent("locked.pdf")
        XCTAssertTrue(doc.write(to: locked, withOptions: [.userPasswordOption: "segreta", .ownerPasswordOption: "segreta"]))
        let reopened = PDFDocument(url: locked)!
        XCTAssertTrue(reopened.isLocked)
        XCTAssertFalse(reopened.unlock(withPassword: "sbagliata"))
        XCTAssertTrue(reopened.unlock(withPassword: "segreta"))

        let images = try PDFOps.exportImages(doc, to: dir.appendingPathComponent("out.png"), jpeg: false)
        XCTAssertEqual(images.map(\.lastPathComponent), ["out-1.png", "out-2.png"])
        XCTAssertThrowsError(try PDFOps.exportImages(doc, to: dir.appendingPathComponent("out.png"), jpeg: false)) // non sovrascrive
        for ext in ["txt", "docx"] {
            let url = dir.appendingPathComponent("out.\(ext)")
            try PDFOps.exportText(doc, to: url)
            XCTAssertGreaterThan(try size(url), 20)
        }
    }
}
