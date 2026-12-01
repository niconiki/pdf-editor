# PDF Editor

App nativa per macOS che apre e modifica file PDF con le funzioni di base di Acrobat, senza funzioni di intelligenza artificiale e senza cloud. Tutto avviene sul tuo Mac.

È scritta in Swift con AppKit, PDFKit e Vision (per l'OCR), senza dipendenze esterne. Il codice è open source (GPL-3.0).

## Funzioni

Le funzioni sono nel pannello laterale, in stile Acrobat, e nei menu.

- **Modifica PDF**
  - clic su un testo esistente: diventa un blocco modificabile con lo stesso font, corpo, colore, interlinea e allineamento;
  - doppio clic su un blocco per rimodificarlo; trascina per spostarlo, maniglia in basso a destra per ridimensionarlo, Canc per eliminarlo;
  - formattazione: font, corpo, colore, grassetto, corsivo, sottolineato, allineamento, interlinea, spaziatura caratteri;
  - aggiunta di nuovo testo;
  - inserimento o sostituzione di immagini;
  - compilazione dei moduli PDF.
- **Organizza pagine**: miniature con trascinamento per riordinare, ruota, elimina, pagina vuota, inserisci da file, estrai.
- **Combina** più file (PDF e immagini).
- **Crea un PDF**: nuovo vuoto o da immagini.
- **Esporta** in PNG, JPEG, testo (.txt) e Word (.docx, solo testo).
- **Scansione e OCR**: riconoscimento del testo in italiano e inglese; aggiunge uno strato di testo invisibile e cercabile alle pagine senza testo.
- **Proteggi**: password applicata al salvataggio; con password vuota la protezione viene rimossa.
- **Comprimi**: ricomprime le immagini in JPEG a risoluzione schermo; il testo resta testo.
- Ricerca, stampa, zoom.

Come si usa ciascuna funzione: [docs/uso.md](docs/uso.md).

## Requisiti

- macOS 14 o successivo.
- Xcode o i Command Line Tools (per compilare con Swift 5).

## Compilare e installare

L'app non è firmata con un Developer ID né notarizzata: si compila dal sorgente.

```bash
./build.sh
```

Lo script compila fuori dalla cartella del progetto (in `~/Library/Caches/pdf-editor-build`) e installa `PDF Editor.app` in `~/Applications`.

**Primo avvio:** poiché l'app non è notarizzata, macOS può chiedere una conferma prima di aprirla.

## Test

```bash
swift test --scratch-path ~/Library/Caches/pdf-editor-build
```

I test coprono la libreria `PDFOps` (operazioni sui PDF, senza interfaccia) e il flusso di modifica dell'app con clic simulati (`Tests/PDFEditorTests`). Vedi [docs/architettura.md](docs/architettura.md).

## Limiti

Alcuni sono importanti da conoscere prima di usare l'app. In particolare, la modifica del testo esistente funziona per sovrapposizione: **il testo originale resta dentro il file, sotto la copertura**, quindi non va usata per oscurare dati riservati. Elenco completo, con le alternative: [docs/limiti.md](docs/limiti.md).

## Documentazione

- [Guida d'uso](docs/uso.md)
- [Limiti noti](docs/limiti.md)
- [Architettura](docs/architettura.md)

Le stesse informazioni, in forma più breve, sono nella wiki del repository.

## Licenza

GPL-3.0: vedi [LICENSE](LICENSE).
