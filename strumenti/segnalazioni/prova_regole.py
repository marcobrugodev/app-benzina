"""Prova dal vivo le regole di sicurezza delle segnalazioni.

Legge progetto e chiave da configurazione.json, crea utenti anonimi e
segnalazioni su un distributore inesistente e alla fine cancella tutto.

    python prova_regole.py
"""
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

CONF = json.loads(
    (Path(__file__).resolve().parents[2] / 'configurazione.json').read_text('utf-8'))
PROGETTO, CHIAVE = CONF['FIREBASE_PROGETTO'], CONF['FIREBASE_CHIAVE']
ACCESSO = 'https://identitytoolkit.googleapis.com/v1/accounts'
DOCUMENTI = f'projects/{PROGETTO}/databases/(default)/documents'
BASE = f'https://firestore.googleapis.com/v1/{DOCUMENTI}'
FINTO = 999999999


def chiama(url, corpo, token=None):
    testate = {'Content-Type': 'application/json', 'X-Goog-Api-Key': CHIAVE}
    if token:
        testate['Authorization'] = f'Bearer {token}'
    r = urllib.request.Request(url, json.dumps(corpo).encode(), testate)
    try:
        with urllib.request.urlopen(r, timeout=20) as f:
            return f.status, json.load(f)
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b'{}')


def entra():
    stato, r = chiama(f'{ACCESSO}:signUp', {'returnSecureToken': True})
    if stato != 200:
        sys.exit(f'Accesso anonimo non riuscito: {stato} {r["error"]["message"]}')
    return r['localId'], r['idToken']


def scrivi(token, documento, autore, problema='chiusa', distributore=FINTO,
           ora_server=True, extra=None):
    campi = {
        'distributore': {'integerValue': str(distributore)},
        'autore': {'stringValue': autore},
        'problema': {'stringValue': problema},
        **(extra or {}),
    }
    w = {'update': {'name': f'{DOCUMENTI}/segnalazioni/{documento}', 'fields': campi}}
    if ora_server:
        w['updateTransforms'] = [{'fieldPath': 'quando', 'setToServerValue': 'REQUEST_TIME'}]
    else:
        campi['quando'] = {'timestampValue': '2030-01-01T00:00:00Z'}
    return chiama(f'{BASE}:commit', {'writes': [w]}, token)


def cancella(token, documento):
    return chiama(f'{BASE}:commit', {
        'writes': [{'delete': f'{DOCUMENTI}/segnalazioni/{documento}'}]}, token)


def leggi(token):
    return chiama(f'{BASE}:runQuery', {'structuredQuery': {
        'from': [{'collectionId': 'segnalazioni'}],
        'where': {'fieldFilter': {
            'field': {'fieldPath': 'distributore'}, 'op': 'EQUAL',
            'value': {'integerValue': str(FINTO)}}}}}, token)


def quante(token):
    stato, r = leggi(token)
    return sum('document' in x for x in r) if stato == 200 else f'errore {stato}'


def configurazione():
    r = urllib.request.Request(f'{BASE}/config/app', headers={'X-Goog-Api-Key': CHIAVE})
    try:
        with urllib.request.urlopen(r, timeout=20) as f:
            return f.status, json.load(f)
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b'{}')


esiti = []


def verifica(nome, vero, dettaglio=''):
    esiti.append(vero)
    print('OK ' if vero else 'NO ', nome, '' if vero else dettaglio)


a, ta = entra()
b, tb = entra()
da, db = f'{FINTO}_{a}', f'{FINTO}_{b}'
try:
    r = scrivi(ta, da, a)
    verifica('segnalare a proprio nome', r[0] == 200, r)
    r = scrivi(ta, da, a, 'prezzo')
    verifica('cambiare la propria', r[0] == 200, r)
    verifica('chi insiste conta uno', quante(ta) == 1, quante(ta))
    r = scrivi(tb, db, b)
    verifica('seconda persona', r[0] == 200 and quante(ta) == 2, r)

    def negata(nome, r):
        verifica(nome, r[0] == 403, r)
    negata('negato: a nome di un altro', scrivi(tb, da, a))
    negata('negato: sul documento di un altro', scrivi(tb, da, b))
    negata('negato: un secondo documento', scrivi(tb, f'{db}x', b))
    negata('negato: distributore diverso dal documento', scrivi(tb, db, b, distributore=5))
    negata('negato: problema inventato', scrivi(tb, db, b, 'boh'))
    negata('negato: ora inventata', scrivi(tb, db, b, ora_server=False))
    negata('negato: campi in piu', scrivi(tb, db, b, extra={'testo': {'stringValue': 'x'}}))
    negata('negato: cancellare quella di un altro', cancella(tb, da))
    negata('negato: scrivere senza accesso', scrivi(None, da, a))
    s, _ = leggi(None)
    verifica('negato: leggere senza accesso', s in (401, 403), s)
    negata('negato: altre raccolte', chiama(f'{BASE}/altro', {'fields': {}}, ta))
    r = configurazione()
    # 404: si puo' leggere, ma il documento non e' ancora stato creato.
    verifica('versione minima leggibile senza accesso', r[0] in (200, 404), r)
    negata('negato: cambiare la versione minima', chiama(f'{BASE}:commit', {'writes': [
        {'update': {'name': f'{DOCUMENTI}/config/prova', 'fields': {}}}]}, ta))
    verifica('le segnalazioni sono intatte', quante(ta) == 2, quante(ta))
finally:
    for t, d in ((ta, da), (tb, db)):
        cancella(t, d)
    verifica('pulizia segnalazioni', quante(ta) == 0, quante(ta))
    for t in (ta, tb):
        s, _ = chiama(f'{ACCESSO}:delete', {'idToken': t})
        verifica('pulizia utente di prova', s == 200, s)
print(f'{sum(esiti)}/{len(esiti)}')
sys.exit(0 if all(esiti) else 1)
