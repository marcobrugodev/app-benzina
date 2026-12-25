"""Scarica gli stili di OpenFreeMap e li adatta all'app.

Uso, dalla cartella del progetto:  python strumenti/mappa/prepara_stili.py

- nomi dei luoghi in italiano (gli originali preferiscono l'inglese);
- colori dello stile "Segnale", chiaro e scuro;
- niente negozi ne' edifici 3D, che si confondono con i distributori.
Gli stili stanno dentro l'app: cosi' i prezzi si vedono anche senza rete.
"""
import json
import urllib.request
from pathlib import Path

ORIGINE = 'liberty'
COLORI = {
    'mappa_chiara': dict(
        fondo='#F2F0EA', acqua='#BFD6DE', verde='#DDE3CF', bordo='#D8D3C6', grande='#FFFFFF',
        piccola='#FFFFFF', edificio='#E8E4DA', scritta='#4A463C', ferrovia='#CFCABD'),
    'mappa_scura': dict(
        fondo='#24231F', acqua='#16232A', verde='#2A2F24', bordo='#1A1916', grande='#5A564A',
        piccola='#3B3931', edificio='#2B2A25', scritta='#E2DCC9', ferrovia='#3A382F'),
}
TOLTI = ('poi_', 'natural_earth', 'highway-shield-us', 'road_shield_us')
NOME = ['coalesce', ['get', 'name:it'], ['get', 'name']]
USCITA = Path(__file__).resolve().parents[2] / 'assets'


def colora(livello, c):
    nome, tipo, p = livello['id'], livello['type'], livello.setdefault('paint', {})
    acqua = 'water' in nome
    if tipo == 'background':
        p['background-color'] = c['fondo']
    elif tipo == 'symbol' and 'shield' not in nome:
        p.update({'text-color': c['scritta'], 'text-halo-color': c['fondo'], 'text-halo-width': 1.6})
    elif tipo == 'fill':
        p.pop('fill-outline-color', None)
        p['fill-color'] = (
            c['acqua'] if acqua else c['edificio'] if 'building' in nome
            else c['fondo'] if any(x in nome for x in ('residential', 'school', 'hospital'))
            else c['piccola'] if 'aeroway' in nome else c['verde'])
        if not acqua:
            p['fill-opacity'] = 0.7
    elif tipo == 'line':
        p['line-color'] = (
            c['acqua'] if acqua else c['verde'] if 'park' in nome
            else c['ferrovia'] if 'rail' in nome
            else c['bordo'] if 'casing' in nome or 'boundary' in nome
            else c['grande'] if any(x in nome for x in ('motorway', 'trunk', 'primary', 'secondary'))
            else c['piccola'])


def adatta(stile, colori):
    stile = json.loads(json.dumps(stile))
    livelli = []
    for livello in stile['layers']:
        if (livello['id'].startswith(TOLTI) or livello['type'] == 'fill-extrusion'
                or 'fill-pattern' in livello.get('paint', {}) or 'hatching' in livello['id']):
            continue
        testo = livello.get('layout', {}).get('text-field')
        if testo is not None and 'name' in json.dumps(testo):
            livello['layout']['text-field'] = NOME
        colora(livello, colori)
        livelli.append(livello)
    usate = {x.get('source') for x in livelli}
    stile['sources'] = {k: v for k, v in stile['sources'].items() if k in usate}
    return {**stile, 'layers': livelli}


if __name__ == '__main__':
    richiesta = urllib.request.Request(
        f'https://tiles.openfreemap.org/styles/{ORIGINE}',
        headers={'User-Agent': 'prepara-stili/1.0'})
    with urllib.request.urlopen(richiesta, timeout=30) as risposta:
        originale = json.load(risposta)
    for nome, colori in COLORI.items():
        stile = adatta(originale, colori)
        (USCITA / f'{nome}.json').write_text(
            json.dumps(stile, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
        print(nome, len(stile['layers']), 'livelli', list(stile['sources']))
