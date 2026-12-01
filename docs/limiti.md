# Limiti noti

Cosa PDF Editor non fa, o fa con dei compromessi, e come aggirare il problema.

## 1. Il testo originale resta nel file, sotto la copertura

**Perché:** la modifica del testo esistente funziona per sovrapposizione. Il testo originale viene coperto con un rettangolo del colore di fondo e il nuovo testo è ridisegnato sopra; il contenuto originale della pagina non viene riscritto.

**Conseguenze:**
- **Non usare la modifica per oscurare dati riservati**: il testo coperto è ancora dentro il file e si può selezionare, copiare o recuperare con altri strumenti.
- Su fondi fotografici o sfumati la copertura si vede, perché il colore di fondo viene letto in un solo punto, appena a sinistra del testo.

**Alternativa:** per eliminare davvero dati sensibili serve uno strumento di redazione, che PDF Editor non ha (è esclusa per scelta). Per i fondi non uniformi, copri la zona con un'immagine.

## 2. Font non installato: ne viene usato uno simile

**Perché:** il blocco di testo viene ridisegnato con il font dell'originale, e se il Mac non lo ha, il sistema lo sostituisce. Le larghezze possono differire; il riquadro del blocco viene allargato se il testo sostitutivo è più largo, così le righe non vanno a capo.

**Alternativa:** installa il font originale sul Mac, oppure scegli tu un font dalla formattazione.

## 3. Il paragrafo non rifluisce nei blocchi vicini

**Perché:** ogni blocco è indipendente. Le righe del paragrafo vengono riconosciute al clic e trasformate in un solo blocco; se il testo diventa più lungo non sposta quello che sta sotto, né rimette in pagina il resto della pagina.

**Alternativa:** sposta o ridimensiona a mano i blocchi vicini.

## 4. Le immagini già incorporate non si selezionano

**Perché:** PDF Editor non modifica il contenuto originale della pagina, ma aggiunge elementi sopra.

**Alternativa:** per sostituire un'immagine, copri quella vecchia con una nuova immagine inserita.

## 5. I blocchi restano rimodificabili solo con PDF Editor

**Perché:** ogni blocco è salvato come annotazione, con il testo formattato in una chiave privata del file. PDF Editor la riconosce all'apertura e ritrasforma l'annotazione in blocco modificabile. Gli altri lettori PDF mostrano il blocco correttamente, ma come una semplice annotazione.

**Alternativa:** tieni una copia del file prima di dare il PDF ad altri; le modifiche successive vanno fatte con PDF Editor.

## 6. L'annulla non copre il riordino delle miniature

⌘Z annulla le modifiche a blocchi, immagini e pagine, ma non il riordino fatto trascinando le miniature.

**Perché:** il trascinamento è gestito da PDFKit, che non avvisa prima di spostare la pagina.

**Alternativa:** rimetti la pagina a posto trascinandola, oppure usa «Ripristina versione salvata».

## 7. Esportazione Word solo testo

**Perché:** il file `.docx` contiene il testo del documento, senza impaginazione, immagini o formattazione.

**Alternativa:** per conservare l'aspetto delle pagine, esporta in PNG o JPEG.

## 8. Nessuna acquisizione diretta da scanner

**Perché:** l'app non dialoga con gli scanner.

**Alternativa:** acquisisci con lo strumento del tuo scanner (o con un'app di sistema), salva immagini o PDF, poi aprili o combinali in PDF Editor ed esegui l'OCR.

## 9. Le restrizioni del proprietario si perdono al salvataggio

**Perché:** se un PDF ha solo restrizioni del proprietario (per esempio il divieto di stampa o di copia, senza password per aprirlo), salvandolo con PDF Editor quelle restrizioni non vengono mantenute.

**Alternativa:** conserva l'originale, oppure usa «Proteggi» per impostare una password sul file salvato.

## Funzioni escluse per scelta

Assistente IA, riepilogo, stili, invio per commenti, firma elettronica, traduzione, redazione.

## Ricerca, copia ed esportazione del testo vedono il testo originale

Il testo modificato vive in un'annotazione sopra la pagina, mentre ricerca, selezione ed esportazione in `.txt`/`.docx` leggono il testo della pagina. Dopo una modifica, quindi, queste funzioni trovano ancora il testo vecchio e non quello nuovo. Stampa ed esportazione in immagini mostrano invece il testo nuovo. Lo stesso vale per le pagine ruotate: lì la modifica del testo esistente è disattivata, perché il blocco uscirebbe storto; si può comunque aggiungere testo nuovo.
