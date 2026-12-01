import AppKit
import PDFKit
import PDFOps
import UniformTypeIdentifiers

final class WindowController: NSWindowController {
    let pdfView = EditorPDFView(frame: .zero)
    private let thumbnails = PDFThumbnailView()
    private lazy var panel = SidePanel(pdfView: pdfView)
    private weak var exportPanel: NSSavePanel?

    private var doc: Document? { document as? Document }
    private static let exportFormats: [(title: String, type: UTType)] = [
        ("Immagini PNG", .png), ("Immagini JPEG", .jpeg), ("Testo (.txt)", .plainText),
        ("Word (.docx, solo testo)", UTType("org.openxmlformats.wordprocessingml.document") ?? .data),
    ]

    convenience init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 860),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.minSize = NSSize(width: 900, height: 760)
        window.center()
        self.init(window: window)

        pdfView.autoScales = true
        pdfView.onChange = { [weak self] in self?.doc?.updateChangeCount(.changeDone) }
        pdfView.onSelection = { [weak self] in self?.panel.reflect() }
        thumbnails.pdfView = pdfView
        thumbnails.thumbnailSize = NSSize(width: 100, height: 140)
        thumbnails.allowsDragging = true
        thumbnails.allowsMultipleSelection = true

        let content = NSView()
        for view in [panel, pdfView, thumbnails] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
            view.topAnchor.constraint(equalTo: content.topAnchor).isActive = true
            view.bottomAnchor.constraint(equalTo: content.bottomAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            pdfView.leadingAnchor.constraint(equalTo: panel.trailingAnchor),
            thumbnails.leadingAnchor.constraint(equalTo: pdfView.trailingAnchor),
            thumbnails.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            thumbnails.widthAnchor.constraint(equalToConstant: 150),
        ])
        window.contentView = content
    }

    func reload() {
        pdfView.document = doc?.pdf
    }

    // MARK: Utilità

    private func info(_ message: String, _ detail: String = "") {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        alert.beginSheetModal(for: window)
    }

    /// Pagine selezionate nelle miniature, altrimenti la pagina corrente.
    private var targetPages: [PDFPage] {
        let selected = thumbnails.selectedPages ?? []
        return selected.isEmpty ? [pdfView.currentPage].compactMap { $0 } : selected
    }

    private func openFiles(_ types: [UTType], multiple: Bool, then body: @escaping ([URL]) -> Void) {
        guard let window else { return }
        let open = NSOpenPanel()
        open.allowedContentTypes = types
        open.allowsMultipleSelection = multiple
        open.beginSheetModal(for: window) { response in
            if response == .OK { body(open.urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) }
        }
    }

    private func save(_ types: [UTType], name: String, accessory: NSView? = nil, then body: @escaping (URL) -> Void) -> NSSavePanel? {
        guard let window else { return nil }
        let save = NSSavePanel()
        save.allowedContentTypes = types
        save.nameFieldStringValue = name
        save.accessoryView = accessory
        save.beginSheetModal(for: window) { response in
            if response == .OK, let url = save.url { body(url) }
        }
        return save
    }

    private var baseName: String { (doc?.displayName as NSString?)?.deletingPathExtension ?? "documento" }

    // MARK: Pagine

    /// Registra l'elenco attuale delle pagine (e le rotazioni): ⌘Z lo ripristina. Va chiamata prima di cambiarle.
    private func recordPagesUndo() {
        guard let doc else { return }
        let pdf = doc.pdf
        let pages = (0..<pdf.pageCount).compactMap { pdf.page(at: $0) }
        let rotations = pages.map(\.rotation)
        doc.undoManager?.registerUndo(withTarget: self) { controller in
            guard controller.doc?.pdf === pdf else { return }
            controller.recordPagesUndo() // ripeti
            controller.pdfView.commitEditor()
            controller.pdfView.select(nil)
            // prima aggiungo, poi tolgo: il documento non resta mai senza pagine
            for (i, page) in pages.enumerated() where pdf.pageCount <= i || pdf.page(at: i) !== page {
                if page.document === pdf { pdf.removePage(at: pdf.index(for: page)) }
                pdf.insert(page, at: i)
            }
            while pdf.pageCount > pages.count { pdf.removePage(at: pdf.pageCount - 1) }
            zip(pages, rotations).forEach { $0.rotation = $1 }
            controller.pdfView.layoutDocumentView()
        }
    }

    private func rotate(by degrees: Int) {
        pdfView.commitEditor()
        recordPagesUndo()
        targetPages.forEach { $0.rotation = ($0.rotation + degrees + 360) % 360 }
        pdfView.layoutDocumentView()
        doc?.updateChangeCount(.changeDone)
    }

    @objc func rotateLeft(_ sender: Any?) { rotate(by: -90) }
    @objc func rotateRight(_ sender: Any?) { rotate(by: 90) }

    @objc func deletePages(_ sender: Any?) {
        guard let pdf = doc?.pdf else { return }
        let pages = targetPages
        guard pages.count < pdf.pageCount else { return info("Un PDF deve avere almeno una pagina.") }
        pdfView.commitEditor()
        pdfView.select(nil)
        recordPagesUndo()
        pages.forEach { pdf.removePage(at: pdf.index(for: $0)) }
    }

    private var insertionIndex: Int {
        guard let pdf = doc?.pdf, let page = pdfView.currentPage else { return 0 }
        return pdf.index(for: page) + 1
    }

    @objc func insertBlankPage(_ sender: Any?) {
        recordPagesUndo()
        doc?.pdf.insert(PDFOps.blankPage(), at: insertionIndex)
    }

    @objc func insertFromFile(_ sender: Any?) {
        openFiles([.pdf, .image], multiple: true) { [weak self] urls in
            guard let self, let pdf = self.doc?.pdf else { return }
            self.recordPagesUndo()
            do { try PDFOps.combine(urls, into: pdf, at: self.insertionIndex) } catch { self.presentError(error) }
        }
    }

    @objc func extractPages(_ sender: Any?) {
        guard let pdf = doc?.pdf else { return }
        pdfView.commitEditor()
        let keep = Set(targetPages.map { pdf.index(for: $0) })
        // Copia passando dai dati: copiare le pagine "vive" perderebbe testo e immagini delle nostre annotazioni.
        guard let data = pdf.dataRepresentation(), let copy = TrackedPDF(data: data) else { return }
        for i in (0..<copy.pageCount).reversed() where !keep.contains(i) { copy.removePage(at: i) }
        Document.openUntitled(copy, writeOptions: doc?.writeOptions ?? [:]) // le pagine estratte restano protette
    }

    // MARK: Contenuto

    @objc func addText(_ sender: Any?) {
        pdfView.commitEditor()
        pdfView.addingText = true
        NSCursor.iBeam.set()
    }

    @objc func addImage(_ sender: Any?) {
        openFiles([.image], multiple: false) { [weak self] urls in
            guard let self, let url = urls.first, let image = NSImage(contentsOf: url), image.size.width > 0 else { return }
            let ratio = image.size.height / image.size.width
            var bounds: CGRect
            if let old = self.pdfView.selected, !(old is TextBlock), let page = old.page {
                // immagine selezionata: la sostituisco tenendo posizione e larghezza
                bounds = CGRect(x: old.bounds.minX, y: old.bounds.maxY - old.bounds.width * ratio,
                                width: old.bounds.width, height: old.bounds.width * ratio)
                let new = ImageAnnotation(image: image, bounds: bounds)
                self.pdfView.recordUndo([self.pdfView.state(old), self.pdfView.absent(new)])
                page.removeAnnotation(old)
                page.addAnnotation(new)
                self.pdfView.select(new)
            } else if let page = self.pdfView.currentPage {
                let box = page.bounds(for: .mediaBox)
                let width = min(image.size.width, box.width / 2)
                bounds = CGRect(x: box.midX - width / 2, y: box.midY - width * ratio / 2, width: width, height: width * ratio)
                let new = ImageAnnotation(image: image, bounds: bounds)
                page.addAnnotation(new)
                self.pdfView.recordUndo([self.pdfView.absent(new)])
                self.pdfView.select(new)
            }
            self.doc?.updateChangeCount(.changeDone)
        }
    }

    // MARK: OCR

    @objc func runOCR(_ sender: Any?) {
        guard let pdf = doc?.pdf else { return }
        pdfView.commitEditor()
        pdfView.select(nil)
        let pages = (0..<pdf.pageCount).compactMap { pdf.page(at: $0) }
            .filter { ($0.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !pages.isEmpty else { return info("Tutte le pagine contengono già testo.") }
        recordPagesUndo()
        Task { @MainActor in
            var done = 0, failure: Error?
            for (i, page) in pages.enumerated() {
                window?.subtitle = "Riconoscimento testo: pagina \(i + 1) di \(pages.count)…"
                guard let image = PDFOps.render(page, dpi: 200) else { continue }
                do {
                    let lines = try await Task.detached { try PDFOps.recognize(image) }.value
                    // nel frattempo la pagina può essere stata eliminata
                    guard !lines.isEmpty, page.document === pdf,
                          let new = PDFOps.searchablePage(from: page, lines: lines) else { continue }
                    let index = pdf.index(for: page)
                    pdf.removePage(at: index)
                    pdf.insert(new, at: index)
                    done += 1
                } catch { failure = error }
            }
            window?.subtitle = ""
            info("Testo riconosciuto in \(done) pagine su \(pages.count).", failure?.localizedDescription ?? "")
        }
    }

    // MARK: Comprimi, proteggi, esporta, stampa

    @objc func compress(_ sender: Any?) {
        guard let doc else { return }
        pdfView.commitEditor()
        _ = save([.pdf], name: baseName + " compresso") { [weak self] url in
            let options = doc.writeOptions.merging(PDFOps.compressOptions) { $1 }
            guard doc.pdf.write(to: url, withOptions: options) else { self?.info("Impossibile salvare il file compresso."); return }
            let format = { (bytes: Int) in ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
            let after = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let before = doc.pdf.dataRepresentation()?.count ?? 0
            self?.info("Copia compressa salvata.", "Da \(format(before)) a \(format(after)). Il documento aperto non è stato modificato.")
        }
    }

    @objc func protect(_ sender: Any?) {
        guard let doc, let password = promptPassword(
            "Proteggi con password", info: "La password verrà chiesta per aprire il PDF. Lascia vuoto per togliere la protezione.") else { return }
        if password.isEmpty {
            doc.writeOptions = [:]
        } else {
            guard promptPassword("Ripeti la password") == password else { return info("Le due password non coincidono.") }
            doc.writeOptions = [.userPasswordOption: password, .ownerPasswordOption: password]
        }
        doc.updateChangeCount(.changeDone)
        info(password.isEmpty ? "Protezione rimossa." : "Password impostata.", "Vale dal prossimo salvataggio.")
    }

    @objc func exportAs(_ sender: Any?) {
        guard let pdf = doc?.pdf else { return }
        pdfView.commitEditor()
        let formats = Self.exportFormats
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
        popup.addItems(withTitles: formats.map(\.title))
        popup.target = self
        popup.action = #selector(exportFormatChanged(_:))
        exportPanel = save([formats[0].type], name: baseName, accessory: popup) { [weak self] url in
            do {
                switch popup.indexOfSelectedItem {
                case 0, 1: try PDFOps.exportImages(pdf, to: url, jpeg: popup.indexOfSelectedItem == 1)
                default: try PDFOps.exportText(pdf, to: url)
                }
            } catch { self?.presentError(error) }
        }
    }

    // Il tipo consentito segue il formato scelto, così il pannello conferma la sovrascrittura del file giusto.
    @objc private func exportFormatChanged(_ sender: NSPopUpButton) {
        exportPanel?.allowedContentTypes = [Self.exportFormats[sender.indexOfSelectedItem].type]
    }

    @objc func printPDF(_ sender: Any?) {
        guard let doc else { return }
        pdfView.commitEditor()
        pdfView.print(with: doc.printInfo, autoRotate: true)
    }

    // MARK: Vista

    @objc func zoomToFit(_ sender: Any?) { pdfView.autoScales = true }
    @objc func focusSearch(_ sender: Any?) { window?.makeFirstResponder(panel.search) }
    @objc func findAgain(_ sender: Any?) { pdfView.findNext(panel.search.stringValue) }
}
