"""Scarica gli stili di OpenFreeMap e li adatta all'app.

Uso, dalla cartella del progetto:  python strumenti/mappa/prepara_stili.py

- nomi dei luoghi in italiano (gli originali preferiscono l'inglese);
- niente negozi ne' edifici 3D, che si confondono con i distributori.
Gli stili stanno dentro l'app: cosi' i prezzi si vedono anche senza rete.
"""
import json
import urllib.request
from pathlib import Path

STILI = {'mappa_chiara': 'liberty', 'mappa_scura': 'fiord'}
NOME = ['coalesce', ['get', 'name:it'], ['get', 'name']]
USCITA = Path(__file__).resolve().parents[2] / 'assets'


def adatta(stile):
    livelli = []
    for livello in stile['layers']:
        if livello['id'].startswith('poi_') or livello['type'] == 'fill-extrusion':
            continue
        testo = livello.get('layout', {}).get('text-field')
        if testo is not None and 'name' in json.dumps(testo):
            livello['layout']['text-field'] = NOME
        livelli.append(livello)
    return {**stile, 'layers': livelli}


if __name__ == '__main__':
    for nome, origine in STILI.items():
        richiesta = urllib.request.Request(
            f'https://tiles.openfreemap.org/styles/{origine}',
            headers={'User-Agent': 'prepara-stili/1.0'})
        with urllib.request.urlopen(richiesta, timeout=30) as risposta:
            stile = adatta(json.load(risposta))
        (USCITA / f'{nome}.json').write_text(
            json.dumps(stile, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
        print(nome, len(stile['layers']), 'livelli')
