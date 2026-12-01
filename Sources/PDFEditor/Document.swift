import AppKit
import PDFKit
import PDFOps

/// PDFDocument che avvisa a ogni modifica delle pagine, da qualunque parte arrivi
/// (menu, trascinamento delle miniature, OCR): così il documento risulta "modificato".
final class TrackedPDF: PDFDocument {
    var onChange: () -> Void = {}

    override func insert(_ page: PDFPage, at index: Int) { super.insert(page, at: index); onChange() }
    override func removePage(at index: Int) { super.removePage(at: index); onChange() }
    override func exchangePage(at indexA: Int, withPageAt indexB: Int) {
        super.exchangePage(at: indexA, withPageAt: indexB)
        onChange()
    }
}

/// Chiede una password con un campo oscurato. nil se l'utente annulla.
func promptPassword(_ message: String, info: String = "") -> String? {
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = info
    let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    alert.accessoryView = field
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Annulla")
    alert.window.initialFirstResponder = field
    return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
}

@objc(PDFEditorDocument)
final class Document: NSDocument {
    var pdf = TrackedPDF() { didSet { adopt() } }
    /// Password da riapplicare a ogni salvataggio (vuoto = nessuna protezione).
    var writeOptions: [PDFDocumentWriteOption: Any] = [:]

    override init() {
        super.init()
        pdf.insert(PDFOps.blankPage(), at: 0)
        adopt()
    }

    static func openUntitled(_ pdf: TrackedPDF, writeOptions: [PDFDocumentWriteOption: Any] = [:]) {
        let doc = Document()
        doc.writeOptions = writeOptions
        doc.fileType = "com.adobe.pdf"
        doc.pdf = pdf
        NSDocumentController.shared.addDocument(doc)
        doc.makeWindowControllers()
        doc.showWindows()
        doc.updateChangeCount(.changeDone)
    }

    private func adopt() {
        PDFOps.restoreBlocks(in: pdf)
        pdf.onChange = { [weak self] in self?.updateChangeCount(.changeDone) }
        windowControllers.forEach { ($0 as? WindowController)?.reload() }
    }

    override class var autosavesInPlace: Bool { false }

    override func makeWindowControllers() {
        let controller = WindowController()
        addWindowController(controller)
        controller.reload()
    }

    // Leggo da Data e non dall'URL: salvando sopra lo stesso file PDFKit non resta appeso al file sostituito.
    override func read(from data: Data, ofType typeName: String) throws {
        guard let loaded = TrackedPDF(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        var options: [PDFDocumentWriteOption: Any] = [:]
        while loaded.isLocked {
            guard let password = promptPassword("Il PDF è protetto da password.", info: "Inserisci la password per aprirlo.")
            else { throw CocoaError(.userCancelled) }
            if loaded.unlock(withPassword: password) {
                // senza queste opzioni il primo salvataggio toglierebbe la protezione in silenzio
                options = [.userPasswordOption: password, .ownerPasswordOption: password]
            }
        }
        writeOptions = options
        pdf = loaded
    }

    override func write(to url: URL, ofType typeName: String) throws {
        windowControllers.forEach { ($0 as? WindowController)?.pdfView.commitEditor() }
        guard pdf.write(to: url, withOptions: writeOptions.isEmpty ? nil : writeOptions) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
