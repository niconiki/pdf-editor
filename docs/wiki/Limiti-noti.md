# Limiti noti

Versione completa, con il motivo di ciascun limite: `docs/limiti.md` nel repository.

1. **Il testo originale resta nel file.** La modifica funziona per sovrapposizione: il testo originale è coperto da un rettangolo del colore di fondo e ridisegnato sopra. **Non usarla per oscurare dati riservati.** Su fondi fotografici o sfumati la copertura si vede.
2. **Font non installato:** ne viene usato uno simile. Installa il font originale.
3. **Il paragrafo non rifluisce** nei blocchi vicini: sposta o ridimensiona a mano.
4. **Le immagini già incorporate non si selezionano.** Per sostituirne una, la si copre con una nuova immagine.
5. **I blocchi restano rimodificabili solo con PDF Editor.** Gli altri lettori li mostrano correttamente, ma come annotazioni.
6. **L'annulla non copre il riordino delle miniature.** ⌘Z annulla blocchi, immagini e pagine; per il riordino c'è «Ripristina versione salvata».
7. **Word solo testo**, senza impaginazione. Per conservare l'aspetto, esporta in immagini.
8. **Nessuna acquisizione diretta da scanner:** si parte da immagini o PDF scansionati.
9. **Le restrizioni del proprietario si perdono** salvando un PDF che ha solo quelle.

Escluse per scelta: assistente IA, riepilogo, stili, invio per commenti, firma elettronica, traduzione, redazione.

Torna a [[Home]] · [[Guida uso|Guida-uso]]

## Ricerca, copia ed esportazione del testo vedono il testo originale

Il testo modificato vive in un'annotazione sopra la pagina, mentre ricerca, selezione ed esportazione in `.txt`/`.docx` leggono il testo della pagina. Dopo una modifica, quindi, queste funzioni trovano ancora il testo vecchio e non quello nuovo. Stampa ed esportazione in immagini mostrano invece il testo nuovo. Lo stesso vale per le pagine ruotate: lì la modifica del testo esistente è disattivata, perché il blocco uscirebbe storto; si può comunque aggiungere testo nuovo.
