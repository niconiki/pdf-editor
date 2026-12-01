# PDF Editor

App nativa macOS (Swift 5, AppKit, PDFKit, Vision) per aprire e modificare PDF. Repository pubblico `niconiki/pdf-editor`, licenza GPL-3.0.

## Regole

- **Non compilare mai dentro questa cartella** (è su Google Drive): usa sempre `./build.sh` oppure `swift build|test --scratch-path ~/Library/Caches/pdf-editor-build`.
- La logica testabile va in `Sources/PDFOps/`, con i test in `Tests/PDFOpsTests/`; il flusso di modifica dell'interfaccia è provato in `Tests/PDFEditorTests/` (clic simulati: mai un clic che arrivi a `super.mouseDown`, PDFKit resterebbe in attesa del rilascio del mouse). `Sources/PDFEditor/` contiene solo interfaccia e collegamenti.
- Interfaccia e commenti nel codice in italiano.
- Nessuna dipendenza esterna.
- Quando cambia una funzione, aggiorna `docs/` e le pagine in `docs/wiki/` (la wiki GitHub è una copia di quelle pagine).
- Nella documentazione descrivi solo ciò che l'app fa davvero; i limiti vanno in `docs/limiti.md`.
