import AppKit
import PDFKit
import PDFOps

/// Riquadro tratteggiato con maniglia attorno all'elemento selezionato. Non intercetta il mouse.
private final class SelectionBox: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlAccentColor.setStroke()
        let path = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        path.setLineDash([4, 3], count: 2, phase: 0)
        path.stroke()
        NSColor.controlAccentColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: bounds.maxX - 12, y: 0, width: 12, height: 12)).fill() // in basso a destra
    }
}

/// Fotografia di un'annotazione (pagina nil = non presente), per annulla e ripeti.
struct AnnotationState {
    let annotation: PDFAnnotation
    var page: PDFPage?
    var bounds: CGRect
    var text: NSAttributedString?
}

/// PDFView con la modifica in stile Acrobat: blocchi di testo e immagini selezionabili,
/// spostabili, ridimensionabili; il testo si modifica in un editor sovrapposto alla pagina.
final class EditorPDFView: PDFView, NSTextViewDelegate {
    /// In modalità Modifica un clic su un testo della pagina lo trasforma in blocco modificabile.
    var editMode = false
    /// Il prossimo clic sulla pagina crea un nuovo blocco di testo.
    var addingText = false
    var onChange: () -> Void = {}
    var onSelection: () -> Void = {}

    private(set) var selected: PDFAnnotation? { didSet { layoutOverlay(); onSelection() } }
    private var editor: NSTextView?
    private var editing: TextBlock?
    /// Durante la modifica il blocco è tolto dalla pagina (lo mostra l'editor): PDFKit tiene in memoria
    /// il disegno delle annotazioni e ne lascerebbe sotto una copia vecchia, cioè testo doppio.
    private var editingPage: PDFPage?
    /// Testo di partenza di un blocco appena ricavato dalla pagina: se non cambia, il blocco viene scartato.
    private var untouched: NSAttributedString?
    private var isNewText = false
    /// Com'erano le annotazioni toccate prima di aprire l'editor: è ciò che ⌘Z ripristina.
    private var beforeEditing: [AnnotationState] = []
    /// L'editor ha il suo annulla: finita la modifica i suoi passi non devono restare in quello del documento.
    private var editorUndo = UndoManager()
    private var keyMonitor: Any?
    /// Blocco copiato o tagliato (dentro l'app).
    private static var clipboard: (text: NSAttributedString?, image: NSImage?, bounds: CGRect)?
    private var drag: (from: CGPoint, bounds: CGRect, resize: Bool)?
    private let overlay = SelectionBox()

    override init(frame: NSRect) {
        super.init(frame: frame)
        // Zoom e cambio documento spostano le pagine: editor e riquadro vanno riallineati.
        for name in [Notification.Name.PDFViewScaleChanged, .PDFViewDocumentChanged] {
            NotificationCenter.default.addObserver(forName: name, object: self, queue: .main) { [weak self] note in
                guard let self else { return }
                self.commitEditor()
                if note.name == .PDFViewDocumentChanged { self.selected = nil } else { self.layoutOverlay() }
            }
        }
        // I tasti arrivano alla vista interna di PDFKit, non a questa: li intercetto prima.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) == true ? nil : event
        }
    }

    deinit { keyMonitor.map(NSEvent.removeMonitor) }

    required init?(coder: NSCoder) { fatalError("non usato") }

    // MARK: Annulla

    func state(_ annotation: PDFAnnotation) -> AnnotationState {
        AnnotationState(annotation: annotation, page: annotation.page, bounds: annotation.bounds,
                        text: (annotation as? TextBlock)?.text)
    }

    func absent(_ annotation: PDFAnnotation) -> AnnotationState {
        var s = state(annotation)
        s.page = nil
        return s
    }

    /// Registra come tornare a `states`. Va chiamata con lo stato precedente alla modifica.
    func recordUndo(_ states: [AnnotationState]) {
        undoManager?.registerUndo(withTarget: self) { view in
            view.commitEditor()
            view.recordUndo(states.map { view.state($0.annotation) }) // ripeti
            for s in states {
                let a = s.annotation
                if a.page !== s.page {
                    a.page?.removeAnnotation(a)
                    s.page?.addAnnotation(a)
                }
                a.bounds = s.bounds
                if let block = a as? TextBlock, let text = s.text { block.text = text }
                view.redraw(a)
            }
            view.selected = nil
            view.onChange()
        }
    }

    // MARK: Mouse e tastiera

    private func isOurs(_ a: PDFAnnotation) -> Bool { a.type == "Stamp" }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let page = page(for: point, nearest: false) else {
            commitEditor()
            selected = nil
            return super.mouseDown(with: event)
        }
        let p = convert(point, to: page)
        // Clic sul bordo o sulla maniglia del blocco in modifica: l'utente vuole spostarlo o ridimensionarlo,
        // quindi il blocco va tenuto anche se il testo non è stato toccato.
        let onEditedBlock = editing.map { editingPage === page && $0.bounds.insetBy(dx: -8, dy: -8).contains(p) } ?? false
        commitEditor(keep: onEditedBlock)
        window?.makeFirstResponder(self)
        if addingText {
            addingText = false
            let width = max(60, page.bounds(for: .mediaBox).maxX - p.x - 20)
            let block = TextBlock(bounds: CGRect(x: p.x, y: p.y - 16, width: width, height: 16), text: NSAttributedString())
            page.addAnnotation(block)
            isNewText = true
            return beginEditing(block, before: [absent(block)])
        }
        if let hit = page.annotations.last(where: { isOurs($0) && $0.bounds.insetBy(dx: -8, dy: -8).contains(p) }) {
            selected = hit
            if event.clickCount == 2, let block = hit as? TextBlock { return beginEditing(block, before: [state(block)]) }
            // La maniglia ridimensiona le immagini; un blocco di testo si sposta da qualunque punto, maniglia compresa.
            let corner = CGPoint(x: hit.bounds.maxX, y: hit.bounds.minY)
            drag = (p, hit.bounds, !(hit is TextBlock) && hypot(p.x - corner.x, p.y - corner.y) < 14 / scaleFactor)
            // Seguo il mouse con un ciclo mio: i trascinamenti arrivano alla vista interna di PDFKit, non a questa.
            window?.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration,
                                mode: .eventTracking) { [weak self] event, stop in
                guard let self, let event, event.type == .leftMouseDragged else {
                    self?.endDrag()
                    stop.pointee = true
                    return
                }
                self.dragTo(event)
            }
            return
        }
        selected = nil
        // I campi modulo li gestisce PDFKit e non avvisa: un clic su un campo conta come modifica.
        if page.annotation(at: p)?.type == "Widget" { onChange() }
        if editMode, page.rotation == 0 { // su pagine ruotate le righe non sono orizzontali: il blocco uscirebbe storto
            let lines = PDFOps.textLines(on: page, at: p)
            if let (block, cover) = PDFOps.makeBlock(from: lines, on: page) {
                page.addAnnotation(cover)
                page.addAnnotation(block)
                untouched = block.text
                return beginEditing(block, before: [absent(cover), absent(block)]) // copertura prima: ripetendo, il testo torna sopra
            }
        }
        super.mouseDown(with: event)
    }

    private func dragTo(_ event: NSEvent) {
        guard let drag, let annotation = selected, let page = annotation.page else { return }
        let p = convert(convert(event.locationInWindow, from: nil), to: page)
        let dx = p.x - drag.from.x, dy = p.y - drag.from.y
        if drag.resize { // solo immagini: tengono le proporzioni e l'angolo in alto a sinistra
            let width = max(20, drag.bounds.width + dx)
            let height = width * drag.bounds.height / drag.bounds.width
            annotation.bounds = CGRect(x: drag.bounds.minX, y: drag.bounds.maxY - height, width: width, height: height)
        } else {
            annotation.bounds = drag.bounds.offsetBy(dx: dx, dy: dy)
        }
        layoutOverlay()
    }

    private func endDrag() {
        guard let drag, let annotation = selected else { return }
        self.drag = nil
        guard annotation.bounds != drag.bounds else { return }
        var before = state(annotation)
        before.bounds = drag.bounds
        recordUndo([before])
        onChange()
    }

    /// Tasti sul blocco selezionato (editor chiuso): Canc/Backspace elimina, frecce spostano, Esc deseleziona.
    private func handleKey(_ event: NSEvent) -> Bool {
        // Mentre si scrive ⌘Z e ⇧⌘Z valgono solo per il testo dell'editor, mai per il resto del documento.
        if let editor, event.window === window, window?.firstResponder === editor,
           event.modifierFlags.contains(.command), event.keyCode == 6 {
            if event.modifierFlags.contains(.shift) { editorUndo.redo() } else { editorUndo.undo() }
            return true
        }
        guard selected != nil, editor == nil, let window, event.window === window,
              !(window.firstResponder is NSText), !event.modifierFlags.contains(.command) else { return false }
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.keyCode {
        case 51, 117: delete(nil)
        case 53: selected = nil
        case 123: nudge(-step, 0)
        case 124: nudge(step, 0)
        case 125: nudge(0, -step)
        case 126: nudge(0, step)
        default: return false
        }
        return true
    }

    private func nudge(_ dx: CGFloat, _ dy: CGFloat) {
        guard let annotation = selected else { return }
        recordUndo([state(annotation)])
        annotation.bounds = annotation.bounds.offsetBy(dx: dx, dy: dy)
        layoutOverlay()
        onChange()
    }

    @objc func delete(_ sender: Any?) {
        guard let annotation = selected else { return }
        recordUndo([state(annotation)])
        annotation.page?.removeAnnotation(annotation)
        selected = nil
        onChange()
    }

    // MARK: Copia, taglia, incolla, duplica

    @discardableResult
    private func copySelected() -> Bool {
        guard let annotation = selected else { return false }
        let image = (annotation as? ImageAnnotation)?.image
        let text = (annotation as? TextBlock)?.text
        guard image != nil || text != nil else { NSSound.beep(); return false } // timbro di un altro programma
        Self.clipboard = (text, image, annotation.bounds)
        return true
    }

    override func copy(_ sender: Any?) {
        if selected == nil { super.copy(sender) } else { copySelected() }
    }

    @objc func cut(_ sender: Any?) {
        if copySelected() { delete(nil) }
    }

    @objc func paste(_ sender: Any?) {
        guard let clip = Self.clipboard, let page = currentPage else { return NSSound.beep() }
        let bounds = clip.bounds.offsetBy(dx: 12, dy: -12) // scostato, così si vede che è una copia
        let new: PDFAnnotation = clip.image.map { ImageAnnotation(image: $0, bounds: bounds) }
            ?? TextBlock(bounds: bounds, text: clip.text ?? NSAttributedString())
        Self.clipboard?.bounds = bounds
        page.addAnnotation(new)
        recordUndo([absent(new)])
        selected = new
        onChange()
    }

    @objc func duplicate(_ sender: Any?) {
        if copySelected() { paste(nil) }
    }

    // MARK: Selezione

    func select(_ annotation: PDFAnnotation?) { selected = annotation }

    private func frame(of annotation: PDFAnnotation) -> NSRect? {
        guard let page = annotation.page ?? (annotation === editing ? editingPage : nil), let documentView else { return nil }
        return documentView.convert(convert(annotation.bounds, from: page), from: self)
    }

    private func layoutOverlay() {
        guard let annotation = selected, let frame = frame(of: annotation) else { return overlay.removeFromSuperview() }
        if overlay.superview !== documentView { documentView?.addSubview(overlay) }
        overlay.frame = frame.insetBy(dx: -6, dy: -6)
        overlay.needsDisplay = true
    }

    /// PDFKit non ridisegna da solo un'annotazione il cui contenuto personalizzato è cambiato.
    private func redraw(_ annotation: PDFAnnotation) {
        guard let page = annotation.page else { return }
        page.removeAnnotation(annotation)
        page.addAnnotation(annotation)
    }

    // MARK: Editor di testo

    private func beginEditing(_ block: TextBlock, before: [AnnotationState]) {
        editing = block
        editingPage = block.page
        block.page?.removeAnnotation(block)
        selected = block
        beforeEditing = before
        editorUndo = UndoManager()

        let view = NSTextView(frame: .zero)
        view.isRichText = true
        view.allowsUndo = true
        view.drawsBackground = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.textStorage?.setAttributedString(block.text)
        let attributes = block.text.length > 0 ? block.text.attributes(at: 0, effectiveRange: nil) : TextBlock.defaults
        view.typingAttributes = attributes
        view.insertionPointColor = attributes[.foregroundColor] as? NSColor ?? .black // visibile anche su fondo scuro
        view.delegate = self
        documentView?.addSubview(view)
        editor = view
        layoutEditor()
        window?.makeFirstResponder(view)
    }

    private func layoutEditor() {
        guard let editor, let editing, let frame = frame(of: editing) else { return }
        editor.frame = frame
        editor.bounds = CGRect(origin: .zero, size: editing.bounds.size) // bounds in punti pagina: il testo segue lo zoom
        editor.textContainer?.containerSize = CGSize(width: editing.bounds.width, height: .greatestFiniteMagnitude)
    }

    private func syncEditor() {
        guard let editor, let editing, let storage = editor.textStorage else { return }
        editing.text = NSAttributedString(attributedString: storage)
        editing.fitHeight()
        layoutEditor()
        layoutOverlay()
    }

    func textDidChange(_ notification: Notification) { syncEditor() }

    func undoManager(for view: NSTextView) -> UndoManager? { editorUndo }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(cancelOperation(_:)) else { return false }
        commitEditor() // Esc chiude l'editor tenendo il testo
        return true
    }

    func commitEditor(keep: Bool = false) {
        guard let editor, let block = editing, let storage = editor.textStorage else { return }
        let text = NSAttributedString(attributedString: storage)
        let original = untouched, wasNew = isNewText, before = beforeEditing, page = editingPage
        editingPage = nil
        beforeEditing = []
        self.editor = nil
        editing = nil
        untouched = nil
        isNewText = false
        editor.removeFromSuperview()

        let empty = text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if (!keep && original?.isEqual(to: text) == true) || (empty && block.cover == nil && original == nil) {
            // niente da tenere: testo della pagina non toccato, oppure blocco nuovo lasciato vuoto
            block.cover.map { $0.page?.removeAnnotation($0) }
            selected = nil
        } else {
            block.text = text
            if wasNew { // il riquadro nasce largo fino al margine: lo stringo sul testo scritto
                block.bounds.size.width = min(block.bounds.width, ceil(text.size().width) + 2)
            }
            block.fitHeight()
            page?.addAnnotation(block)
            layoutOverlay()
            // blocco già esistente riaperto e richiuso senza cambiare nulla: niente da annullare
            let unchanged = before.first.map { $0.page != nil && $0.text?.isEqual(to: text) == true } ?? false
            // durante un annulla/ripeti non registro altri passi: sporcherebbero la cronologia
            if !unchanged, undoManager?.isUndoing != true, undoManager?.isRedoing != true {
                recordUndo(before)
                onChange()
            }
        }
        window?.makeFirstResponder(self)
    }

    // MARK: Formattazione

    /// Applica `change` al testo selezionato nell'editor (o a tutto, senza selezione),
    /// oppure all'intero blocco selezionato se l'editor è chiuso.
    func format(_ change: (NSMutableAttributedString, NSRange) -> Void) {
        if let editor, let storage = editor.textStorage {
            if storage.length == 0 { // blocco ancora vuoto: cambio gli attributi con cui si scriverà
                let probe = NSMutableAttributedString(string: " ", attributes: editor.typingAttributes)
                change(probe, NSRange(location: 0, length: 1))
                editor.typingAttributes = probe.attributes(at: 0, effectiveRange: nil)
                return
            }
            let selection = editor.selectedRange()
            let range = selection.length > 0 ? selection : NSRange(location: 0, length: storage.length)
            guard editor.shouldChangeText(in: range, replacementString: nil) else { return } // così ⌘Z annulla anche il formato
            change(storage, range)
            editor.didChangeText()
            onChange()
        } else if let block = selected as? TextBlock, block.text.length > 0 {
            recordUndo([state(block)])
            let text = NSMutableAttributedString(attributedString: block.text)
            change(text, NSRange(location: 0, length: text.length))
            block.text = text
            block.fitHeight()
            redraw(block)
            layoutOverlay()
            onChange()
        }
    }

    /// Attributi del punto di inserimento o dell'inizio del blocco selezionato, per aggiornare il pannello.
    func currentAttributes() -> [NSAttributedString.Key: Any]? {
        if let editor, let storage = editor.textStorage {
            let location = editor.selectedRange().location
            return location < storage.length ? storage.attributes(at: location, effectiveRange: nil) : editor.typingAttributes
        }
        guard let block = selected as? TextBlock, block.text.length > 0 else { return nil }
        return block.text.attributes(at: 0, effectiveRange: nil)
    }

    func textViewDidChangeSelection(_ notification: Notification) { onSelection() }

    private func toggle(_ trait: NSFontTraitMask) {
        let manager = NSFontManager.shared
        format { text, range in
            let font = text.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
            let on = font.map { manager.traits(of: $0).contains(trait) } ?? false
            text.enumerateAttribute(.font, in: range) { value, sub, _ in
                guard let font = value as? NSFont else { return }
                text.addAttribute(.font, value: on ? manager.convert(font, toNotHaveTrait: trait) : manager.convert(font, toHaveTrait: trait), range: sub)
            }
        }
    }

    @objc func toggleBold(_ sender: Any?) { toggle(.boldFontMask) }
    @objc func toggleItalic(_ sender: Any?) { toggle(.italicFontMask) }
    @objc func toggleUnderline(_ sender: Any?) {
        format { text, range in
            if text.attribute(.underlineStyle, at: range.location, effectiveRange: nil) != nil {
                text.removeAttribute(.underlineStyle, range: range)
            } else {
                text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            }
        }
    }

    // MARK: Ricerca

    func findNext(_ string: String) {
        guard !string.isEmpty, let document else { return }
        guard let found = document.findString(string, fromSelection: currentSelection, withOptions: [.caseInsensitive])
            ?? document.findString(string, fromSelection: nil, withOptions: [.caseInsensitive]) // ricomincia dall'inizio
        else { return NSSound.beep() }
        setCurrentSelection(found, animate: true)
        scrollSelectionToVisible(nil)
    }
}
