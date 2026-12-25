"""Test dello storico. Esecuzione: python -m unittest discover strumenti/dati"""

import gzip
import io
import json
import tarfile
import tempfile
import unittest
from pathlib import Path

import storico as st


def dati(data, prezzo=1800, identificativo=1):
    return {
        "data": data,
        "carburanti": [["Benzina", "benzina", "Benzina"]],
        "impianti": [[identificativo, "Q8", "", "", "", "", 0, 0, 0, [[0, 1, prezzo, 77]]]],
    }


def archivio(giorni):
    """giorni: {"20260701": ["1|Benzina|1.8|1|x", ...]}"""
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w:gz") as t:
        for g, righe in giorni.items():
            corpo = "\n".join(["Estrazione", "intestazione", *righe, ""]).encode()
            info = tarfile.TarInfo(f"./x/prezzo_alle_8-{g}.csv")
            info.size = len(corpo)
            t.addfile(info, io.BytesIO(corpo))
    return b.getvalue()


def niente(_):
    return None


G = st.giorno


class Storico(unittest.TestCase):
    def test_solo_i_cambi(self):
        s = st.vuoto()
        for data, p in (("2026-12-20", 1800), ("2026-12-21", 1800), ("2026-12-22", 1790)):
            st.aggiorna(s, dati(data, p), niente)
        self.assertEqual(s["serie"], {"1|1|Benzina": [G("2026-12-20"), 1800, G("2026-12-22"), 1790]})
        self.assertEqual(s["giorni"], [[G("2026-12-20"), G("2026-12-22")]])

    def test_stesso_giorno_due_volte(self):
        s = st.aggiorna(st.vuoto(), dati("2026-12-20", 1800), niente)
        st.aggiorna(s, dati("2026-12-20", 1750), niente)
        self.assertEqual(s["serie"]["1|1|Benzina"], [G("2026-12-20"), 1750])

    def test_non_piu_venduto(self):
        s = st.aggiorna(st.vuoto(), dati("2026-12-20"), niente)
        st.aggiorna(s, dati("2026-12-21", identificativo=2), niente)
        self.assertEqual(s["serie"]["1|1|Benzina"], [G("2026-12-20"), 1800, G("2026-12-21"), 0])

    def test_archivio_riempie_il_buco_senza_toccare_il_resto(self):
        s = st.aggiorna(st.vuoto(), dati("2026-09-28", 1700), niente)
        st.aggiorna(s, dati("2026-10-02", 1900), niente)
        chieste = []

        def scarica(url):
            chieste.append(url)
            return archivio({
                "20260930": ["1|Benzina|1.72|1|x", "rotta"],
                "20260929": ["1|Benzina|1.71|1|x", "2|Gasolio|1.6|0|x"],
            }) if "2026_3" in url else None

        st.aggiorna(s, dati("2026-10-03", 1900), scarica)
        self.assertEqual(s["archivi"], ["2026_3"])
        self.assertEqual(s["serie"]["1|1|Benzina"], [
            G("2026-09-28"), 1700, G("2026-09-29"), 1710, G("2026-09-30"), 1720,
            G("2026-10-02"), 1900])
        self.assertEqual(s["serie"]["2|0|Gasolio"], [
            G("2026-09-29"), 1600, G("2026-09-30"), 0])
        self.assertEqual(s["giorni"], [
            [G("2026-09-28"), G("2026-09-30")], [G("2026-10-02"), G("2026-10-03")]])
        # Non si scarica due volte.
        chieste.clear()
        st.aggiorna(s, dati("2026-10-04", 1900), scarica)
        self.assertFalse(any("2026_3" in u for u in chieste))

    def test_archivio_rotto_o_irraggiungibile(self):
        def guasto(_):
            raise OSError("rete")
        for scarica in (guasto, lambda _: b"non un archivio", lambda _: archivio({})):
            s = st.aggiorna(st.vuoto(), dati("2026-12-20"), scarica)
            self.assertEqual((s["archivi"], len(s["serie"])), ([], 1))

    def test_accorcia(self):
        s = st.aggiorna(st.vuoto(), dati("2026-01-01", 1500), niente)
        st.aggiorna(s, dati("2026-01-02", 1600), niente)
        st.aggiorna(s, dati("2026-12-20", 1600), niente)
        inizio = G("2026-12-20") - st.DURATA + 1
        self.assertEqual(s["serie"]["1|1|Benzina"], [inizio, 1600])
        self.assertEqual(s["giorni"], [[G("2026-12-20")] * 2])

    def test_trimestri(self):
        self.assertEqual(st.trimestri(G("2026-12-24")), [(2026, 3)])
        self.assertEqual(st.trimestri(G("2027-01-01")), [(2026, 3), (2026, 4)])

    def test_leggi(self):
        s = st.aggiorna(st.vuoto(), dati("2026-12-20"), niente)
        self.assertEqual(st.leggi(gzip.compress(json.dumps(s).encode())), s)
        for rotto in (None, b"x", gzip.compress(b"{}"), gzip.compress(b"[]")):
            self.assertEqual(st.leggi(rotto), st.vuoto())

    def test_scrivi(self):
        s = st.aggiorna(st.vuoto(), dati("2026-12-18", 8888), niente)
        d = dati("2026-12-20", 1800)
        st.aggiorna(s, d, niente)
        with tempfile.TemporaryDirectory() as c:
            st.scrivi(s, d, Path(c), 0.6, 1.6)
            self.assertEqual(st.leggi((Path(c) / "storico.json.gz").read_bytes()), s)
            self.assertEqual(len(list((Path(c) / "storico").iterdir())), st.PEZZI)
            pezzo = json.loads((Path(c) / "storico" / "1.json").read_text("utf-8"))
        # Il prezzo assurdo non finisce nel grafico.
        self.assertEqual(pezzo["impianti"], {"1": [["Benzina", 1, [G("2026-12-20"), 1800], 77]]})
        self.assertEqual(pezzo["data"], "2026-12-20")


if __name__ == "__main__":
    unittest.main()
