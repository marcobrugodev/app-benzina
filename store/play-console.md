# Cosa compilare su Play Console

I nomi delle voci possono cambiare un po'. Se una domanda non è qui, chiedi prima di rispondere.

## 1. Crea l'app
- Nome: `CarburAuto: prezzi benzina`
- Lingua predefinita: Italiano (it-IT)
- App (non gioco), gratuita. Un'app gratuita non può diventare a pagamento.
- Le dichiarazioni in fondo sono da leggere e accettare tu.

## 2. Contenuti dell'app
- **Privacy**: https://sites.google.com/view/marcobrugodev-privacy/carburauto
- **Annunci**: sì, contiene annunci
- **Accesso all'app**: tutte le funzioni sono disponibili senza accesso
- **Pubblico di destinazione**: 16-17 anni e dai 18 in su; non pensata per attirare i bambini
- **App governativa**: no. Usa dati aperti del ministero ma non lo rappresenta
- **Funzioni finanziarie**: nessuna
- **Salute**: nessuna
- **ID pubblicità**: sì, per pubblicità o marketing, analisi, prevenzione delle frodi
- **Classificazione dei contenuti**: email marcobrugodev@gmail.com, categoria per app di utilità. Violenza, sesso, linguaggio, droghe, gioco d'azzardo: no. Interazione tra utenti: sì (segnalazioni anonime a scelta fissa, senza messaggi). Posizione mostrata ad altri utenti: no. Acquisti digitali: no

## 3. Sicurezza dei dati
- Raccoglie o condivide dati: **sì**
- Dati cifrati durante il trasferimento: **sì**
- Creazione di account: **no**
- Modo per chiedere la cancellazione: **no** (si annulla la propria segnalazione dall'app, ma chi disinstalla non è più riconoscibile)

| Dato | Raccolto | Condiviso | Obbligatorio | Perché |
|---|---|---|---|---|
| Posizione approssimativa | sì | sì | sì | Pubblicità, analisi, prevenzione frodi |
| Posizione precisa | sì | no | no | Funzionalità dell'app |
| ID utente | sì | no | sì | Funzionalità dell'app, prevenzione frodi e sicurezza |
| Interazioni con l'app | sì | sì | sì | Pubblicità, analisi, prevenzione frodi |
| Altri contenuti generati dagli utenti | sì | no | no | Funzionalità dell'app |
| Log degli arresti anomali | sì | sì | sì | Pubblicità, analisi, prevenzione frodi |
| Diagnostica | sì | sì | sì | Pubblicità, analisi, prevenzione frodi |
| ID dispositivo o altri ID | sì | sì | sì | Pubblicità, analisi, prevenzione frodi |

Nessuno è "elaborato temporaneamente".

- Le righe condivise vengono dagli annunci: [dati raccolti da AdMob](https://developers.google.com/admob/android/privacy/play-data-disclosure). La posizione approssimativa si ricava dall'indirizzo IP.
- **Posizione precisa**: le coordinate non vengono inviate, ma si può segnalare solo entro 500 metri, quindi la segnalazione rivela dov'eri. Google chiede di dichiarare anche la [posizione dedotta](https://support.google.com/googleplay/android-developer/answer/10787469) sotto i 3 km².
- **ID utente**: il codice casuale delle segnalazioni. Firebase tratta i dati per conto nostro, quindi non conta come condivisione.

## 4. Scheda dello store
- Testi: `store/testi.md`
- Immagini: `store/immagini` (icona, copertina, schermate da 1 a 5 in ordine)
- Categoria: Mappe e navigazione

## 5. Carica l'app
- File: `build\app\outputs\bundle\release\CarburAuto-1.0.0.aab`
- Accetta la firma dell'app gestita da Google: la tua chiave serve a caricare gli aggiornamenti
- Parti da **Test interno**, poi si passa a Produzione
- Paese: Italia
- Note della versione: `Prima versione di CarburAuto: prezzi dei carburanti sulla mappa, elenco, viaggio, preferiti e widget.`

Account **personali creati dopo il 13 novembre 2023**: prima della produzione serve un [test chiuso](https://support.google.com/googleplay/android-developer/answer/14151465) con almeno 12 persone iscritte per 14 giorni di fila. Il test interno non basta.
