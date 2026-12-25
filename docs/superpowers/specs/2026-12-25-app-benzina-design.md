# CarburAuto (prima "App Benzina"): progetto approvato

Approvato il 25/12/2026, con una modifica: **niente orari, pagamenti e servizi**. L'app usa solo dati ad accesso libero.

## Scopo
App semplice che si apre direttamente sulla mappa dei distributori italiani e mostra i prezzi. Guadagna con un banner pubblicitario. Da evitare: pagine inutili.

## Vincoli
- Flutter, prima Android; codice pronto per iPhone. Nome progetto `app_benzina`.
- Cartella `E:\Claude\App Benzina` (contiene uno spazio). Flutter in `E:\flutter`, pacchetti in `E:\flutter-pub-cache`.
- Mappa: MapLibre con OpenFreeMap, scelta dall'utente al posto di Google Maps (che chiedeva 30 € di anticipo). Nessuna chiave; fonte sempre visibile; stili dentro l'app per funzionare senza rete.
- Non contattare `carburanti.mise.gov.it/ospzApi` (servizio interno, non open data).

## Dati
- Fonti: `anagrafica_impianti_attivi.csv` e `prezzo_alle_8.csv` del MIMIT, licenza IODL 2.0. Nell'app: "Fonte: MIMIT - Osservaprezzi Carburanti" e data dei dati.
- Formato: UTF-8; riga 1 "Estrazione del AAAA-MM-GG", riga 2 intestazione, separatore `|`.
- Anagrafica, 10 campi: idImpianto, Gestore, Bandiera, Tipo Impianto, Nome Impianto, Indirizzo, Comune, Provincia, Latitudine, Longitudine.
- Prezzi, 5 campi: idImpianto, descCarburante, prezzo, isSelf, dtComu (gg/mm/aaaa hh:mm:ss).
- Circa 116 righe di anagrafica hanno `|` in più dentro Gestore o Nome: leggere gli ultimi campi partendo da destra e riconoscere il Tipo Impianto.
- Scartare gli impianti senza coordinate valide. Le virgolette sono testo normale.
- Script giornaliero con GitHub Actions: scarica, controlla, alleggerisce, pubblica su GitHub Pages. Se i file sono vuoti o rotti restano quelli precedenti. Protezione dalla sospensione dopo 60 giorni di inattività.
- L'app scarica solo se i dati sono più nuovi e usa gli ultimi salvati senza rete.

## Carburanti
- Benzina: Benzina. Diesel: Gasolio. GPL: GPL. Metano: Metano, L-GNC (prezzo al kg).
- 100 ottani: Benzina WR 100, Benzina 100 ottani, HiQ Perform B100 Ottani, Benzina 102 Ottani.
- 100 ottani da confermare sui siti dei marchi: Blue Super, HiQ Perform+, Benzina Shell V Power, F101, F-101.
- Altri: tutto il resto, con sottomenu; prodotti diversi non si mescolano nella media.
- La scelta resta salvata.

## Media e colori
- Media dei distributori entro 5 km attorno a ogni distributore, a parità di carburante e modalità.
- Self con self. Servito solo dove il self manca: confrontato con altri servito e segnalato con "Servito".
- Verde ▼ almeno 2 centesimi sotto; rosso ▲ almeno 2 sopra; arancione ● nel mezzo.
- Grigio con orologio: prezzo più vecchio di 8 giorni, escluso dalla media.
- Prezzi palesemente errati esclusi dalla media.
- Meno di 3 prezzi confrontabili: nessun colore.

## Schermate
1. Mappa: ricerca città (dai comuni nei dati, funziona senza rete), selettore carburante, segnaposto con prezzo, raggruppamento dei segnaposto che si sovrapporrebbero (da vicino il gruppo mostra anche "da X", il prezzo piu' basso), pulsante posizione, fonte e data, banner in basso (formato adattivo normale, non "Large") che non copre nulla; gruppi giallo tenue sulla mappa chiara, neri su quella scura.
2. Pannello distributore: tutti i carburanti, data del prezzo, indirizzo, "Il pieno ti costa X €", tasto Indicazioni, stella dei preferiti.
3. Elenco: stessi distributori in righe, per distanza o per prezzo; filtri preferiti, raggio, solo self, marca.
4. Viaggio: partenza, arrivo, veicolo e carburante rimasto; soste più economiche, percorso sulla mappa, indicazioni con le tappe in Google Maps.
5. Impostazioni: più veicoli (nome, carburante, litri o kg, consumo), tema, app di navigazione, privacy.

Stile: leggibile al sole, tasti grandi, tema chiaro e scuro, animazioni leggere.

## Viaggio (deciso il 25/12/2026)
- Percorso calcolato sul telefono sulle strade principali di OpenStreetMap (`assets/strade.bin`, preparato da `strumenti/strade`). Nessuno dei servizi online controllati permette in modo chiaro l'uso gratuito in un'app con pubblicità.
- Deviazione massima 10 minuti. In autostrada solo le aree sul proprio lato.
- Soste: spesa minima con programmazione dinamica, sempre almeno un decimo di serbatoio tra le soste e un ventesimo all'arrivo, mai meno del 15% del serbatoio a sosta, 1,50 € di "peso" per ogni fermata e 0,10 € per minuto di deviazione.
- Solo prezzi validi (non vecchi né errati). Limiti: niente traffico, pedaggi, orari; niente traghetti tranne lo Stretto.

## Pubblicità
Banner AdMob con ID di prova, consenso UMP, testo privacy policy per Google Sites.

## Approcci valutati
- **Dati alleggeriti su GitHub Pages (scelto):** gratuito, veloce per il telefono, controllo di qualità prima della pubblicazione.
- CSV scaricati direttamente dall'app: più semplice, ma circa 7,5 MB al giorno per utente e nessuna difesa dai file rotti.
- Server proprio: più flessibile, ma con costi e manutenzione inutili per dati giornalieri.

## Tappe
0. Ambiente e progetto vuoto. 1. Dati. 2. Logica e test. 3. Mappa. 4. Pannello e veicolo. 5. Pubblicità e privacy. 6. Rifinitura e preparazione Play Store.

Dopo ogni tappa: `flutter analyze`, `flutter test`, prova dell'utente. Test per lettura file, media, colori e costo del pieno.

## Segnalazioni e recensione
- Segnalazioni: prezzo diverso, chiuso, senza carburante, in disuso. Una a persona per distributore, solo entro 500 m, modificabile e annullabile. Una persona = dubbio, due = avviso in evidenza. Scadono dopo 2, 2, 1 e 60 giorni; "È a posto" smentisce quelle precedenti. Il prezzo ufficiale non cambia mai. Servizio online previsto: Firebase.
- Recensione: dopo 5 aperture e 3 giorni, chiudendo un distributore; ogni 120 giorni, al massimo tre volte. Spenta finché l'app non è sullo store.

## Storico, prezzi recenti e widget (decisi il 25/12/2026)
- Andamento: nel pannello, toccando un carburante si apre sotto il suo grafico (self, o servito se il self manca); ritoccando si chiude. Uno alla volta.
- Dati: ultimi 180 giorni, solo i cambi di prezzo. Ogni giorno si aggiunge il file del MIMIT; quando esce l'archivio di un trimestre si riempiono i giorni mancanti. I giorni senza dati sono tratteggiati, mai inventati.
- Pubblicazione: 500 file `storico/N.json` (N = id % 500) più `storico.json.gz`, da cui riparte il giro del giorno dopo.
- Filtro "Prezzi recenti" nell'elenco: comunicati negli ultimi tre giorni dei dati.
- Widget Android: fino a 6 preferiti, dal meno caro, per il carburante scelto nell'app; si aggiorna da solo ogni 6 ore. Su iPhone andrà rifatto in Swift.
