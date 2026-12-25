"""Prepara la rete stradale usata per calcolare i viaggi.

Dall'estratto OpenStreetMap dell'Italia (https://download.geofabrik.de,
licenza ODbL) tiene le strade principali, unisce i tratti tra un incrocio e
l'altro e scrive assets/strade.bin. Da rifare ogni tanto, non ogni giorno.

    pip install osmium numpy scipy
    python prepara_strade.py italy-latest.osm.pbf
"""
import gzip
import math
import re
import sys
import time
from pathlib import Path

import numpy as np
import osmium
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

USCITA = Path(__file__).resolve().parents[2] / 'assets' / 'strade.bin'

# Velocità medie realistiche in auto, in km/h.
VELOCITA = {
    'motorway': 112, 'trunk': 85, 'primary': 62, 'secondary': 52,
    'motorway_link': 50, 'trunk_link': 45, 'primary_link': 38, 'secondary_link': 35,
}
AUTOSTRADA, SUPERSTRADA, ALTRA = 0, 1, 2
TOLLERANZA = 12  # metri persi semplificando il disegno
MINIMO_NODI = 1000  # le reti isolate più piccole si scartano

# Il traghetto dello Stretto: gli imbarchi stanno su strade minori, qui
# assenti. Villa San Giovanni, Messina, metri, secondi (attesa compresa).
STRETTO = ((38.2195, 15.6365), (38.1935, 15.5590), 8000, 3600)


def velocita(tipo, limite):
    v = VELOCITA[tipo]
    m = re.match(r'\d+', limite or '')
    if m:
        n = int(m[0])
        if n >= 10:
            # In paese il limite non si mantiene quasi mai.
            v = min(v, n * (0.75 if n <= 50 else 0.9))
    return v


def leggi(file):
    vie = []
    filtro = osmium.filter.TagFilter(*[('highway', t) for t in VELOCITA])
    for w in osmium.FileProcessor(file, osmium.osm.WAY).with_filter(filtro):
        t = w.tags
        if t.get('access') in ('no', 'private') and t.get('motor_vehicle') != 'yes':
            continue
        if t.get('motor_vehicle') in ('no', 'private') or t.get('motorcar') == 'no':
            continue
        tipo = t['highway']
        senso = t.get('oneway')
        unico = senso in ('yes', '1', 'true', '-1') or t.get('junction') in ('roundabout', 'circular') \
            or (tipo in ('motorway', 'motorway_link') and senso != 'no')
        nodi = [n.ref for n in w.nodes]
        if senso == '-1':
            nodi.reverse()
        classe = AUTOSTRADA if tipo == 'motorway' else SUPERSTRADA if tipo == 'trunk' else ALTRA
        vie.append((nodi, classe, unico, velocita(tipo, t.get('maxspeed'))))
    print(len(vie), 'vie', flush=True)
    usi = {}
    for nodi, *_ in vie:
        for i, n in enumerate(nodi):
            usi[n] = usi.get(n, 0) + (1 if 0 < i < len(nodi) - 1 else 2)
    print(len(usi), 'punti', flush=True)
    punti = {}
    for n in osmium.FileProcessor(file, osmium.osm.NODE).with_filter(osmium.filter.IdFilter(usi)):
        punti[n.id] = (n.lat, n.lon)
    return vie, usi, punti


def metri(a, b):
    k = math.cos(math.radians((a[0] + b[0]) / 2))
    return math.hypot(a[0] - b[0], (a[1] - b[1]) * k) * 111195


def semplifica(p):
    """Douglas-Peucker: toglie i punti che non cambiano il disegno."""
    tieni = {0, len(p) - 1}
    pila = [(0, len(p) - 1)]
    k = math.cos(math.radians(p[0][0])) * 111195
    while pila:
        a, b = pila.pop()
        ax, ay = p[a][1] * k, p[a][0] * 111195
        dx, dy = p[b][1] * k - ax, p[b][0] * 111195 - ay
        l2 = dx * dx + dy * dy
        peggio, dove = TOLLERANZA, None
        for i in range(a + 1, b):
            x, y = p[i][1] * k - ax, p[i][0] * 111195 - ay
            t = max(0, min(1, (x * dx + y * dy) / l2)) if l2 else 0
            d = math.hypot(x - t * dx, y - t * dy)
            if d > peggio:
                peggio, dove = d, i
        if dove is not None:
            tieni.add(dove)
            pila += [(a, dove), (dove, b)]
    return [p[i] for i in sorted(tieni)]


def tratti(vie, usi, punti):
    """[da, a, metri, secondi, classe, unico, punti] tra un incrocio e l'altro."""
    fuori = []
    for nodi, classe, unico, v in vie:
        nodi = [n for n in nodi if n in punti]
        inizio = 0
        for i in range(1, len(nodi)):
            if usi[nodi[i]] > 1 or i == len(nodi) - 1:
                pezzo = nodi[inizio:i + 1]
                p = [punti[n] for n in pezzo]
                m = sum(map(metri, p, p[1:]))
                if pezzo[0] != pezzo[-1]:
                    fuori.append([pezzo[0], pezzo[-1], m, m / v * 3.6, classe, unico, p])
                inizio = i
    return fuori


def unisci(archi):
    """Toglie i nodi con due soli tratti compatibili: non sono incroci."""
    di = {}
    for i, a in enumerate(archi):
        di.setdefault(a[0], set()).add(i)
        di.setdefault(a[1], set()).add(i)
    for n in list(di):
        if len(di[n]) != 2:
            continue
        i, j = di[n]
        a, b = archi[i], archi[j]
        if a[4] != b[4] or a[5] != b[5]:
            continue
        if a[5]:
            if a[1] != n:
                a, b, i, j = b, a, j, i
            if a[1] != n or b[0] != n:
                continue
        else:
            if a[1] != n:
                a = [a[1], a[0], *a[2:6], a[6][::-1]]
            if b[0] != n:
                b = [b[1], b[0], *b[2:6], b[6][::-1]]
        if a[0] == b[1]:
            continue
        archi[i] = [a[0], b[1], a[2] + b[2], a[3] + b[3], a[4], a[5], a[6] + b[6][1:]]
        archi[j] = None
        di[b[1]].discard(j)
        di[b[1]].add(i)
        del di[n]
    return [a for a in archi if a]


def solo_collegate(archi):
    ids = {n: i for i, n in enumerate({n for a in archi for n in a[:2]})}
    da = [ids[a[0]] for a in archi] + [ids[a[1]] for a in archi if not a[5]]
    al = [ids[a[1]] for a in archi] + [ids[a[0]] for a in archi if not a[5]]
    n = len(ids)
    _, gruppo = connected_components(
        coo_matrix((np.ones(len(da)), (da, al)), shape=(n, n)), connection='strong')
    grandi = np.bincount(gruppo) >= MINIMO_NODI
    return [a for a in archi
            if grandi[gruppo[ids[a[0]]]] and gruppo[ids[a[0]]] == gruppo[ids[a[1]]]]


def aggiungi_stretto(archi):
    dove = {}
    for a in archi:
        if a[4] == ALTRA:
            dove[a[0]], dove[a[1]] = a[6][0], a[6][-1]
    su, giu, m, s = STRETTO
    n1, n2 = (min(dove, key=lambda n: metri(dove[n], p)) for p in (su, giu))
    print('stretto', dove[n1], dove[n2])
    return archi + [[n1, n2, m, s, ALTRA, False, [dove[n1], dove[n2]]]]


def scrivi(archi):
    dove = {}
    for a in archi:
        dove[a[0]], dove[a[1]] = a[6][0], a[6][-1]
    # Nodi vicini con numeri vicini: le differenze sono piccole e si comprimono.
    ordine = sorted(dove, key=lambda n: (int(dove[n][0] * 10), dove[n][1]))
    ids = {n: i for i, n in enumerate(ordine)}
    e5 = lambda v: round(v * 1e5)
    b = bytearray()

    def u(v):
        while v > 127:
            b.append(v & 127 | 128)
            v >>= 7
        b.append(v)

    def s(v):
        u(v << 1 if v >= 0 else (-v << 1) - 1)

    u(1)  # versione del formato
    u(len(ordine))
    la = lo = 0
    for n in ordine:
        y, x = map(e5, dove[n])
        s(y - la)
        s(x - lo)
        la, lo = y, x
    archi = sorted(archi, key=lambda a: (ids[a[0]], ids[a[1]]))
    u(len(archi))
    prima = 0
    for da, al, m, sec, classe, unico, p in archi:
        i, j = ids[da], ids[al]
        u(i - prima)
        s(j - i)
        prima = i
        u(round(m))
        u(max(1, round(sec * 10)))
        u(classe * 2 + unico)
        p = semplifica(p)
        u(len(p) - 2)
        la, lo = map(e5, p[0])
        for q in p[1:-1]:
            y, x = map(e5, q)
            s(y - la)
            s(x - lo)
            la, lo = y, x
    USCITA.write_bytes(gzip.compress(bytes(b), 9, mtime=0))
    print(len(ordine), 'nodi', len(archi), 'tratti', len(b), 'byte,', USCITA.stat().st_size, 'compressi')


if __name__ == '__main__':
    t = time.time()
    archi = tratti(*leggi(sys.argv[1]))
    print(len(archi), 'tratti', round(time.time() - t), 's', flush=True)
    archi = solo_collegate(unisci(archi))
    archi = unisci(aggiungi_stretto(archi))
    scrivi(archi)
    print(round(time.time() - t), 's')
