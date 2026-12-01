import AppKit
import PDFOps

final class AppDelegate: NSObject, NSApplicationDelegate {
    // All'avvio senza documenti mostra «Apri» invece di un documento vuoto.
    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        NSDocumentController.shared.openDocument(nil)
        return true
    }

    // Lanciata da Terminale o Finder l'app può restare dietro alle altre: il pannello «Apri» non si vedrebbe.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc func combineFiles(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.pdf, .image]
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
        do {
            let pdf = TrackedPDF()
            try PDFOps.combine(urls, into: pdf)
            Document.openUntitled(pdf)
        } catch {
            NSApp.presentError(error)
        }
    }
}

/// Voce con target nil: la gestisce il primo responder che implementa l'azione.
func item(_ title: String, _ action: String, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: Selector(action), keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
    return item
}

func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
    let menu = NSMenu(title: title)
    menu.items = items
    let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    top.submenu = menu
    return top
}

let windowMenu = menu("Finestra", [
    item("Contrai", "performMiniaturize:", "m"),
    item("Zoom", "performZoom:"),
])

let mainMenu = NSMenu()
mainMenu.items = [
    menu("PDF Editor", [
        item("Informazioni su PDF Editor", "orderFrontStandardAboutPanel:"),
        .separator(),
        item("Nascondi PDF Editor", "hide:", "h"),
        item("Esci da PDF Editor", "terminate:", "q"),
    ]),
    menu("File", [
        item("Nuovo", "newDocument:", "n"),
        item("Apri…", "openDocument:", "o"),
        item("Combina file…", "combineFiles:"),
        .separator(),
        item("Chiudi", "performClose:", "w"),
        item("Salva", "saveDocument:", "s"),
        item("Salva con nome…", "saveDocumentAs:", "s", [.command, .shift]),
        item("Ripristina versione salvata", "revertDocumentToSaved:"),
        .separator(),
        item("Esporta…", "exportAs:"),
        item("Comprimi…", "compress:"),
        item("Proteggi con password…", "protect:"),
        .separator(),
        item("Stampa…", "printPDF:", "p"),
    ]),
    menu("Modifica", [
        item("Annulla", "undo:", "z"),
        item("Ripeti", "redo:", "z", [.command, .shift]),
        .separator(),
        item("Taglia", "cut:", "x"),
        item("Copia", "copy:", "c"),
        item("Incolla", "paste:", "v"),
        item("Seleziona tutto", "selectAll:", "a"),
        item("Elimina", "delete:"),
        .separator(),
        item("Cerca…", "focusSearch:", "f"),
    ]),
    menu("Formato", [
        item("Grassetto", "toggleBold:", "b"),
        item("Corsivo", "toggleItalic:", "i"),
        item("Sottolineato", "toggleUnderline:", "u"),
    ]),
    menu("Inserisci", [
        item("Testo", "addText:"),
        item("Immagine…", "addImage:"),
    ]),
    menu("Pagine", [
        item("Ruota a sinistra", "rotateLeft:", "l"),
        item("Ruota a destra", "rotateRight:", "r"),
        .separator(),
        item("Inserisci da file…", "insertFromFile:"),
        item("Inserisci pagina vuota", "insertBlankPage:"),
        item("Elimina pagine", "deletePages:"),
        item("Estrai pagine", "extractPages:"),
        .separator(),
        item("Riconosci testo (OCR)", "runOCR:"),
    ]),
    menu("Vista", [
        item("Ingrandisci", "zoomIn:", "+"),
        item("Riduci", "zoomOut:", "-"),
        item("Adatta alla finestra", "zoomToFit:", "0"),
    ]),
    windowMenu,
]

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.mainMenu = mainMenu
app.windowsMenu = windowMenu.submenu
app.run()
