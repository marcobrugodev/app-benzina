"""Storico dei prezzi: ogni giorno aggiunge quelli nuovi e, quando il MIMIT
pubblica l'archivio di un trimestre, riempie i giorni che mancavano.

Una serie e' [giorno, millesimi, giorno, millesimi, ...] e contiene solo i
cambi di prezzo; 0 vuol dire "non venduto". I giorni contano dal 1/1/1970.
"giorni" elenca gli intervalli [primo, ultimo] coperti dai dati: fuori da
questi il prezzo non si conosce e l'app non deve inventarlo.
"""

from __future__ import annotations

import datetime as dt
import gzip
import io
import json
import re
import statistics
import sys
import tarfile
from collections import defaultdict
from pathlib import Path

URL_ARCHIVIO = (
    "https://opendatacarburanti.mise.gov.it/categorized/prezzo_alle_8/{a}/{a}_{t}_tr.tar.gz"
)
FORMATO = 1
DURATA = 180
# L'app scarica solo il pezzo del distributore aperto: id % PEZZI.
PEZZI = 500
# Un archivio che copre meno giorni utili di cosi' non vale lo scaricamento.
MINIMO_UTILE = 7

_EPOCA = dt.date(1970, 1, 1)


def giorno(data: str) -> int:
    return (dt.date.fromisoformat(data) - _EPOCA).days


def vuoto() -> dict:
    return {"formato": FORMATO, "archivi": [], "giorni": [], "serie": {}}


def valore(serie: list[int], g: int) -> int:
    v = 0
    for i in range(0, len(serie), 2):
        if serie[i] > g:
            break
        v = serie[i + 1]
    return v


def _senza_doppioni(serie: list[int]) -> list[int]:
    fine: list[int] = []
    for i in range(0, len(serie), 2):
        if not fine or fine[-1] != serie[i + 1]:
            fine += serie[i:i + 2]
    return fine


def aggiungi_giorni(giorni: list[list[int]], nuovi: list[int]) -> list[list[int]]:
    tutti = {g for a, b in giorni for g in range(a, b + 1)} | set(nuovi)
    fine: list[list[int]] = []
    for g in sorted(tutti):
        if fine and fine[-1][1] == g - 1:
            fine[-1][1] = g
        else:
            fine.append([g, g])
    return fine


def unisci(storico: dict, prezzi: dict[str, list[int]], giorni: list[int]) -> None:
    """Sostituisce il periodo da giorni[0] a giorni[-1] con [prezzi]."""
    primo, ultimo = giorni[0], giorni[-1]
    dopo = next(
        (max(a, ultimo + 1) for a, b in storico["giorni"] if b > ultimo), None)
    serie = storico["serie"]
    for chiave in serie.keys() | prezzi.keys():
        vecchia = serie.get(chiave, [])
        nuova: list[int] = []
        for i in range(0, len(vecchia), 2):
            if vecchia[i] < primo:
                nuova += vecchia[i:i + 2]
        centro = prezzi.get(chiave, [])
        if not centro or centro[0] > primo:
            nuova += [primo, 0]
        nuova += centro
        if dopo is not None:
            nuova += [dopo, valore(vecchia, dopo)]
            for i in range(0, len(vecchia), 2):
                if vecchia[i] > dopo:
                    nuova += vecchia[i:i + 2]
        serie[chiave] = _senza_doppioni(nuova)
    storico["giorni"] = aggiungi_giorni(storico["giorni"], giorni)


def accorcia(storico: dict, oggi: int) -> None:
    """Tiene gli ultimi DURATA giorni."""
    inizio = oggi - DURATA + 1
    storico["giorni"] = [[max(a, inizio), b] for a, b in storico["giorni"] if b >= inizio]
    fine = {}
    for chiave, s in storico["serie"].items():
        nuova = [inizio, valore(s, inizio)]
        for i in range(0, len(s), 2):
            if s[i] > inizio:
                nuova += s[i:i + 2]
        nuova = _senza_doppioni(nuova)
        if nuova[1] == 0:
            nuova = nuova[2:]
        if nuova:
            fine[chiave] = nuova
    storico["serie"] = fine


# --- Fonti ------------------------------------------------------------------
def da_dati(dati: dict) -> tuple[dict[str, list[int]], list[int]]:
    """I prezzi di oggi, da quelli gia' preparati per l'app."""
    g = giorno(dati["data"])
    nomi = [c[0] for c in dati["carburanti"]]
    prezzi = {
        f"{i[0]}|{p[1] & 1}|{nomi[p[0]]}": [g, p[2]]
        for i in dati["impianti"] for p in i[9]
    }
    return prezzi, [g]


def da_archivio(contenuto: bytes) -> tuple[dict[str, list[int]], list[int]]:
    """Un trimestre: un CSV al giorno, in ordine sparso."""
    file: dict[int, bytes] = {}
    with tarfile.open(fileobj=io.BytesIO(contenuto), mode="r|gz") as t:
        for m in t:
            nome = re.search(r"prezzo_alle_8-(\d{4})(\d\d)(\d\d)\.csv$", m.name)
            if nome and m.isfile():
                file[giorno("-".join(nome.groups()))] = t.extractfile(m).read()
    prezzi: dict[str, list[int]] = {}
    presenti: dict[str, int] = {}
    buoni: list[int] = []
    for g in sorted(file):
        oggi: dict[str, int] = {}
        for riga in file.pop(g).decode("utf-8", errors="replace").split("\n")[2:]:
            campi = riga.split("|")
            if len(campi) != 5 or campi[3] not in ("0", "1"):
                continue
            try:
                p = round(float(campi[2]) * 1000)
            except (ValueError, OverflowError):
                continue
            if p > 0:
                oggi[f"{campi[0]}|{campi[3]}|{' '.join(campi[1].split())}"] = p
        if not oggi:
            continue  # File vuoto o rotto: quel giorno resta scoperto.
        buoni.append(g)
        for chiave, p in oggi.items():
            if presenti.get(chiave) != p:
                prezzi.setdefault(chiave, []).extend((g, p))
        for chiave in presenti.keys() - oggi.keys():
            prezzi[chiave].extend((g, 0))
        presenti = oggi
    return prezzi, buoni


def trimestri(oggi: int) -> list[tuple[int, int]]:
    """Trimestri finiti che coprono una parte utile del periodo mostrato."""
    data = _EPOCA + dt.timedelta(days=oggi)
    fine = []
    for anno in (data.year - 1, data.year):
        for t in range(1, 5):
            dopo = dt.date(anno + t // 4, t * 3 % 12 + 1, 1)
            ultimo = (dopo - _EPOCA).days - 1
            if oggi - DURATA + MINIMO_UTILE <= ultimo < oggi:
                fine.append((anno, t))
    return fine


def aggiorna(storico: dict, dati: dict, scarica) -> dict:
    """[scarica](url) restituisce i byte, o None se l'archivio non c'e'."""
    prezzi, giorni = da_dati(dati)
    oggi = giorni[0]
    for anno, t in trimestri(oggi):
        nome = f"{anno}_{t}"
        if nome in storico["archivi"]:
            continue
        try:
            contenuto = scarica(URL_ARCHIVIO.format(a=anno, t=t))
            if contenuto is None:
                continue
            p, g = da_archivio(contenuto)
            if not g:
                raise ValueError("nessun giorno leggibile")
        except (OSError, EOFError, ValueError, tarfile.TarError) as errore:
            # Lo storico e' un di piu': i prezzi di oggi si pubblicano lo stesso.
            print(f"Archivio {nome} saltato: {errore}", file=sys.stderr)
            continue
        unisci(storico, p, g)
        storico["archivi"].append(nome)
        print(f"Archivio {nome}: {len(g)} giorni")
    unisci(storico, prezzi, giorni)
    accorcia(storico, oggi)
    storico["archivi"] = storico["archivi"][-6:]
    return storico


def leggi(contenuto: bytes | None) -> dict:
    """Lo storico pubblicato ieri; se manca o e' rotto si ricomincia."""
    if contenuto is None:
        return vuoto()
    try:
        s = json.loads(gzip.decompress(contenuto))
        if s["formato"] == FORMATO and isinstance(s["serie"], dict):
            return s
    except (OSError, EOFError, ValueError, KeyError, TypeError) as errore:
        print(f"Storico illeggibile, si ricomincia: {errore}", file=sys.stderr)
    return vuoto()


# --- Pubblicazione ----------------------------------------------------------
def scrivi(storico: dict, dati: dict, uscita: Path, sotto: float, sopra: float) -> None:
    """storico.json.gz per domani e storico/N.json per l'app.

    Una serie: [nome, self, cambi, minuti dell'ultima comunicazione o null].
    """
    testo = json.dumps(storico, ensure_ascii=False, separators=(",", ":"))
    (uscita / "storico.json.gz").write_bytes(gzip.compress(testo.encode(), mtime=0))

    gruppi = {c[0]: c[2] for c in dati["carburanti"]}
    nomi = [c[0] for c in dati["carburanti"]]
    comunicati = {}
    valori = defaultdict(list)
    for i in dati["impianti"]:
        for p in i[9]:
            valori[gruppi[nomi[p[0]]]].append(p[2])
            comunicati[f"{i[0]}|{p[1] & 1}|{nomi[p[0]]}"] = p[3]
    mediane = {g: statistics.median(v) for g, v in valori.items()}
    attivi = {str(i[0]) for i in dati["impianti"]}

    pezzi: list[dict] = [{} for _ in range(PEZZI)]
    for chiave, s in storico["serie"].items():
        identificativo, self_service, nome = chiave.split("|", 2)
        if identificativo not in attivi or nome not in gruppi:
            continue
        m = mediane[gruppi[nome]]
        # I prezzi palesemente sbagliati schiaccerebbero il grafico.
        pulita = []
        for i in range(0, len(s), 2):
            if s[i + 1] == 0 or sotto * m <= s[i + 1] <= sopra * m:
                pulita += s[i:i + 2]
        if pulita:
            pezzi[int(identificativo) % PEZZI].setdefault(identificativo, []).append(
                [nome, int(self_service), pulita, comunicati.get(chiave)])
    cartella = uscita / "storico"
    cartella.mkdir(parents=True, exist_ok=True)
    for n, impianti in enumerate(pezzi):
        (cartella / f"{n}.json").write_text(
            json.dumps(
                {"formato": FORMATO, "data": dati["data"],
                 "giorni": storico["giorni"], "impianti": impianti},
                ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8")
