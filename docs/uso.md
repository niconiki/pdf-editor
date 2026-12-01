# Guida d'uso

Le funzioni si trovano nel pannello laterale (in stile Acrobat) e nei menu. Prima di usarle, leggi i [limiti noti](limiti.md): alcuni cambiano il modo in cui conviene lavorare.

## Scorciatoie

| Scorciatoia | Azione |
|---|---|
| ⌘B / ⌘I / ⌘U | grassetto / corsivo / sottolineato nel testo selezionato |
| ⌘L / ⌘R | ruota la pagina a sinistra / a destra |
| ⌘F | cerca nel documento |
| ⌘+ / ⌘- / ⌘0 | ingrandisci / riduci / dimensione predefinita |
| ⌘P | stampa |
| Canc | elimina il blocco selezionato |

## Modifica PDF

Passa alla modalità «Modifica».

**Modificare un testo esistente**

1. Fai clic su un testo del documento. Il paragrafo sotto il cursore diventa un blocco modificabile, con lo stesso font, corpo, colore, interlinea e allineamento. Se il font originale non è installato sul Mac, ne viene usato uno simile.
2. Scrivi la modifica.
3. Per rimodificare un blocco già creato, fai doppio clic su di esso.

**Spostare, ridimensionare, eliminare un blocco**

- Trascina il blocco per spostarlo.
- Trascina la maniglia in basso a destra per ridimensionarlo.
- Selezionalo e premi Canc per eliminarlo.

**Formattazione:** font, corpo, colore, grassetto (⌘B), corsivo (⌘I), sottolineato (⌘U), allineamento, interlinea e spaziatura tra i caratteri.

**Annulla:** ⌘Z annulla e ⇧⌘Z ripete le modifiche a blocchi, immagini e pagine (rotazione, inserimento, eliminazione, OCR). Dentro l'editor di testo ⌘Z annulla la battitura. Il riordino delle pagine fatto trascinando le miniature non si annulla: rimettile a posto a mano o usa «Ripristina versione salvata».

**Blocco selezionato:** Canc o Backspace lo elimina, le frecce lo spostano di 1 punto (10 con Maiusc), Esc lo deseleziona, ⌘C/⌘X/⌘V copia, taglia e incolla, ⌘D duplica. Un blocco di testo si sposta trascinandolo, anche dalla maniglia tonda blu (l'unico punto comodo mentre stai scrivendo). Sulle immagini la maniglia ridimensiona.

**Apri e Salva** sono anche in cima al pannello laterale. Altre scorciatoie: ⌘T nuovo testo, ⇧⌘I immagine, ⌘G trova successivo, ⌃⌘F schermo intero.

**Aggiungere testo nuovo:** usa la funzione di aggiunta testo e scrivi dove vuoi sulla pagina.

**Immagini:** puoi inserire un'immagine o sostituirne una. Le immagini già incorporate nel PDF non si selezionano: per sostituirne una, la si copre con una nuova immagine.

**Moduli:** i moduli PDF si compilano direttamente nel documento.

**Cosa succede davvero:** il testo originale viene coperto con un rettangolo del colore di fondo e ridisegnato sopra. Non usare questa funzione per oscurare dati riservati: [dettagli](limiti.md).

## Organizza pagine

Mostra le miniature delle pagine.

- **Riordina:** trascina una miniatura nella nuova posizione.
- **Ruota:** ⌘L (sinistra) o ⌘R (destra).
- **Elimina** la pagina selezionata.
- **Pagina vuota:** aggiunge una pagina bianca (formato A4).
- **Inserisci da file:** aggiunge le pagine di un altro PDF o un'immagine.
- **Estrai:** crea un nuovo PDF con le pagine scelte.

## Combina

Unisce più file in un unico PDF. Sono accettati PDF e immagini; le pagine vengono inserite nell'ordine in cui scegli i file. Se un file non è leggibile il documento resta com'era; se un PDF è protetto da password va prima aperto e salvato senza protezione.

## Crea un PDF

Si può creare un PDF nuovo e vuoto, oppure da una o più immagini.

## Esporta

- **PNG** o **JPEG**: una immagine per pagina. Con più pagine i file si chiamano `nome-1.png`, `nome-2.png`… e non sovrascrivono file già esistenti.
- **Testo (.txt)**: il testo del documento. Se il documento non contiene testo (per esempio è una scansione) appare un avviso: esegui prima l'OCR.
- **Word (.docx)**: solo testo, senza impaginazione.

## Scansione e OCR

Riconosce il testo delle pagine in italiano e inglese (con Vision, la tecnologia di riconoscimento di macOS) e lo aggiunge alla pagina come strato invisibile: la pagina sembra identica, ma il testo diventa selezionabile e cercabile con ⌘F. L'OCR serve alle pagine che non hanno testo.

Non c'è acquisizione diretta da scanner: si parte da immagini o da PDF scansionati (per esempio con [Crea un PDF](#crea-un-pdf) o [Combina](#combina)).

## Proteggi

Imposta una password: viene applicata al salvataggio. Con la password vuota la protezione viene rimossa.

Salvando un PDF che ha solo restrizioni del proprietario (per esempio il divieto di stampa) le restrizioni vanno perse.

## Comprimi

Ricomprime le immagini del documento in JPEG a risoluzione schermo, per ridurre le dimensioni del file. Il testo resta testo. Le immagini perdono qualità: conserva l'originale se ti serve alla risoluzione piena.

## Ricerca, stampa, zoom

- **Cerca:** ⌘F.
- **Zoom:** ⌘+ per ingrandire, ⌘- per ridurre, ⌘0 per tornare alla dimensione predefinita.
- **Stampa:** ⌘P.
