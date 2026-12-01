# Sviluppo

Versione completa: `docs/architettura.md` nel repository.

## Requisiti

macOS 14 o successivo; Xcode o Command Line Tools (Swift 5). Nessuna dipendenza esterna.

## Compilare e installare

```
./build.sh
```

Compila fuori dalla cartella del progetto (`~/Library/Caches/pdf-editor-build`) e installa `PDF Editor.app` in `~/Applications`. L'app non è firmata né notarizzata: al primo avvio macOS può chiedere conferma.

## Test

```
swift test --scratch-path ~/Library/Caches/pdf-editor-build
```

Non compilare dentro la cartella del progetto se questa sta su un servizio di sincronizzazione come Google Drive.

## Struttura

- `Sources/PDFOps/`: libreria con le operazioni testabili senza interfaccia (combina, esportazione, OCR, blocchi di testo).
- `Sources/PDFEditor/`: l'app AppKit basata su NSDocument (menu, documento, finestra, vista PDF, pannello laterale).
- `Tests/PDFOpsTests/`: test della libreria.

La logica nuova va in `PDFOps`, con un test.

## Come funziona, in breve

- **Modifica del testo:** si rilevano le righe del paragrafo sotto il clic; si crea una copertura (rettangolo del colore di fondo) e sopra un'annotazione `TextBlock`. Il testo formattato è salvato come RTF nella chiave privata `/PDFEditorRTF` dell'annotazione, e all'apertura il blocco torna modificabile.
- **OCR:** Vision riconosce il testo; la pagina viene ridisegnata con il testo come strato invisibile.
- **Compressione:** PDFKit salva le immagini in JPEG a risoluzione schermo.

## Contribuire

Interfaccia e commenti in italiano. Quando cambia una funzione, aggiorna `docs/` e queste pagine.

Licenza: GPL-3.0. Torna a [[Home]].
