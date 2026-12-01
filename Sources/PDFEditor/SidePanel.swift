import AppKit

/// Pannello sinistro in stile «Modifica» di Acrobat.
final class SidePanel: NSView {
    let search = NSSearchField()
    private let pdfView: EditorPDFView
    private let fontPopup = NSPopUpButton()
    private let sizeBox = NSComboBox()
    private let colorWell = NSColorWell()
    private let lineField = NSTextField()
    private let kernField = NSTextField()
    private let alignments: [NSTextAlignment] = [.left, .center, .right, .justified]

    init(pdfView: EditorPDFView) {
        self.pdfView = pdfView
        super.init(frame: .zero)

        let mode = NSSegmentedControl(labels: ["Leggi", "Modifica"], trackingMode: .selectOne,
                                      target: self, action: #selector(setMode(_:)))
        mode.selectedSegment = pdfView.editMode ? 1 : 0

        search.placeholderString = "Cerca nel documento"
        search.sendsWholeSearchString = true // cerca solo a Invio, non a ogni tasto
        search.target = self
        search.action = #selector(find(_:))

        fontPopup.addItems(withTitles: NSFontManager.shared.availableFontFamilies)
        fontPopup.target = self
        fontPopup.action = #selector(setFamily(_:))

        sizeBox.addItems(withObjectValues: [8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 32, 36, 48, 60, 72].map(String.init))
        sizeBox.target = self
        sizeBox.action = #selector(setSize(_:))
        colorWell.target = self
        colorWell.action = #selector(setColor(_:))

        let styles = NSSegmentedControl(labels: ["G", "C", "S"], trackingMode: .momentary,
                                        target: self, action: #selector(toggleStyle(_:)))
        let align = NSSegmentedControl(images: ["text.alignleft", "text.aligncenter", "text.alignright", "text.justify"].map {
            NSImage(systemSymbolName: $0, accessibilityDescription: nil) ?? NSImage()
        }, trackingMode: .selectOne, target: self, action: #selector(setAlignment(_:)))

        for (field, action) in [(lineField, #selector(setLineHeight(_:))), (kernField, #selector(setKern(_:)))] {
            field.placeholderString = "pt"
            field.target = self
            field.action = action
        }

        // Apri e Salva sempre a portata di mano, senza passare dalla barra dei menu.
        let file = NSStackView(views: [("Apri", "folder", "openDocument:"), ("Salva", "square.and.arrow.down", "saveDocument:")].map {
            let button = NSButton(title: $0.0, image: NSImage(systemSymbolName: $0.1, accessibilityDescription: nil) ?? NSImage(),
                                  target: nil, action: Selector($0.2))
            button.imagePosition = .imageLeading
            return button
        })
        file.distribution = .fillEqually

        let stack = NSStackView(views: [
            file, mode, search,
            header("FORMATTA IL TESTO"), fontPopup,
            NSStackView(views: [sizeBox, colorWell]),
            NSStackView(views: [styles, align]),
            NSStackView(views: [NSTextField(labelWithString: "Interlinea"), lineField]),
            NSStackView(views: [NSTextField(labelWithString: "Spaziatura"), kernField]),
            header("MODIFICA PAGINA"),
            button("Ruota", "rotate.right", "rotateRight:"),
            button("Inserisci da file", "doc.badge.plus", "insertFromFile:"),
            button("Pagina vuota", "doc", "insertBlankPage:"),
            button("Elimina", "trash", "deletePages:"),
            button("Estrai", "arrow.up.doc", "extractPages:"),
            header("AGGIUNGI CONTENUTO"),
            button("Testo", "textformat", "addText:"),
            button("Immagine", "photo", "addImage:"),
            header("ALTRE OPZIONI"),
            button("Combina file", "doc.on.doc", "combineFiles:"),
            button("Riconosci testo (OCR)", "text.viewfinder", "runOCR:"),
            button("Comprimi", "arrow.down.right.and.arrow.up.left", "compress:"),
            button("Proteggi", "lock", "protect:"),
            button("Esporta", "square.and.arrow.up", "exportAs:"),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        var constraints = [
            widthAnchor.constraint(equalToConstant: 230),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ]
        for view in [file, mode, search, fontPopup] {
            constraints.append(view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24))
        }
        NSLayoutConstraint.activate(constraints)
    }

    required init?(coder: NSCoder) { fatalError("non usato") }

    /// Mostra nei controlli il formato del testo in modifica.
    func reflect() {
        guard let attributes = pdfView.currentAttributes() else { return }
        if let font = attributes[.font] as? NSFont {
            fontPopup.selectItem(withTitle: font.familyName ?? "")
            sizeBox.stringValue = String(format: "%g", font.pointSize)
        }
        if let color = attributes[.foregroundColor] as? NSColor { colorWell.color = color }
    }

    private func header(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        return label
    }

    /// Target nil: l'azione segue la catena dei responder fino a finestra, documento o app.
    private func button(_ title: String, _ symbol: String, _ action: String) -> NSButton {
        let button = NSButton(title: title, image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage(),
                              target: nil, action: Selector(action))
        button.isBordered = false
        button.imagePosition = .imageLeading
        button.alignment = .left
        return button
    }

    // MARK: - Azioni

    @objc private func setMode(_ sender: NSSegmentedControl) { pdfView.editMode = sender.selectedSegment == 1 }

    @objc private func find(_ sender: NSSearchField) { pdfView.findNext(sender.stringValue) }

    @objc private func setFamily(_ sender: NSPopUpButton) {
        guard let family = sender.titleOfSelectedItem else { return }
        convertFonts { NSFontManager.shared.convert($0, toFamily: family) }
    }

    @objc private func setSize(_ sender: NSComboBox) {
        let size = CGFloat(sender.doubleValue)
        guard size > 0 else { return }
        convertFonts { NSFontManager.shared.convert($0, toSize: size) }
    }

    @objc private func setColor(_ sender: NSColorWell) {
        pdfView.format { storage, range in storage.addAttribute(.foregroundColor, value: sender.color, range: range) }
    }

    @objc private func toggleStyle(_ sender: NSSegmentedControl) {
        switch sender.selectedSegment {
        case 0: pdfView.toggleBold(nil)
        case 1: pdfView.toggleItalic(nil)
        default: pdfView.toggleUnderline(nil)
        }
    }

    @objc private func setAlignment(_ sender: NSSegmentedControl) {
        let alignment = alignments[sender.selectedSegment]
        changeParagraphs { $0.alignment = alignment }
    }

    @objc private func setLineHeight(_ sender: NSTextField) {
        let height = CGFloat(sender.doubleValue)
        changeParagraphs { $0.minimumLineHeight = height; $0.maximumLineHeight = height }
    }

    @objc private func setKern(_ sender: NSTextField) {
        pdfView.format { storage, range in storage.addAttribute(.kern, value: sender.doubleValue, range: range) }
    }

    private func convertFonts(_ convert: (NSFont) -> NSFont) {
        pdfView.format { storage, range in
            storage.enumerateAttribute(.font, in: range) { value, run, _ in
                guard let font = value as? NSFont else { return }
                storage.addAttribute(.font, value: convert(font), range: run)
            }
        }
    }

    /// Gli stili di paragrafo valgono per tutto il blocco, non solo per la selezione.
    private func changeParagraphs(_ change: (NSMutableParagraphStyle) -> Void) {
        pdfView.format { storage, _ in
            let all = NSRange(location: 0, length: storage.length)
            storage.enumerateAttribute(.paragraphStyle, in: all) { value, run, _ in
                let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
                change(style)
                storage.addAttribute(.paragraphStyle, value: style, range: run)
            }
        }
    }
}
