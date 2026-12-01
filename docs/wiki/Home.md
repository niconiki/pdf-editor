# PDF Editor

App nativa per macOS che apre e modifica PDF con le funzioni di base di Acrobat, senza intelligenza artificiale e senza cloud. Open source, licenza GPL-3.0.

## Cosa fa

Modifica PDF (testo esistente e nuovo, immagini, moduli), organizza pagine, combina file, crea PDF, esporta (PNG, JPEG, testo, Word solo testo), OCR in italiano e inglese, password, compressione, ricerca, stampa e zoom.

## Da dove iniziare

- [[Guida uso|Guida-uso]]: come si usa ogni funzione, con le scorciatoie.
- [[Limiti noti|Limiti-noti]]: leggi questa pagina prima di modificare documenti importanti.
- [[Sviluppo]]: come compilare, testare e dove sta il codice.

## Installazione in breve

Serve macOS 14 o successivo, con Xcode o i Command Line Tools. L'app non è firmata né notarizzata, quindi si compila dal sorgente:

```
./build.sh
```

Installa `PDF Editor.app` in `~/Applications`. Al primo avvio macOS può chiedere una conferma. Dettagli: [[Sviluppo]].

## Attenzione

La modifica del testo esistente copre il testo originale con un rettangolo e ridisegna il nuovo sopra: **il testo originale resta nel file**. Non usarla per nascondere dati riservati. Vedi [[Limiti noti|Limiti-noti]].
