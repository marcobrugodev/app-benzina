# Segnalazioni condivise con Firebase

L'app è collegata al progetto Firebase indicato in `configurazione.json` (`FIREBASE_PROGETTO` e `FIREBASE_CHIAVE`). Senza questi valori le segnalazioni sono spente. Con `"SEGNALAZIONI_PROVA": true` restano invece sul telefono: solo per le prove.

## Come si crea il progetto
1. Apri https://console.firebase.google.com ed entra con il tuo account Google.
2. **Crea un progetto**, nome `app-benzina`. Google Analytics: **disattivalo**, non serve.
3. Resta sul piano gratuito **Spark**. Non inserire carte: se le chiede, fermati.
4. Menu **Authentication** > Inizia > Metodo di accesso > **Anonimo** > Attiva. Ogni telefono riceve un codice casuale, senza nome né email.
5. Menu **Firestore Database** > Crea database > posizione in Europa (ad esempio `europe-west8`, Milano: poi non si cambia) > **modalità di produzione**.
6. Scheda **Regole**: incolla quelle qui sotto e pubblica.

7. Ingranaggio > Impostazioni progetto > Le tue app > icona `</>`: registra l'app e copia `apiKey` in `configurazione.json`. Non è una password, ma non serve metterla su GitHub.

## Regole
Provate dal vivo con `strumenti/segnalazioni/prova_regole.py`: da rilanciare ogni volta che cambiano.

```
rules_version = '2';
service cloud.firestore {
  match /databases/{db}/documents {
    match /segnalazioni/{id} {
      allow read: if request.auth != null;
      allow create, update: if request.auth != null
        && request.resource.data.keys().hasOnly(['distributore', 'autore', 'problema', 'quando'])
        && request.resource.data.keys().hasAll(['distributore', 'autore', 'problema', 'quando'])
        && request.resource.data.distributore is int
        && request.resource.data.autore == request.auth.uid
        && id == string(request.resource.data.distributore) + '_' + request.auth.uid
        && request.resource.data.problema in ['prezzo', 'chiusa', 'senzaCarburante', 'disuso', 'aPosto']
        && request.resource.data.quando == request.time;
      allow delete: if request.auth != null
        && (resource.data.autore == request.auth.uid
          || request.time > resource.data.quando + duration.value(330, 'd'));
    }
  }
}
```

Una persona ha un solo documento per distributore: può cambiarlo o cancellarlo, non moltiplicarlo. Dopo 330 giorni chiunque può cancellare un documento: così l'app, una volta a settimana per telefono, elimina quelli scaduti e rispettiamo i 12 mesi scritti nella privacy (la scadenza automatica di Firestore richiede la fatturazione). Se per mesi nessuno usa l'app, la pulizia va fatta a mano. La vicinanza la controlla l'app, non il server: chi modifica l'app può aggirarla.

## Prima di pubblicare
- Completare `docs/privacy-policy.md` (parti tra parentesi) e compilare il modulo "Sicurezza dei dati" del Play Store: codice casuale, distributore, tipo di problema e ora.
- Pubblicare le regole qui sopra: senza, la pulizia delle segnalazioni vecchie viene rifiutata.
- Controllare che `SEGNALAZIONI_PROVA` non sia nella configurazione.
- Limitare la chiave all'app, quando c'è l'identificativo definitivo.
