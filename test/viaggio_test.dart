import 'dart:io';
import 'dart:typed_data';

import 'package:app_benzina/data/lettore_dati.dart';
import 'package:app_benzina/domain/soste.dart';
import 'package:app_benzina/domain/strade.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scrive una rete nello stesso formato di strumenti/strade.
/// Nodi in centomillesimi di grado; tratti (da, a, metri, decimi, tipo).
Uint8List rete(List<(int, int)> nodi, List<(int, int, int, int, int)> tratti) {
  final b = <int>[];
  void u(int v) {
    while (v > 127) {
      b.add(v & 127 | 128);
      v >>= 7;
    }
    b.add(v);
  }

  void s(int v) => u(v >= 0 ? v << 1 : (-v << 1) - 1);
  u(1);
  u(nodi.length);
  var y = 0, x = 0;
  for (final (la, lo) in nodi) {
    s(la - y);
    s(lo - x);
    (y, x) = (la, lo);
  }
  u(tratti.length);
  var prima = 0;
  for (final (da, a, m, t, tipo) in tratti) {
    u(da - prima);
    s(a - da);
    prima = da;
    u(m);
    u(t);
    u(tipo);
    u(0);
  }
  return Uint8List.fromList(b);
}

void main() {
  group('strade', () {
    // Strada normale A-B-C verso est lungo il 45° parallelo, con una
    // traversa verso nord in B; sopra, un'autostrada A-C con le due
    // carreggiate; D-E isolati, come un'isola.
    const a = (4500000, 1000000), b = (4500000, 1100000);
    const c = (4500000, 1200000), n = (4505000, 1100000);
    final r = ReteStradale(
      rete(
        [a, b, c, n, (4000000, 900000), (4000000, 910000)],
        [
          (0, 1, 78600, 47000, 4),
          (1, 2, 78600, 47000, 4),
          (1, 3, 5560, 4000, 4),
          (4, 5, 8500, 6000, 4),
        ],
      ),
    );
    const partenza = (lat: 45.0, lon: 10.1), arrivo = (lat: 45.0, lon: 11.9);
    Fermata f(int id, double lat, double lon, {bool autostrada = false}) =>
        (id: id, lat: lat, lon: lon, autostrada: autostrada);

    test('chilometri, tempo e linea', () {
      final p = r.calcola(partenza, arrivo, const [])!;
      expect(p.km, closeTo(0.9 * 78.6 * 2, 0.2));
      expect(p.minuti, closeTo(0.9 * 94000 / 600, 0.5));
      expect(p.linea.first, partenza);
      expect(p.linea.last, arrivo);
      final indietro = r.calcola(arrivo, partenza, const [])!;
      expect(indietro.km, closeTo(p.km, 0.01));
    });

    test('distributori sulla strada, con deviazione e troppo lontani', () {
      final p = r.calcola(partenza, arrivo, [
        f(1, 45.001, 10.5),
        f(2, 45.01, 11.001), // Un quinto della traversa: 80 s all'andata.
        f(3, 45.049, 11.001), // In fondo alla traversa: oltre 10 minuti.
        f(4, 45.02, 10.5), // Due chilometri fuori strada.
        f(5, 45.001, 10.6, autostrada: true), // Niente autostrada qui.
      ])!;
      expect(p.fermate.map((x) => x.id), [1, 2]);
      final [uno, due] = p.fermate;
      expect(uno.km, closeTo(0.4 * 78.6, 0.5));
      expect(uno.minutiInPiu, lessThan(1));
      expect(due.minutiInPiu, closeTo(2 * 80 / 60, 0.5));
      expect(due.kmInPiu, closeTo(2.2, 0.4));
    });

    test('verso un\'isola non c\'è strada', () {
      expect(r.calcola(partenza, (lat: 40.0, lon: 9.05), const []), isNull);
    });

    test('in autostrada solo l\'area sul proprio lato', () {
      final r = ReteStradale(
        rete(
          [
            (4500000, 1000000),
            (4500000, 1001000),
            (4500000, 1200000),
            (4500000, 1201000),
            (4500020, 1001000),
            (4500020, 1200000),
          ],
          [
            (0, 1, 786, 600, 4),
            (0, 4, 786, 600, 4),
            (1, 2, 156000, 50000, 1), // Verso est.
            (2, 3, 786, 600, 4),
            (3, 5, 786, 600, 4),
            (5, 4, 156000, 50000, 1), // Verso ovest.
          ],
        ),
      );
      final aree = [
        f(1, 44.9993, 11.0, autostrada: true), // A sud: per chi va a est.
        f(2, 45.0010, 11.0, autostrada: true), // A nord: per chi va a ovest.
      ];
      const ovest = (lat: 45.0, lon: 10.005), est = (lat: 45.0, lon: 12.005);
      expect(r.calcola(ovest, est, aree)!.fermate.single.id, 1);
      expect(r.calcola(est, ovest, aree)!.fermate.single.id, 2);
    });
  });

  group('strade vere', () {
    final r = ReteStradale(
      Uint8List.fromList(
        gzip.decode(File('assets/strade.bin').readAsBytesSync()),
      ),
    );
    const napoli = (lat: 40.852, lon: 14.268);
    const milano = (lat: 45.464, lon: 9.190);
    const roma = (lat: 41.902, lon: 12.496);
    const palermo = (lat: 38.116, lon: 13.361);
    const cagliari = (lat: 39.223, lon: 9.121);
    const sassari = (lat: 40.727, lon: 8.560);
    const firenze = (lat: 43.770, lon: 11.256);
    // Chilometri e ore su strada secondo i navigatori, con un margine.
    for (final (nome, a, b, km, ore) in [
      ('Napoli-Milano', napoli, milano, 772, 7.7),
      ('Roma-Firenze', roma, firenze, 275, 3.1),
      (
        'Bari-Trieste',
        (lat: 41.117, lon: 16.872),
        (lat: 45.650, lon: 13.777),
        950,
        9.3,
      ),
      ('Roma-Palermo', roma, palermo, 925, 10.5),
      ('Cagliari-Sassari', cagliari, sassari, 213, 2.5),
    ]) {
      test(nome, () {
        final t = Stopwatch()..start();
        final p = r.calcola(a, b, const [])!;
        // ignore: avoid_print
        print(
          '$nome ${p.km.round()} km, ${(p.minuti / 60).toStringAsFixed(1)} '
          'h, ${p.linea.length} punti, ${t.elapsedMilliseconds} ms',
        );
        expect(p.km, closeTo(km, km * 0.06));
        expect(p.minuti / 60, closeTo(ore, ore * 0.2));
      });
    }
    test('aree di servizio: quasi tutte nella direzione giusta', () {
      final dati = leggiDati(
        gzip.decode(File('assets/dati_iniziali.bin').readAsBytesSync()),
      );
      final aree = {
        for (final d in dati.distributori)
          if (d.autostrada &&
              d.indirizzo.toUpperCase().contains('MILANO-NAPOLI'))
            d.id: d.indirizzo.toLowerCase(),
      };
      final fermate = [
        for (final d in dati.distributori)
          if (aree.containsKey(d.id))
            (id: d.id, lat: d.lat, lon: d.lon, autostrada: true),
      ];
      for (final (da, a, giusta, sbagliata) in [
        (napoli, milano, 'nord', 'sud'),
        (milano, napoli, 'sud', 'nord'),
      ]) {
        final trovate = [
          for (final f in r.calcola(da, a, fermate)!.fermate) aree[f.id]!,
        ];
        int quante(String verso) =>
            trovate.where((i) => i.contains(verso)).length;
        expect(quante(giusta), greaterThan(8));
        expect(quante(sbagliata) * 5, lessThan(quante(giusta)));
      }
    });
    test('dal continente alla Sardegna non c\'è strada', () {
      expect(r.calcola(milano, cagliari, const []), isNull);
    });
  });

  group('soste', () {
    Candidata c(int id, int prezzo, double km, {double minuti = 0}) =>
        Candidata(
          id: id,
          millesimi: prezzo,
          km: km,
          kmInPiu: minuti,
          minutiInPiu: minuti,
        );
    Piano? piano(
      List<Candidata> candidate, {
      double km = 800,
      double iniziale = 20,
    }) => pianificaSoste(
      candidate: candidate,
      km: km,
      capacita: 40,
      iniziale: iniziale,
      consumo: 20,
    );

    test('se il carburante basta non ci si ferma', () {
      final p = piano([c(1, 1500, 100)], km: 200)!;
      expect(p.soste, isEmpty);
      expect(p.arrivo, closeTo(10, 0.5));
    });

    test('sceglie il meno caro raggiungibile', () {
      final p = piano([c(1, 1900, 50), c(2, 1700, 250), c(3, 1950, 300)])!;
      expect(p.soste.map((s) => s.dove.id), [2]);
      // 800 km = 40 litri, più 2 di riserva, meno i 20 di partenza.
      expect(p.quantita, closeTo(22, 1));
      expect(p.arrivo, closeTo(2, 0.8));
    });

    test('mette poco dove è caro e il resto dove costa meno', () {
      final p = piano([c(1, 1950, 100), c(2, 1650, 420)], iniziale: 12)!;
      expect(p.soste.map((s) => s.dove.id), [1, 2]);
      expect(p.soste.first.quantita, lessThan(p.soste.last.quantita));
    });

    test('mai una sosta per un litro', () {
      // Dopo il pieno in 1 mancherebbe pochissimo per arrivare.
      final p = piano([c(1, 1700, 60), c(2, 1900, 400)], km: 830)!;
      for (final s in p.soste) {
        expect(s.quantita, greaterThanOrEqualTo(6 - 1e-9));
      }
    });

    test('non devia per pochi centesimi', () {
      final p = piano([c(1, 1700, 200), c(2, 1690, 210, minuti: 10)])!;
      expect(p.soste.single.dove.id, 1);
    });

    test('troppa strada senza distributori', () {
      expect(piano([c(1, 1700, 900)], km: 1500), isNull);
      expect(piano(const []), isNull);
    });
  });
}
