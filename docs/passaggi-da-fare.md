# Passaggi che richiedono te

Sono account, chiavi e pubblicazioni: li fai tu (o mi autorizzi e ti accompagno). L'ordine consigliato è questo. I comandi sono per PowerShell; **apri un terminale nuovo**, perché quelli già aperti non conoscono ancora `flutter`.

```powershell
cd "E:\Claude\App Benzina"
```
Entra nella cartella del progetto. Le virgolette servono per lo spazio nel nome.

## 1. Mappa: niente da fare
La mappa usa OpenFreeMap (dati OpenStreetMap): niente chiave, carta o account. Il servizio non dà garanzie di continuità. Se un giorno chiudesse, l'indirizzo delle strade è in `assets/mappa_chiara.json` e `assets/mappa_scura.json`, e la libreria è usata solo in `lib/ui/mappa/mappa_libre.dart`.

## 2. GitHub: aggiornamento giornaliero dei prezzi
Già fatto: https://github.com/marcobrugodev/app-benzina pubblica i prezzi ogni giorno e `configurazione.json` contiene l'indirizzo.

## 3. Provare l'app
```powershell
flutter run
```
Compila l'app, la installa sul telefono collegato (o sull'emulatore acceso) e la avvia. Nel terminale `r` ricarica dopo una modifica, `q` esce.

Per scaricare anche i prezzi aggiornati usa invece:
```powershell
flutter run --dart-define-from-file=configurazione.json
```

Per usare il tuo telefono: attiva **Opzioni sviluppatore > Debug USB**, collegalo e accetta la richiesta sullo schermo.

## 4. AdMob e privacy (prima di pubblicare)
1. Su https://admob.google.com aggiungi l'app Android e crea un'unità **Banner**.
2. In **Privacy e messaggi** crea il messaggio per i regolamenti europei: senza, la finestra del consenso non può comparire.
3. Metti l'**ID app** (con `~`) in `android\chiavi.properties` (se manca, copialo da `chiavi.properties.esempio`) togliendo il cancelletto, e l'**ID banner** (con `/`) in `configurazione-store.json`. In `configurazione.json`, usato per le prove, restano gli annunci di prova. Non toccare mai i tuoi annunci veri: Google può sospendere l'account.
4. La privacy è online su https://sites.google.com/view/marcobrugodev-privacy/carburauto (`URL_PRIVACY`). Se cambi `docs/privacy-policy.md`, aggiorna anche quella pagina.

## 5. Decisioni prima del Play Store
- **Identificativo dell'app**: `com.marcobrugo.carburauto` (deciso il 25/12/2026). Dopo la pubblicazione **non si può più cambiare**.
- **Nome**: "CarburAuto", deciso il 25/12/2026. Titolo proposto per lo store: "CarburAuto: prezzi benzina". Esiste il marchio italiano "CARBURAUTO SERVICE" (classi 16 e 37, non app): non usare mai "Service" nel nome; per sicurezza sentire un consulente marchi. L'icona gialla e nera è pronta.

## 6. Versione per il Play Store
1. Crea la chiave, **una volta sola**. La password la scegli tu:
```powershell
powershell -ExecutionPolicy Bypass -File "E:\Claude\App Benzina\strumenti\firma\crea-chiave.ps1"
```
La chiave finisce in `Documenti\CarburAuto-firma`, la password in `android\key.properties` (mai su GitHub). Copia la cartella fuori dal computer e segnati la password: servono per ogni aggiornamento.

2. Crea il file da caricare:
```powershell
flutter build appbundle --release --dart-define-from-file=configurazione-store.json -P firma=store
```
Esce in `build\app\outputs\bundle\release\app-release.aab`. Contiene il banner vero: non toccarlo mai.

A ogni aggiornamento aumenta il numero dopo il `+` nella riga `version` di `pubspec.yaml`.

## Richiesta di recensione

Accesa nella versione per lo store (`"PUBBLICATA": true` in `configurazione-store.json`), spenta negli APK di prova. L'app la propone solo dopo almeno 5 aperture e 3 giorni di uso, quando si chiude un distributore: al massimo 3 volte, a 120 giorni di distanza. Se mostrare la finestra lo decide Google.

## Segnalazioni degli utenti

La parte nell'app è pronta. Per condividerle tra gli utenti segui [segnalazioni-firebase.md](segnalazioni-firebase.md).
