import AppKit
import PDFKit

func withAppKit(_ context: CGContext, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    body()
    NSGraphicsContext.restoreGraphicsState()
}

/// Immagine inserita sulla pagina. Al salvataggio PDFKit ne registra l'aspetto nel file.
public final class ImageAnnotation: PDFAnnotation {
    public var image: NSImage?

    public convenience init(image: NSImage, bounds: CGRect) {
        self.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.image = image
    }

    public override func draw(with box: PDFDisplayBox, in context: CGContext) {
        guard let image else { return super.draw(with: box, in: context) }
        withAppKit(context) { image.draw(in: bounds) }
    }
}

/// Blocco di testo formattato. Il testo è salvato anche come RTF in una chiave privata
/// dell'annotazione, così riaprendo il file il blocco resta modificabile.
public final class TextBlock: PDFAnnotation {
    static let rtfKey = PDFAnnotationKey(rawValue: "/PDFEditorRTF")
    /// Marca le coperture: il testo che nascondono non deve tornare modificabile.
    static let coverKey = PDFAnnotationKey(rawValue: "/PDFEditorCover")
    public static let defaults: [NSAttributedString.Key: Any] = [
        .font: NSFont(name: "Helvetica", size: 12) ?? .systemFont(ofSize: 12), .foregroundColor: NSColor.black,
    ]

    public var text = NSAttributedString() {
        didSet {
            let rtf = text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:])
            setValue((rtf ?? Data()).base64EncodedString(), forAnnotationKey: Self.rtfKey)
        }
    }
    /// Durante la modifica il testo lo mostra l'editor, non l'annotazione.
    public var hideText = false
    /// Copertura del testo originale, se il blocco ne sostituisce uno (vale solo nella sessione corrente).
    public weak var cover: PDFAnnotation?

    // `text` senza valore predefinito: `TextBlock(bounds:)` sceglierebbe il vecchio init di PDFAnnotation,
    // che restituisce un oggetto con le proprietà Swift non inizializzate.
    public convenience init(bounds: CGRect, text: NSAttributedString) {
        self.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.text = text
        // didSet non scatta dentro init: salvo l'RTF a mano
        let rtf = text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:])
        setValue((rtf ?? Data()).base64EncodedString(), forAnnotationKey: Self.rtfKey)
    }

    /// Adatta l'altezza al testo tenendo fermo il bordo superiore.
    public func fitHeight() {
        let h = text.boundingRect(with: CGSize(width: bounds.width, height: .greatestFiniteMagnitude),
                                  options: [.usesLineFragmentOrigin]).height
        bounds = CGRect(x: bounds.minX, y: bounds.maxY - max(h, 10), width: bounds.width, height: max(h, 10))
    }

    public override func draw(with box: PDFDisplayBox, in context: CGContext) {
        guard !hideText else { return }
        // rettangolo più alto del necessario: l'ultima riga non viene mai tagliata dagli arrotondamenti
        withAppKit(context) {
            text.draw(in: CGRect(x: bounds.minX, y: bounds.maxY - 10_000, width: bounds.width, height: 10_000))
        }
    }
}

extension PDFOps {
    /// Dopo aver aperto un file, ritrasforma in `TextBlock` le annotazioni che portano il nostro RTF.
    public static func restoreBlocks(in doc: PDFDocument) {
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            for a in page.annotations where !(a is TextBlock) {
                guard let encoded = a.value(forAnnotationKey: TextBlock.rtfKey) as? String,
                      let data = Data(base64Encoded: encoded),
                      let text = NSAttributedString(rtf: data, documentAttributes: nil) else { continue }
                page.removeAnnotation(a)
                page.addAnnotation(TextBlock(bounds: a.bounds, text: text))
            }
        }
    }

    /// Le righe del paragrafo sotto `point`, dall'alto in basso: righe vicine, allineate e con lo stesso corpo.
    public static func textLines(on page: PDFPage, at point: CGPoint) -> [PDFSelection] {
        func line(_ p: CGPoint) -> PDFSelection? {
            guard let s = page.selectionForLine(at: p),
                  !(s.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return s
        }
        let covered = page.annotations.contains {
            $0.bounds.contains(point) && $0.value(forAnnotationKey: TextBlock.coverKey) != nil
        }
        guard !covered, let first = line(point) else { return [] }
        var lines = [first]
        for dir in [CGFloat(1), -1] { // prima verso l'alto, poi verso il basso
            var cur = first.bounds(for: page)
            while lines.count < 200 {
                var next: (PDFSelection, CGRect)?
                search: for k in [CGFloat(1), 1.3, 1.6] {
                    for x in [cur.minX + 2, cur.midX, cur.maxX - 2] {
                        guard let s = line(CGPoint(x: x, y: cur.midY + dir * k * cur.height)) else { continue }
                        let b = s.bounds(for: page)
                        if dir * (b.midY - cur.midY) > cur.height * 0.5 { next = (s, b); break search }
                    }
                }
                guard let (s, b) = next,
                      abs(b.height - cur.height) < cur.height * 0.25,
                      abs(b.midY - cur.midY) < cur.height * 1.8,
                      abs(b.minX - cur.minX) < 3 || abs(b.midX - cur.midX) < 3 || abs(b.maxX - cur.maxX) < 3
                else { break }
                if dir > 0 { lines.insert(s, at: 0) } else { lines.append(s) }
                cur = b
            }
        }
        return lines
    }

    /// Colore della pagina appena a sinistra di `rect`, per coprire il testo originale senza macchie.
    /// shortcut: su pagine ruotate o con origine non zero il punto è sbagliato, convertire le coordinate se serve.
    public static func backgroundColor(of page: PDFPage, near rect: CGRect) -> NSColor {
        guard let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .white }
        ctx.setFillColor(.white)
        ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        ctx.translateBy(x: -(rect.minX - 2), y: -rect.midY)
        page.draw(with: .mediaBox, to: ctx)
        guard let pixel = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return .white }
        return NSColor(srgbRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }

    /// Sostituisce le righe con un blocco modificabile: una copertura del colore di fondo
    /// e sopra lo stesso testo, con font, colore, interlinea e allineamento rilevati.
    public static func makeBlock(from lines: [PDFSelection], on page: PDFPage) -> (block: TextBlock, cover: PDFAnnotation)? {
        let rects = lines.map { $0.bounds(for: page) }
        guard let top = rects.first, let bottom = rects.last else { return nil }
        let union = rects.reduce(top) { $0.union($1) }
        let n = CGFloat(rects.count)
        let pitch = n > 1 ? (top.minY - bottom.minY) / (n - 1) : top.height

        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = pitch
        style.maximumLineHeight = pitch
        if rects.allSatisfy({ abs($0.minX - union.minX) < 3 }) { style.alignment = .left }
        else if rects.allSatisfy({ abs($0.midX - union.midX) < 3 }) { style.alignment = .center }
        else if rects.allSatisfy({ abs($0.maxX - union.maxX) < 3 }) { style.alignment = .right }

        let text = NSMutableAttributedString()
        for (i, line) in lines.enumerated() {
            let s = NSMutableAttributedString(attributedString: line.attributedString ?? NSAttributedString(string: line.string ?? ""))
            while let last = s.string.unicodeScalars.last, CharacterSet.newlines.contains(last) {
                s.deleteCharacters(in: NSRange(location: s.length - 1, length: 1))
            }
            if i < lines.count - 1 { s.append(NSAttributedString(string: "\n")) }
            s.enumerateAttributes(in: NSRange(location: 0, length: s.length)) { attrs, range, _ in
                s.setAttributes([
                    .font: attrs[.font] ?? TextBlock.defaults[.font]!,
                    .foregroundColor: attrs[.foregroundColor] ?? NSColor.black,
                    .paragraphStyle: style,
                ], range: range)
            }
            text.append(s)
        }

        // Se il font sostitutivo è più largo dell'originale allargo il riquadro, così le righe non vanno a capo.
        let extra = max(0, text.size().width - union.width) + 2
        let x = style.alignment == .center ? union.minX - extra / 2 : style.alignment == .right ? union.minX - extra : union.minX
        // AppKit appoggia ogni riga sul fondo della sua fascia: il fondo dell'ultima coincide con l'originale.
        let block = TextBlock(bounds: CGRect(x: x, y: bottom.minY, width: union.width + extra, height: n * pitch), text: text)

        let color = backgroundColor(of: page, near: union)
        let cover = PDFAnnotation(bounds: union.insetBy(dx: -1, dy: -1), forType: .square, withProperties: nil)
        cover.color = color
        cover.interiorColor = color
        let border = PDFBorder()
        border.lineWidth = 0
        cover.border = border
        cover.setValue("1", forAnnotationKey: TextBlock.coverKey)
        block.cover = cover
        return (block, cover)
    }
}
