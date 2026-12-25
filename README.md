# App Benzina

Mappa dei distributori italiani con i prezzi dei carburanti.
Fonte: MIMIT - Osservaprezzi Carburanti, licenza [IODL 2.0](https://www.dati.gov.it/iodl/2.0/).

## Com'è fatto
| Cartella | Contenuto |
|---|---|
| `lib/domain` | Regole senza grafica: media, colori, costo del pieno, ricerca, raggruppamento |
| `lib/data` | Dati, preferenze, posizione, navigazione, pubblicità |
| `lib/ui` | Schermate |
| `test` | Test dell'app |
| `strumenti/mappa` | Prepara i due stili della mappa |
| `strumenti/strade` | Prepara la rete stradale per i viaggi, da OpenStreetMap |
| `strumenti/dati` | Script Python che prepara i dati, con i suoi test |
| `.github/workflows/dati.yml` | Esecuzione giornaliera e pubblicazione su GitHub Pages |
| `assets/dati_iniziali.bin` | Copia dei prezzi inclusa nell'app (gzip), per il primo avvio senza rete |
| `assets/strade.bin` | Strade principali d'Italia. © collaboratori di OpenStreetMap, licenza [ODbL](https://www.openstreetmap.org/copyright) |

## Comandi (PowerShell, dalla cartella del progetto)
```powershell
flutter pub get       # scarica i pacchetti
flutter analyze       # cerca errori nel codice
flutter test          # test dell'app
python -m unittest discover -s strumenti/dati   # test dello script dati
flutter run           # avvia l'app sul telefono o sull'emulatore
```

Con `configurazione.json` compilato (copia di `configurazione.esempio.json`):
```powershell
flutter run --dart-define-from-file=configurazione.json
```

Le chiavi stanno in `android/chiavi.properties` (copia di `chiavi.properties.esempio`), escluso da Git.
