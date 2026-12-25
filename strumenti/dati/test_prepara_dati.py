"""Test dello script dati. Esecuzione: python -m unittest discover strumenti/dati"""

import json
import tempfile
import unittest
from pathlib import Path

import prepara_dati as pd

INT_A = "|".join(pd.INTESTAZIONE_ANAGRAFICA)
INT_P = "|".join(pd.INTESTAZIONE_PREZZI)
RIGHE_A = [
    "1|ROSSI|Q8|Stradale|Q8 ROMA|VIA ROMA 1  00100|ROMA|RM|41.9000001|12.5",
    "2|BIANCHI \"SRL\"|Esso|Autostradale|PO\tEST|A13 KM 43|FERRARA|FE|44.8|11.6",
    "3|VERDI|Ip|Stradale|SENZA PREZZI|VIA X|MILANO|MI|45.4|9.2",
]
RIGHE_P = [
    "1|Benzina|1.799|1|23/12/2026 07:00:00",
    "1|Benzina|1.999|0|23/12/2026 07:00:00",
    "2|Benzina|1.899|1|10/12/2026 07:30:59",
    "2|HiQ Perform+|2.199|1|23/12/2026 07:00:00",
]


def file_a(righe=RIGHE_A, data="2026-12-23"):
    return "\n".join([f"Estrazione del {data}", INT_A, *righe, ""]).encode()


def file_p(righe=RIGHE_P, data="2026-12-23"):
    return "\n".join([f"Estrazione del {data}", INT_P, *righe, ""]).encode()


def crea(a=None, p=None, **k):
    k = {"minimo_impianti": 1, "minimo_prezzi": 1} | k
    return pd.costruisci(a or file_a(), p or file_p(), **k)


class LetturaImpianti(unittest.TestCase):
    def test_riga_normale(self):
        i = pd.leggi_riga_impianto(RIGHE_A[0])
        self.assertEqual((i["id"], i["bandiera"], i["nome"]), (1, "Q8", "Q8 ROMA"))
        self.assertEqual((i["indirizzo"], i["lat"]), ("VIA ROMA 1 00100", 41.9))
        self.assertFalse(i["autostrada"])

    def test_separatore_dentro_il_nome(self):
        for nome in ("STOIL | gestori.prezzibenzina.it", "STOIL || gestori.prezzibenzina.it"):
            i = pd.leggi_riga_impianto(f"9|S.R.L.|Pompe Bianche|Stradale|{nome}|VIA A|ANZIO|RM|41.4|12.6")
            self.assertEqual((i["bandiera"], i["nome"], i["comune"]), ("Pompe Bianche", "STOIL", "ANZIO"))

    def test_separatore_dentro_gestore_e_nome(self):
        i = pd.leggi_riga_impianto(
            "9|PRA | gestori.prezzibenzina.it|Smaf|Stradale|PRA | gestori.prezzibenzina.it|VIA A|ZOCCA|MO|44.3|11.0")
        self.assertEqual((i["bandiera"], i["nome"], i["indirizzo"]), ("Smaf", "PRA", "VIA A"))

    def test_coordinate_mancanti_o_fuori_italia(self):
        for coord in ("|", "0|0", "12.5|41.9", "x|y", "nan|12"):
            self.assertIsNone(pd.leggi_riga_impianto(f"1|R|Q8|Stradale|N|V|ROMA|RM|{coord}"))


class LetturaPrezzi(unittest.TestCase):
    def test_riga_normale(self):
        r = pd.leggi_riga_prezzo("1|Benzina|1.799|1|01/01/1970 01:30:59")
        self.assertEqual(r, (1, "Benzina", 1799, True, 90))

    def test_righe_rotte(self):
        for riga in ("1|Benzina|abc|1|23/12/2026 07:00:00", "1|Benzina|1.7|2|23/12/2026 07:00:00",
                     "1|Benzina|1.7|1|2026-12-23", "1|Benzina", "1|Benzina|0|1|23/12/2026 07:00:00",
                     "1|Benzina|nan|1|23/12/2026 07:00:00"):
            self.assertIsNone(pd.leggi_riga_prezzo(riga), riga)


class Carburanti(unittest.TestCase):
    def test_classificazione(self):
        attesi = {
            "Benzina": "benzina", "Gasolio": "diesel", "GPL": "gpl", "Metano": "metano", "L-GNC": "metano",
            "Benzina WR 100": "ottani100", "HiQ Perform+": "ottani100", "Blue Super": "ottani100",
            "Benzina Plus 98": "altri", "Blue Diesel": "altri", "GNL": "altri", "V-Power": "altri",
            "Benzina Shell V Power": "altri", "F101": "altri",
        }
        for nome, categoria in attesi.items():
            self.assertEqual(pd.classifica(nome)[0], categoria, nome)

    def test_gruppi_di_altri(self):
        attesi = {
            "HVOlution": "HVO", "GASOLIO HVO": "HVO", "BCHVO": "HVO", "Blu Diesel Alpino": "Gasolio invernale",
            "Gasolio artico": "Gasolio invernale", "Hi-Q Diesel": "Diesel speciale",
            "Benzina Speciale 98 Ottani": "Benzina speciale", "Nome Mai Visto": "Altro",
        }
        for nome, gruppo in attesi.items():
            self.assertEqual(pd.classifica(nome), ("altri", gruppo), nome)


class Costruzione(unittest.TestCase):
    def test_unione(self):
        d = crea()
        self.assertEqual(d["data"], "2026-12-23")
        self.assertEqual([i[0] for i in d["impianti"]], [1, 2])  # il 3 non ha prezzi
        self.assertEqual(d["carburanti"][0], ["Benzina", "benzina", "Benzina"])
        self.assertEqual([p[:3] for p in d["impianti"][0][9]], [[0, 0, 1999], [0, 1, 1799]])
        self.assertEqual(d["impianti"][1][8], 1)

    def test_prezzo_anomalo_segnalato(self):
        d = crea(p=file_p(RIGHE_P + ["3|Benzina|0.100|1|23/12/2026 07:00:00"]))
        self.assertEqual(d["impianti"][2][9][0][1], 1 | 2)

    def test_doppione_vince_il_piu_recente(self):
        d = crea(p=file_p(["1|Benzina|1.700|1|23/12/2026 07:00:00", "1|Benzina|1.800|1|20/12/2026 07:00:00"]))
        self.assertEqual([p[2] for p in d["impianti"][0][9]], [1700])

    def test_file_rotti(self):
        casi = {
            "vuoto": dict(a=b" "),
            "pagina di errore": dict(p=b"<html>Errore</html>"),
            "intestazione": dict(p=file_p().replace(b"isSelf", b"self")),
            "date diverse": dict(p=file_p(data="2026-12-22")),
            "pochi impianti": dict(minimo_impianti=10),
            "pochi prezzi": dict(minimo_prezzi=10),
            "righe illeggibili": dict(p=file_p(RIGHE_P + ["rotta"])),
        }
        for nome, k in casi.items():
            with self.subTest(nome), self.assertRaises(pd.DatiNonValidi):
                crea(**k)


class Pubblicazione(unittest.TestCase):
    def test_confronto_con_il_giorno_prima(self):
        d = crea()
        self.assertTrue(pd.controlla_rispetto_a(d, None))
        self.assertTrue(pd.controlla_rispetto_a(d, {"data": "2026-12-22", "impianti": 2}))
        with self.assertRaises(pd.DatiNonValidi):
            pd.controlla_rispetto_a(d, {"data": "2026-12-24", "impianti": 2})
        with self.assertRaises(pd.DatiNonValidi):
            pd.controlla_rispetto_a(d, {"data": "2026-12-22", "impianti": 100})

    def test_scrittura(self):
        with tempfile.TemporaryDirectory() as cartella:
            v = pd.scrivi(crea(), Path(cartella))
            corpo = (Path(cartella) / "dati.json").read_bytes()
            self.assertEqual((v["byte"], v["impianti"]), (len(corpo), 2))
            self.assertEqual(json.loads(corpo)["formato"], 1)

    def test_errore_non_scrive_nulla(self):
        with tempfile.TemporaryDirectory() as cartella:
            base = Path(cartella)
            (base / "a.csv").write_bytes(b"")
            (base / "p.csv").write_bytes(file_p())
            esito = pd.main(["--uscita", str(base / "out"), "--anagrafica", str(base / "a.csv"),
                             "--prezzi", str(base / "p.csv")])
            self.assertEqual(esito, 1)
            self.assertFalse((base / "out").exists())


if __name__ == "__main__":
    unittest.main()
