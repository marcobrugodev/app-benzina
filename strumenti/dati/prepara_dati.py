"""Scarica i file aperti del MIMIT, li controlla, li alleggerisce e prepara la
cartella da pubblicare su GitHub Pages.

Usa solo la libreria standard di Python (3.11 o successivo).

Uso normale:
    python strumenti/dati/prepara_dati.py --uscita pubblicazione

Con file gia' scaricati (prove, senza rete):
    python strumenti/dati/prepara_dati.py --uscita pubblicazione \
        --anagrafica anagrafica.csv --prezzi prezzi.csv

Codici di uscita:
    0 = cartella pronta (oppure dati gia' pubblicati, vedi "da_pubblicare")
    1 = file vuoti, rotti o sospetti: non si pubblica nulla e online restano
        i dati del giorno prima.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import statistics
import sys
import time
import urllib.error
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path

import storico

URL_ANAGRAFICA = "https://www.mimit.gov.it/images/exportCSV/anagrafica_impianti_attivi.csv"
URL_PREZZI = "https://www.mimit.gov.it/images/exportCSV/prezzo_alle_8.csv"

VERSIONE_FORMATO = 1

INTESTAZIONE_ANAGRAFICA = [
    "idImpianto", "Gestore", "Bandiera", "Tipo Impianto", "Nome Impianto",
    "Indirizzo", "Comune", "Provincia", "Latitudine", "Longitudine",
]
INTESTAZIONE_PREZZI = ["idImpianto", "descCarburante", "prezzo", "isSelf", "dtComu"]
TIPI_IMPIANTO = {"Stradale", "Autostradale"}

# Sotto queste soglie il file e' considerato incompleto
# (a dicembre 2026: circa 24.000 impianti e 93.000 prezzi).
MINIMO_IMPIANTI = 15_000
MINIMO_PREZZI = 50_000
# Se gli impianti calano di oltre il 30% da un giorno all'altro, qualcosa non va.
CALO_MASSIMO = 0.30
# Quota massima di righe illeggibili tollerata.
SCARTI_MASSIMI = 0.02

# Un prezzo fuori da questi multipli della mediana nazionale del suo gruppo
# (es. 0,10 o 8,888 euro) e' segnalato come anomalo.
ANOMALO_SOTTO = 0.6
ANOMALO_SOPRA = 1.6

EPOCA = dt.datetime(1970, 1, 1)

# --- Carburanti -------------------------------------------------------------
# categoria = tasto nell'app; gruppo = prodotti confrontabili tra loro.
_ESATTI = {
    "benzina": ("benzina", "Benzina"),
    "gasolio": ("diesel", "Diesel"),
    "gpl": ("gpl", "GPL"),
    "metano": ("metano", "Metano"),
    "l-gnc": ("metano", "Metano"),
    "benzina wr 100": ("ottani100", "100 ottani"),
    "benzina 100 ottani": ("ottani100", "100 ottani"),
    "benzina 102 ottani": ("ottani100", "100 ottani"),
    "hiq perform b100 ottani": ("ottani100", "100 ottani"),
    "hiq perform+": ("ottani100", "100 ottani"),
    "blue super": ("ottani100", "100 ottani"),
    "gnl": ("altri", "GNL"),
    "rehvo": ("altri", "HVO"),
    # Ottani non confermati da fonti ufficiali: restano tra le benzine speciali.
    "benzina shell v power": ("altri", "Benzina speciale"),
    "f101": ("altri", "Benzina speciale"),
    "f-101": ("altri", "Benzina speciale"),
    "verde speciale": ("altri", "Benzina speciale"),
    # "V-Power" da solo compare presso impianti Q8: non si capisce se sia
    # benzina o diesel, quindi non lo mescoliamo con altri.
    "v-power": ("altri", "Altro"),
}


def classifica(nome: str) -> tuple[str, str]:
    """Restituisce (categoria, gruppo) per un nome commerciale del file."""
    n = " ".join(nome.lower().split())
    if n in _ESATTI:
        return _ESATTI[n]
    if "hvo" in n:
        return "altri", "HVO"
    if any(p in n for p in ("artico", "alpino", "gelo", "igloo")):
        return "altri", "Gasolio invernale"
    if "diesel" in n or "gasolio" in n:
        return "altri", "Diesel speciale"
    if "benzina" in n:
        return "altri", "Benzina speciale"
    return "altri", "Altro"


# --- Lettura ----------------------------------------------------------------
class DatiNonValidi(Exception):
    """I file scaricati non sono utilizzabili."""


def _pulisci(testo: str) -> str:
    return " ".join(testo.split())


def _righe(contenuto: bytes, intestazione: list[str], nome: str) -> tuple[dt.date, list[str]]:
    if not contenuto.strip():
        raise DatiNonValidi(f"{nome}: file vuoto")
    try:
        testo = contenuto.decode("utf-8-sig")
    except UnicodeDecodeError:
        testo = contenuto.decode("cp1252", errors="replace")
    # Solo "\n": alcuni nomi contengono altri caratteri di fine riga Unicode.
    righe = [r.rstrip("\r") for r in testo.split("\n")]
    prefisso = "Estrazione del "
    if not righe[0].startswith(prefisso):
        raise DatiNonValidi(f"{nome}: prima riga inattesa: {righe[0][:80]!r}")
    try:
        data = dt.date.fromisoformat(righe[0][len(prefisso):].strip())
    except ValueError as errore:
        raise DatiNonValidi(f"{nome}: data di estrazione illeggibile") from errore
    if len(righe) < 2 or [c.strip() for c in righe[1].split("|")] != intestazione:
        raise DatiNonValidi(f"{nome}: intestazione cambiata: {righe[1:2]}")
    return data, [r for r in righe[2:] if r.strip()]


def leggi_riga_impianto(riga: str) -> dict | None:
    """Legge una riga dell'anagrafica; None se inutilizzabile.

    Il separatore "|" a volte compare dentro Gestore o Nome Impianto: gli
    ultimi cinque campi si leggono da destra, gli altri attorno al tipo.
    """
    campi = [_pulisci(c) for c in riga.split("|")]
    if len(campi) < 10:
        return None
    indirizzo, comune, provincia, lat, lon = campi[-5:]
    testa = campi[:-5]
    pos_tipo = 3
    if len(campi) > 10:
        pos_tipo = next((i for i in range(3, len(testa)) if testa[i] in TIPI_IMPIANTO), -1)
        if pos_tipo < 0:
            return None
    try:
        identificativo, latitudine, longitudine = int(testa[0]), float(lat), float(lon)
    except ValueError:
        return None
    # Riquadro che contiene l'Italia: fuori le coordinate sono sbagliate.
    if not (35.0 <= latitudine <= 47.3 and 6.0 <= longitudine <= 19.0):
        return None
    parti_nome = [p for p in testa[pos_tipo + 1:] if p and p != "gestori.prezzibenzina.it"]
    return {
        "id": identificativo,
        "bandiera": testa[pos_tipo - 1],
        "autostrada": testa[pos_tipo] == "Autostradale",
        "nome": " ".join(parti_nome),
        "indirizzo": indirizzo,
        "comune": comune,
        "provincia": provincia,
        "lat": round(latitudine, 5),
        "lon": round(longitudine, 5),
    }


def leggi_riga_prezzo(riga: str) -> tuple[int, str, int, bool, int] | None:
    """(id impianto, carburante, millesimi di euro, self, minuti) o None.

    I minuti contano dal 1/1/1970 in ora italiana, come scritta nel file.
    """
    campi = [c.strip() for c in riga.split("|")]
    if len(campi) != 5 or campi[3] not in ("0", "1"):
        return None
    try:
        quando = dt.datetime.strptime(campi[4], "%d/%m/%Y %H:%M:%S")
        prezzo = round(float(campi[2]) * 1000)
        identificativo = int(campi[0])
    except (ValueError, OverflowError):
        return None
    if prezzo <= 0 or not campi[1]:
        return None
    minuti = int((quando - EPOCA).total_seconds() // 60)
    return identificativo, _pulisci(campi[1]), prezzo, campi[3] == "1", minuti


def _leggi_tutte(righe: list[str], lettore, nome: str) -> list:
    lette = [x for x in map(lettore, righe) if x is not None]
    scartate = len(righe) - len(lette)
    if righe and scartate / len(righe) > SCARTI_MASSIMI:
        raise DatiNonValidi(f"{nome}: {scartate} righe illeggibili su {len(righe)}")
    return lette


# --- Costruzione ------------------------------------------------------------
def costruisci(
    anagrafica: bytes,
    prezzi: bytes,
    minimo_impianti: int = MINIMO_IMPIANTI,
    minimo_prezzi: int = MINIMO_PREZZI,
) -> dict:
    """Unisce i due file nel formato compatto letto dall'app."""
    data_a, righe_a = _righe(anagrafica, INTESTAZIONE_ANAGRAFICA, "anagrafica")
    data_p, righe_p = _righe(prezzi, INTESTAZIONE_PREZZI, "prezzi")
    if data_a != data_p:
        raise DatiNonValidi(f"date diverse: anagrafica {data_a}, prezzi {data_p}")
    impianti = {i["id"]: i for i in _leggi_tutte(righe_a, leggi_riga_impianto, "anagrafica")}
    elenco_prezzi = _leggi_tutte(righe_p, leggi_riga_prezzo, "prezzi")
    if len(impianti) < minimo_impianti:
        raise DatiNonValidi(f"solo {len(impianti)} impianti (minimo {minimo_impianti})")
    if len(elenco_prezzi) < minimo_prezzi:
        raise DatiNonValidi(f"solo {len(elenco_prezzi)} prezzi (minimo {minimo_prezzi})")

    # Se una combinazione compare due volte vale la comunicazione piu' recente.
    ultimi: dict[tuple[int, str, bool], tuple[int, int]] = {}
    for identificativo, carburante, prezzo, self_service, minuti in elenco_prezzi:
        chiave = (identificativo, carburante, self_service)
        if identificativo in impianti and (chiave not in ultimi or minuti > ultimi[chiave][1]):
            ultimi[chiave] = (prezzo, minuti)

    per_gruppo = defaultdict(list)
    conteggio = Counter()
    for (_, carburante, _), (prezzo, _) in ultimi.items():
        per_gruppo[classifica(carburante)].append(prezzo)
        conteggio[carburante] += 1
    mediane = {gruppo: statistics.median(valori) for gruppo, valori in per_gruppo.items()}

    nomi = [nome for nome, _ in conteggio.most_common()]
    indice = {nome: i for i, nome in enumerate(nomi)}

    prezzi_impianto = defaultdict(list)
    for (identificativo, carburante, self_service), (prezzo, minuti) in ultimi.items():
        mediana = mediane[classifica(carburante)]
        anomalo = not ANOMALO_SOTTO * mediana <= prezzo <= ANOMALO_SOPRA * mediana
        segni = (1 if self_service else 0) | (2 if anomalo else 0)
        prezzi_impianto[identificativo].append([indice[carburante], segni, prezzo, minuti])

    return {
        "formato": VERSIONE_FORMATO,
        "data": data_p.isoformat(),
        "fonte": "MIMIT - Osservaprezzi Carburanti",
        "licenza": "https://www.dati.gov.it/iodl/2.0/",
        "carburanti": [[nome, *classifica(nome)] for nome in nomi],
        "impianti": [
            [
                i["id"], i["bandiera"], i["nome"], i["indirizzo"], i["comune"],
                i["provincia"], i["lat"], i["lon"], int(i["autostrada"]),
                sorted(prezzi_impianto[i["id"]]),
            ]
            for i in sorted(impianti.values(), key=lambda x: x["id"])
            if i["id"] in prezzi_impianto
        ],
    }


def controlla_rispetto_a(nuovi: dict, precedente: dict | None) -> bool:
    """True se i nuovi dati vanno pubblicati; solleva errore se sospetti."""
    if not precedente:
        return True
    if nuovi["data"] < precedente["data"]:
        raise DatiNonValidi(f"dati piu' vecchi di quelli online: {nuovi['data']} < {precedente['data']}")
    if len(nuovi["impianti"]) < precedente["impianti"] * (1 - CALO_MASSIMO):
        raise DatiNonValidi(
            f"impianti crollati da {precedente['impianti']} a {len(nuovi['impianti'])}"
        )
    return True


PAGINA = """<!doctype html>
<html lang="it"><meta charset="utf-8"><title>Dati carburanti</title>
<h1>Prezzi dei carburanti, dati del {data}</h1>
<p>Fonte: <a href="https://www.mimit.gov.it/it/open-data/elenco-dataset/carburanti-prezzi-praticati-e-anagrafica-degli-impianti">MIMIT - Osservaprezzi Carburanti</a>,
licenza <a href="https://www.dati.gov.it/iodl/2.0/">IODL 2.0</a>. Dati rielaborati: formato alleggerito, impianti senza prezzi o coordinate esclusi.</p>
<p><a href="versione.json">versione.json</a> &middot; <a href="dati.json">dati.json</a></p>
</html>
"""


def scrivi(dati: dict, uscita: Path, archivi: list[str] | None = None) -> dict:
    uscita.mkdir(parents=True, exist_ok=True)
    corpo = json.dumps(dati, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    versione = {
        "formato": dati["formato"],
        "data": dati["data"],
        "sha256": hashlib.sha256(corpo).hexdigest(),
        "byte": len(corpo),
        "impianti": len(dati["impianti"]),
    }
    if archivi is not None:
        versione["storico"] = archivi
    (uscita / "dati.json").write_bytes(corpo)
    (uscita / "versione.json").write_text(json.dumps(versione), encoding="utf-8")
    (uscita / "index.html").write_text(PAGINA.format(data=dati["data"]), encoding="utf-8")
    return versione


# --- Rete -------------------------------------------------------------------
def scarica(url: str, tentativi: int = 4, attesa: float = 20) -> bytes:
    for numero in range(1, tentativi + 1):
        try:
            richiesta = urllib.request.Request(url, headers={"User-Agent": "dati-carburanti/1.0"})
            with urllib.request.urlopen(richiesta, timeout=60) as risposta:
                corpo = risposta.read()
                attesi = risposta.headers.get("Content-Length")
                if attesi and int(attesi) != len(corpo):
                    raise OSError(f"scaricati {len(corpo)} byte su {attesi}")
                return corpo
        except OSError as errore:
            print(f"Tentativo {numero} fallito per {url}: {errore}", file=sys.stderr)
            if numero == tentativi:
                raise DatiNonValidi(f"impossibile scaricare {url}") from errore
            time.sleep(attesa * numero)
    raise AssertionError("irraggiungibile")


def scarica_facoltativo(url: str, tentativi: int = 3) -> bytes | None:
    """Come scarica, ma None se il file non esiste (404)."""
    for numero in range(1, tentativi + 1):
        try:
            richiesta = urllib.request.Request(url, headers={"User-Agent": "dati-carburanti/1.0"})
            with urllib.request.urlopen(richiesta, timeout=90) as risposta:
                return risposta.read()
        except OSError as errore:
            if isinstance(errore, urllib.error.HTTPError) and errore.code == 404:
                return None
            if numero == tentativi:
                raise
            time.sleep(10 * numero)
    raise AssertionError("irraggiungibile")


def prepara_storico(dati: dict, precedente: str) -> dict:
    # L'aggiunta finale evita una copia vecchia rimasta nella cache.
    indirizzo = precedente.replace("versione.json", "storico.json.gz")
    try:
        contenuto = scarica_facoltativo(f"{indirizzo}?t={int(time.time())}")
    except OSError as errore:
        # Ripartire da zero cancellerebbe i giorni raccolti finora.
        raise DatiNonValidi(f"storico online non leggibile: {errore}") from errore
    return storico.aggiorna(storico.leggi(contenuto), dati, scarica_facoltativo)


def leggi_precedente(url: str) -> dict | None:
    """versione.json gia' online; None se non c'e' ancora (404)."""
    try:
        with urllib.request.urlopen(url, timeout=30) as risposta:
            return json.load(risposta)
    except urllib.error.HTTPError as errore:
        if errore.code == 404:
            return None
        raise DatiNonValidi(f"versione online non leggibile: {errore}") from errore
    except (OSError, ValueError) as errore:
        raise DatiNonValidi(f"versione online non leggibile: {errore}") from errore


def main(argomenti: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description="Prepara i dati dei carburanti per l'app")
    p.add_argument("--uscita", type=Path, required=True)
    p.add_argument("--anagrafica", type=Path, help="usa questo file invece di scaricarlo")
    p.add_argument("--prezzi", type=Path, help="usa questo file invece di scaricarlo")
    p.add_argument("--precedente", help="indirizzo di versione.json gia' pubblicato")
    a = p.parse_args(argomenti)
    try:
        anagrafica = a.anagrafica.read_bytes() if a.anagrafica else scarica(URL_ANAGRAFICA)
        prezzi = a.prezzi.read_bytes() if a.prezzi else scarica(URL_PREZZI)
        dati = costruisci(anagrafica, prezzi)
        precedente = leggi_precedente(a.precedente) if a.precedente else None
        controlla_rispetto_a(dati, precedente)
        passato = prepara_storico(dati, a.precedente) if a.precedente else None
        versione = scrivi(dati, a.uscita, passato["archivi"] if passato else None)
        if passato:
            storico.scrivi(passato, dati, a.uscita, ANOMALO_SOTTO, ANOMALO_SOPRA)
    except DatiNonValidi as errore:
        print(f"ERRORE: {errore}. Online restano i dati precedenti.", file=sys.stderr)
        return 1
    da_pubblicare = not precedente or any(
        precedente.get(c) != versione.get(c) for c in ("sha256", "storico"))
    print(f"Dati del {versione['data']}: {versione['impianti']} impianti, {versione['byte']} byte")
    print(f"da_pubblicare={str(da_pubblicare).lower()}")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as f:
            f.write(f"da_pubblicare={str(da_pubblicare).lower()}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
