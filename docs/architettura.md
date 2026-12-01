# Architettura

## Struttura dei sorgenti

```
Package.swift            Swift Package, macOS 14+, nessuna dipendenza esterna
Info.plist               informazioni dell'app
build.sh                 compila fuori dal Drive e installa l'app
Sources/
  PDFOps/                libreria: operazioni sui PDF, senza interfaccia
    PDFOps.swift         combina, rendering, esportazione, OCR
    Annotations.swift    ImageAnnotation, TextBlock, rilevamento righe, blocchi
  PDFEditor/             l'app (AppKit, basata su NSDocument)
    main.swift           menu
    Document.swift
    WindowController.swift
    EditorPDFView.swift
    SidePanel.swift      pannello laterale
Tests/
  PDFOpsTests/           test della libreria
```

Tre target: `PDFOps` (libreria), `PDFEditor` (eseguibile, dipende da `PDFOps`) e `PDFOpsTests` (test, dipende da `PDFOps`).

## Perché `PDFOps` è separata

Tutto ciò che si può verificare senza finestre vive in `PDFOps`: unire file, rendere una pagina in immagine, esportare, riconoscere il testo, costruire i blocchi. I test la chiamano direttamente, senza avviare l'app né simulare clic. L'app in `PDFEditor` si limita a collegare l'interfaccia a queste funzioni. Quando si aggiunge una logica nuova va messa in `PDFOps`, con un test.

## Modifica del testo

Il codice è in `Annotations.swift`.

1. **Rilevamento delle righe** (`textLines`). Al clic, PDFKit restituisce la riga sotto il punto. Da lì si cerca verso l'alto e poi verso il basso la riga successiva, e la si accetta solo se: l'altezza è simile (scarto sotto il 25%), la distanza verticale è contenuta, e il bordo sinistro, il centro o il bordo destro coincidono con quelli della riga precedente (tolleranza di 3 punti). Si cercano fino a 200 righe. Il risultato è il paragrafo sotto il cursore.
2. **Creazione del blocco** (`makeBlock`). Dalle righe si ricavano:
   - font e colore, letti dal testo selezionato;
   - interlinea, dal passo tra le righe;
   - allineamento (sinistra, centro o destra) in base a quale bordo coincide in tutte le righe;
   - il riquadro, che viene allargato se il font sostitutivo è più largo dell'originale.
3. **Copertura più blocco.** `makeBlock` restituisce due annotazioni. La copertura è un rettangolo (`.square`) senza bordo, del colore della pagina letto da `backgroundColor`, appena a sinistra del testo. Sopra va un `TextBlock`, che disegna il testo formattato. Il testo originale non viene toccato: resta sotto la copertura.
4. **Salvataggio e riapertura.** `TextBlock` è una `PDFAnnotation` di tipo stamp. Ogni volta che il testo cambia, viene salvato come RTF, codificato in base64, nella chiave privata `/PDFEditorRTF` dell'annotazione. All'apertura di un file, `restoreBlocks` scorre le annotazioni, e dove trova quella chiave ricrea un `TextBlock` con lo stesso testo e la stessa posizione. Gli altri lettori ignorano la chiave e mostrano l'aspetto dell'annotazione.
5. **Durante la modifica** il blocco viene tolto dalla pagina e il testo lo mostra l'editor; alla chiusura dell'editor il blocco torna sulla pagina. `fitHeight` adatta l'altezza al testo tenendo fermo il bordo superiore.

L'immagine inserita (`ImageAnnotation`) è anch'essa un'annotazione stamp: al salvataggio PDFKit ne registra l'aspetto nel file.

Dopo la riapertura, il riferimento alla copertura (`cover`) vale solo per la sessione corrente.

## OCR

Il codice è in `PDFOps.swift`.

1. `render` disegna la pagina in un'immagine alla risoluzione richiesta, tenendo conto della rotazione.
2. `recognize` usa Vision (`VNRecognizeTextRequest`, livello «accurato», lingue `it-IT` e `en-US`) e restituisce righe di testo con il riquadro normalizzato (0…1, origine in basso a sinistra).
3. `searchablePage` ridisegna la pagina in un nuovo PDF, e sopra scrive ogni riga riconosciuta con modalità testo *invisibile*: Helvetica, della stessa altezza del riquadro e scalata in larghezza per coprirlo. Il testo non si vede ma si può selezionare e cercare.
4. Le annotazioni della pagina originale vengono spostate sulla nuova pagina, per non «stamparle» nel disegno.

Limite nel codice: su pagine ruotate le annotazioni possono finire fuori posto.

## Compressione

`PDFOps.compressOptions` contiene le opzioni di scrittura di PDFKit `saveImagesAsJPEGOption` e `optimizeImagesForScreenOption`. Salvando il documento con queste opzioni, PDFKit ricomprime le immagini in JPEG a risoluzione schermo. Il testo non viene toccato.

## Altre operazioni di `PDFOps`

- `combine` legge prima tutti i file e solo dopo li inserisce: se uno è illeggibile o protetto da password, solleva un errore e il documento resta intatto.
- `exportImages` produce un'immagine per pagina (PNG o JPEG) e non sovrascrive file già esistenti quando le pagine sono più d'una.
- `exportText` scrive testo UTF-8 o, se l'estensione è `.docx`, un documento Office Open XML con solo il testo.
- `blankPage` crea una pagina A4 (595 × 842 punti).

## Build

`build.sh` compila fuori dalla cartella del progetto (`~/Library/Caches/pdf-editor-build`), perché la cartella di lavoro può stare su Google Drive. Per i test: `swift test --scratch-path ~/Library/Caches/pdf-editor-build`.
