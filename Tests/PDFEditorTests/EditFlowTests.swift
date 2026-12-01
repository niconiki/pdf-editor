import AppKit
import PDFKit
import XCTest
@testable import PDFEditor
@testable import PDFOps

/// Percorre il flusso di modifica con clic simulati, senza mostrare finestre.
final class EditFlowTests: XCTestCase {
    func samplePDF() -> Data {
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let data = NSMutableData()
        let ctx = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        let font = NSFont(name: "Times New Roman", size: 16)!
        for (i, s) in ["1. PRODOTTO", "Riassunto delle Caratteristiche", "Classe di rimborso: A", "Prezzo al pubblico: 38,79"].enumerated() {
            ctx.textPosition = CGPoint(x: 70, y: 480 - CGFloat(i) * 20)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font])), ctx)
        }
        ctx.endPDFPage()
        ctx.closePDF()
        return data as Data
    }

    func click(_ view: EditorPDFView, page: PDFPage, at point: CGPoint, count: Int = 1, drag: CGSize? = nil) {
        let inWindow = view.convert(view.convert(point, from: page), to: nil)
        func event(_ type: NSEvent.EventType, _ location: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: 0, windowNumber: view.window!.windowNumber,
                               context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
        }
        // il clic su un blocco apre un ciclo che segue il mouse: metto già in coda trascinamento e rilascio
        if let drag {
            view.window!.postEvent(event(.leftMouseDragged, NSPoint(x: inWindow.x + drag.width, y: inWindow.y + drag.height)), atStart: false)
        }
        view.window!.postEvent(event(.leftMouseUp, inWindow), atStart: false)
        view.mouseDown(with: event(.leftMouseDown, inWindow))
        view.window!.discardEvents(matching: .any, before: nil)
    }

    func testEditExistingTextFormatSaveAndReopen() throws {
        _ = NSApplication.shared
        let doc = Document()
        try doc.read(from: samplePDF(), ofType: "com.adobe.pdf")
        doc.makeWindowControllers()
        let controller = try XCTUnwrap(doc.windowControllers.first as? WindowController)
        let window = try XCTUnwrap(controller.window)
        window.layoutIfNeeded()
        let view = controller.pdfView
        view.layoutDocumentView()
        let page = try XCTUnwrap(view.document?.page(at: 0))

        // (il clic in modalità Leggi passa a PDFKit, che attende il rilascio del mouse: non simulabile qui)
        // In modalità Modifica il paragrafo diventa un blocco con l'editor aperto
        view.editMode = true
        click(view, page: page, at: CGPoint(x: 100, y: 445))
        let block = try XCTUnwrap(view.selected as? TextBlock)
        XCTAssertEqual(block.text.string.components(separatedBy: "\n").count, 4)
        // mentre si scrive il blocco non è sulla pagina: sotto l'editor resta solo la copertura
        XCTAssertEqual(page.annotations.count, 1)
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)

        // Chiudere senza toccare nulla non lascia tracce nel documento
        view.commitEditor()
        XCTAssertTrue(page.annotations.isEmpty)
        XCTAssertFalse(doc.isDocumentEdited)
        _ = editor

        // Clic sulla maniglia mentre l'editor è aperto: il blocco resta, pronto da trascinare
        click(view, page: page, at: CGPoint(x: 100, y: 445))
        let grabbed = try XCTUnwrap(view.selected as? TextBlock)
        click(view, page: page, at: CGPoint(x: grabbed.bounds.maxX + 2, y: grabbed.bounds.minY - 2))
        XCTAssertTrue(view.selected === grabbed)
        XCTAssertNil(window.firstResponder as? NSTextView)
        view.delete(nil)
        page.annotations.forEach { page.removeAnnotation($0) } // tolgo anche la copertura per ripartire puliti

        // Riapro, scrivo, formatto
        click(view, page: page, at: CGPoint(x: 100, y: 445))
        let typing = try XCTUnwrap(window.firstResponder as? NSTextView)
        typing.insertText("NUOVO ", replacementRange: NSRange(location: 0, length: 0))
        view.commitEditor()
        let edited = try XCTUnwrap(page.annotations.compactMap { $0 as? TextBlock }.first)
        XCTAssertTrue(edited.text.string.hasPrefix("NUOVO 1. PRODOTTO"))
        XCTAssertEqual(page.annotations.count, 2) // copertura + blocco
        XCTAssertTrue(doc.isDocumentEdited)

        // Annulla toglie blocco e copertura; ripeti li rimette con il testo sopra la copertura
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        doc.undoManager?.undo()
        XCTAssertTrue(page.annotations.isEmpty)
        doc.undoManager?.redo()
        XCTAssertEqual(page.annotations.count, 2)
        XCTAssertTrue(page.annotations.last === edited)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        click(view, page: page, at: CGPoint(x: edited.bounds.midX, y: edited.bounds.midY)) // seleziona il blocco
        XCTAssertTrue(view.selected === edited)
        view.toggleBold(nil)
        let font = try XCTUnwrap(edited.text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        XCTAssertTrue(NSFontManager.shared.traits(of: font).contains(.boldFontMask))

        // Nuovo testo libero
        controller.addText(nil)
        click(view, page: page, at: CGPoint(x: 70, y: 700))
        let fresh = try XCTUnwrap(window.firstResponder as? NSTextView)
        fresh.insertText("Testo aggiunto", replacementRange: NSRange(location: 0, length: 0))
        view.commitEditor()
        XCTAssertEqual(page.annotations.compactMap { $0 as? TextBlock }.count, 2)

        // Annulla e ripeti. NSUndoManager raggruppa i passi per giro di run loop: lo faccio girare tra un gesto e l'altro.
        let undo = try XCTUnwrap(doc.undoManager)
        let tick = { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        tick()
        click(view, page: page, at: CGPoint(x: edited.bounds.midX, y: edited.bounds.midY))
        let start = edited.bounds
        view.duplicate(nil)
        tick()
        XCTAssertEqual(page.annotations.compactMap { $0 as? TextBlock }.count, 3)
        view.delete(nil) // elimina la copia, che è selezionata
        tick()
        XCTAssertEqual(page.annotations.compactMap { $0 as? TextBlock }.count, 2)
        undo.undo() // torna la copia
        XCTAssertEqual(page.annotations.compactMap { $0 as? TextBlock }.count, 3)
        undo.undo() // sparisce la copia
        XCTAssertEqual(page.annotations.compactMap { $0 as? TextBlock }.count, 2)
        undo.redo()
        XCTAssertEqual(page.annotations.compactMap { $0 as? TextBlock }.count, 3)
        undo.undo()
        XCTAssertEqual(edited.bounds, start)

        // Trascino il blocco dalla maniglia: si sposta, e ⌘Z lo rimette a posto
        tick()
        let scale = view.scaleFactor
        click(view, page: page, at: CGPoint(x: edited.bounds.maxX, y: edited.bounds.minY), drag: CGSize(width: 30 * scale, height: 20 * scale))
        tick()
        XCTAssertEqual(edited.bounds.minX, start.minX + 30, accuracy: 0.5)
        XCTAssertEqual(edited.bounds.minY, start.minY + 20, accuracy: 0.5)
        XCTAssertEqual(edited.bounds.size, start.size)
        undo.undo()
        XCTAssertEqual(edited.bounds, start)

        // Pagine: inserisco una pagina vuota e annullo
        controller.insertBlankPage(nil)
        tick()
        XCTAssertEqual(doc.pdf.pageCount, 2)
        undo.undo()
        XCTAssertEqual(doc.pdf.pageCount, 1)
        XCTAssertTrue(doc.pdf.page(at: 0) === page)

        // Salvo e riapro: i blocchi restano modificabili
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pdf-editor-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try doc.write(to: url, ofType: "com.adobe.pdf")
        let reopened = Document()
        try reopened.read(from: Data(contentsOf: url), ofType: "com.adobe.pdf")
        let texts = reopened.pdf.page(at: 0)!.annotations.compactMap { ($0 as? TextBlock)?.text.string }
        XCTAssertEqual(texts.count, 2)
        XCTAssertTrue(texts.contains("Testo aggiunto"))
        XCTAssertTrue(reopened.pdf.string?.contains("NUOVO") == true || texts.contains { $0.hasPrefix("NUOVO") })
        doc.close()
    }
}
