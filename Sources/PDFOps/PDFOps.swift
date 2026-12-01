import AppKit
import PDFKit
import Vision

public enum PDFOpsError: LocalizedError {
    case unreadable(String), locked(String), render(Int), noText

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): return "Impossibile leggere «\(name)»: non è un PDF né un'immagine."
        case .locked(let name): return "«\(name)» è protetto da password: aprilo e salvalo senza protezione prima di unirlo."
        case .render(let page): return "Impossibile esportare la pagina \(page)."
        case .noText: return "Il documento non contiene testo. Esegui prima il riconoscimento testo (OCR)."
        }
    }
}

/// Operazioni sui PDF senza interfaccia: tutto ciò che è testabile vive qui.
public enum PDFOps {
    public static let compressOptions: [PDFDocumentWriteOption: Any] = [
        .saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true,
    ]

    private static var sourceKey = 0

    /// Copia le pagine di `source` tenendolo in vita: una pagina copiata legge ancora
    /// i dati dal documento d'origine, e se questo viene rilasciato il contenuto va perso al salvataggio.
    static func copyPages(of source: PDFDocument) -> [PDFPage] {
        (0..<source.pageCount).compactMap { source.page(at: $0)?.copy() as? PDFPage }.map {
            objc_setAssociatedObject($0, &sourceKey, source, .OBJC_ASSOCIATION_RETAIN)
            return $0
        }
    }

    public static func blankPage() -> PDFPage {
        let page = PDFPage()
        page.setBounds(CGRect(x: 0, y: 0, width: 595, height: 842), for: .mediaBox) // A4
        return page
    }

    /// Inserisce PDF e immagini, nell'ordine dato, dentro `doc` a partire da `index` (in coda se nil).
    @discardableResult
    public static func combine(_ urls: [URL], into doc: PDFDocument, at index: Int? = nil) throws -> PDFDocument {
        var pages: [PDFPage] = [] // prima leggo tutto: se un file è illeggibile il documento resta intatto
        for url in urls {
            if let pdf = PDFDocument(url: url) {
                guard !pdf.isLocked else { throw PDFOpsError.locked(url.lastPathComponent) }
                pages += copyPages(of: pdf)
            } else if let image = NSImage(contentsOf: url), let page = PDFPage(image: image) {
                pages.append(page)
            } else {
                throw PDFOpsError.unreadable(url.lastPathComponent)
            }
        }
        var i = index ?? doc.pageCount
        for page in pages { doc.insert(page, at: i); i += 1 }
        return doc
    }

    /// Dimensioni della pagina come appare a schermo (rotazione inclusa).
    public static func displaySize(_ page: PDFPage) -> CGSize {
        let s = page.bounds(for: .mediaBox).size
        return page.rotation % 180 == 0 ? s : CGSize(width: s.height, height: s.width)
    }

    public static func render(_ page: PDFPage, dpi: CGFloat) -> CGImage? {
        let size = displaySize(page), k = dpi / 72
        guard let ctx = CGContext(data: nil, width: Int(size.width * k), height: Int(size.height * k),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(.white)
        ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        ctx.scaleBy(x: k, y: k)
        page.draw(with: .mediaBox, to: ctx)
        return ctx.makeImage()
    }

    /// Una immagine per pagina. Con più pagine i file si chiamano `nome-1.png`, `nome-2.png`…
    /// e non sovrascrivono file esistenti (il pannello di salvataggio ha confermato solo `nome.png`).
    @discardableResult
    public static func exportImages(_ doc: PDFDocument, to url: URL, jpeg: Bool, dpi: CGFloat = 150) throws -> [URL] {
        let single = doc.pageCount == 1
        let base = url.deletingPathExtension().lastPathComponent
        var out: [URL] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i), let image = render(page, dpi: dpi),
                  let data = NSBitmapImageRep(cgImage: image).representation(
                      using: jpeg ? .jpeg : .png, properties: jpeg ? [.compressionFactor: 0.85] : [:])
            else { throw PDFOpsError.render(i + 1) }
            let dest = single ? url : url.deletingLastPathComponent()
                .appendingPathComponent("\(base)-\(i + 1).\(url.pathExtension)")
            try data.write(to: dest, options: single ? [] : .withoutOverwriting)
            out.append(dest)
        }
        return out
    }

    /// Solo testo: `.docx` se l'estensione è docx, altrimenti testo UTF-8.
    public static func exportText(_ doc: PDFDocument, to url: URL) throws {
        let text = doc.string ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PDFOpsError.noText }
        if url.pathExtension.lowercased() == "docx" {
            let attributed = NSAttributedString(string: text)
            try attributed.data(from: NSRange(location: 0, length: attributed.length),
                                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
                .write(to: url)
        } else {
            try Data(text.utf8).write(to: url)
        }
    }

    // MARK: OCR

    public typealias OCRLine = (text: String, box: CGRect) // box normalizzato 0…1, origine in basso a sinistra

    public static func recognize(_ image: CGImage, languages: [String] = ["it-IT", "en-US"]) throws -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { o in o.topCandidates(1).first.map { ($0.string, o.boundingBox) } }
    }

    /// Ridisegna la pagina aggiungendo il testo riconosciuto come strato invisibile (selezionabile e cercabile).
    public static func searchablePage(from page: PDFPage, lines: [OCRLine]) -> PDFPage? {
        let size = displaySize(page)
        var box = CGRect(origin: .zero, size: size)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data), let ctx = CGContext(consumer: consumer, mediaBox: &box, nil)
        else { return nil }
        // Le annotazioni non vanno "stampate" nella pagina: le sposto sulla nuova.
        // shortcut: su pagine ruotate le annotazioni finiscono fuori posto, convertire le coordinate se serve.
        let annotations = page.annotations
        annotations.forEach { page.removeAnnotation($0) }
        ctx.beginPDFPage(nil)
        ctx.saveGState() // draw lascia il contesto trasformato: senza ripristino il testo finisce fuori pagina
        page.draw(with: .mediaBox, to: ctx)
        ctx.restoreGState()
        ctx.setTextDrawingMode(.invisible)
        for line in lines {
            let r = CGRect(x: line.box.minX * size.width, y: line.box.minY * size.height,
                           width: line.box.width * size.width, height: line.box.height * size.height)
            guard let font = NSFont(name: "Helvetica", size: r.height) else { continue }
            let ct = CTLineCreateWithAttributedString(NSAttributedString(string: line.text, attributes: [.font: font]))
            let width = CTLineGetTypographicBounds(ct, nil, nil, nil)
            guard width > 0 else { continue }
            ctx.saveGState()
            ctx.translateBy(x: r.minX, y: r.minY - font.descender)
            ctx.scaleBy(x: r.width / width, y: 1)
            ctx.textPosition = .zero
            CTLineDraw(ct, ctx)
            ctx.restoreGState()
        }
        ctx.endPDFPage()
        ctx.closePDF()
        guard let new = PDFDocument(data: data as Data).flatMap(copyPages)?.first else {
            annotations.forEach { page.addAnnotation($0) }
            return nil
        }
        annotations.forEach { new.addAnnotation($0) }
        return new
    }
}
