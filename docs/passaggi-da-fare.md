# Passaggi che richiedono te

Sono account, chiavi e pubblicazioni: li fai tu (o mi autorizzi e ti accompagno). L'ordine consigliato è questo. I comandi sono per PowerShell; **apri un terminale nuovo**, perché quelli già aperti non conoscono ancora `flutter`.

```powershell
cd "E:\Claude\App Benzina"
```
Entra nella cartella del progetto. Le virgolette servono per lo spazio nel nome.

## 1. Mappa: niente da fare
La mappa usa OpenFreeMap (dati OpenStreetMap): niente chiave, carta o account. Il servizio non dà garanzie di continuità. Se un giorno chiudesse, l'indirizzo delle strade è in `assets/mappa_chiara.json` e `assets/mappa_scura.json`, e la libreria è usata solo in `lib/ui/mappa/mappa_libre.dart`.

## 2. GitHub: aggiornamento giornaliero dei prezzi
Finché manca, l'app usa la copia dei prezzi del 23/12/2026 inclusa al suo interno.

1. Su https://github.com/new crea un repository **pubblico** e vuoto (con il piano gratuito GitHub Pages richiede che sia pubblico).
2. Dimmelo: preparo il primo salvataggio del codice e ti accompagno nel caricamento.
3. Nel repository apri **Settings > Pages** e in **Source** scegli **GitHub Actions**.
4. In **Actions > Dati carburanti** premi **Run workflow** per la prima esecuzione.
5. Crea la configurazione dell'app e inserisci l'indirizzo in `URL_DATI`:
   ```powershell
   Copy-Item configurazione.esempio.json configurazione.json
   ```
   ```powershell
   notepad configurazione.json
   ```

## 3. Provare l'app
```powershell
flutter run
```
Compila l'app, la installa sul telefono collegato (o sull'emulatore acceso) e la avvia. Nel terminale `r` ricarica dopo una modifica, `q` esce.

Quando `configurazione.json` è pronto usa invece:
```powershell
flutter run --dart-define-from-file=configurazione.json
```

Per usare il tuo telefono: attiva **Opzioni sviluppatore > Debug USB**, collegalo e accetta la richiesta sullo schermo.

## 4. AdMob e privacy (prima di pubblicare)
1. Su https://admob.google.com aggiungi l'app Android e crea un'unità **Banner**.
2. In **Privacy e messaggi** crea il messaggio per i regolamenti europei: senza, la finestra del consenso non può comparire.
3. Metti l'**ID app** (con `~`) in `android\chiavi.properties` (se manca, copialo da `chiavi.properties.esempio`) togliendo il cancelletto, e l'**ID banner** (con `/`) in `configurazione.json`. Finché non lo fai restano gli annunci di prova. Non toccare mai i tuoi annunci veri: Google può sospendere l'account.
4. Completa le parti tra parentesi quadre in `docs/privacy-policy.md`, pubblicala su Google Sites e metti l'indirizzo in `URL_PRIVACY`.

## 5. Decisioni prima del Play Store
- **Identificativo dell'app**: ora è `com.appbenzina.app_benzina`. Dopo la pubblicazione **non si può più cambiare**.
- **Nome e icona**: ora ci sono "App Benzina" e l'icona standard di Flutter.
- **Firma di pubblicazione**: va creato un certificato tuo, da conservare con cura.
