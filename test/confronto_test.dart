import 'package:app_benzina/domain/confronto.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:flutter_test/flutter_test.dart';

import 'aiuti.dart';

void main() {
  Risultato? esito(
    List<Distributore> elenco, [
    int indice = 0,
    String g = Gruppi.benzina,
  ]) => Confronto(
    distributori: elenco,
    gruppo: g,
    adesso: adesso,
  ).risultato(elenco[indice]);

  group('colori', () {
    // Media con gli altri due: il primo è a -20, 0 o +20 millesimi esatti.
    test('almeno 2 centesimi sotto la media: conveniente', () {
      final r = esito([
        impianto(1, [prezzo(1780)]),
        impianto(2, [prezzo(1810)]),
        impianto(3, [prezzo(1810)]),
      ])!;
      expect(r.mediaMillesimi, 1800);
      expect(r.esito, Esito.conveniente);
    });
    test('1,9 centesimi sotto: nella media', () {
      final r = esito([
        impianto(1, [prezzo(1781)]),
        impianto(2, [prezzo(1810)]),
        impianto(3, [prezzo(1809)]),
      ])!;
      expect(r.mediaMillesimi, 1800);
      expect(r.esito, Esito.medio);
    });
    test('almeno 2 centesimi sopra: caro', () {
      final r = esito([
        impianto(1, [prezzo(1820)]),
        impianto(2, [prezzo(1790)]),
        impianto(3, [prezzo(1790)]),
      ])!;
      expect(r.esito, Esito.caro);
    });
    test('meno di tre prezzi: nessun colore', () {
      final r = esito([
        impianto(1, [prezzo(1500)]),
        impianto(2, [prezzo(1900)]),
      ])!;
      expect(r.esito, Esito.senzaConfronto);
      expect(r.mediaMillesimi, isNull);
    });
  });

  group('media', () {
    test('conta solo entro 5 km', () {
      final r = esito([
        impianto(1, [prezzo(1800)]),
        impianto(2, [prezzo(1800)], km: 2),
        impianto(3, [prezzo(1800)], km: 4.99),
        impianto(4, [prezzo(3000)], km: 5.01),
        impianto(5, [prezzo(3000)], km: -5.01),
      ])!;
      expect(r.confrontati, 3);
      expect(r.mediaMillesimi, 1800);
    });
    test('la griglia trova gli stessi vicini di un calcolo diretto', () {
      final elenco = [
        for (var i = 0; i < 400; i++)
          impianto(
            i,
            [prezzo(1500 + i)],
            lat: 45 + (i * 37 % 200) / 1000,
            lon: 9 + (i * 91 % 200) / 1000,
          ),
      ];
      final c = Confronto(
        distributori: elenco,
        gruppo: Gruppi.benzina,
        adesso: adesso,
      );
      for (final d in elenco) {
        final vicini = elenco.where(
          (a) => distanzaKm(d.lat, d.lon, a.lat, a.lon) <= 5,
        );
        expect(c.risultato(d)!.confrontati, vicini.length);
      }
    });
    test('esclude prezzi vecchi e anomali', () {
      final elenco = [
        impianto(1, [prezzo(1800)]),
        impianto(2, [prezzo(1800)]),
        impianto(3, [prezzo(1800)]),
        impianto(4, [prezzo(1000, quando: DateTime(2026, 12, 1))]),
        impianto(5, [prezzo(100, anomalo: true)]),
      ];
      expect(esito(elenco)!.mediaMillesimi, 1800);
      expect(esito(elenco, 3)!.esito, Esito.vecchio);
      expect(esito(elenco, 4)!.esito, Esito.anomalo);
    });
    test('8 giorni esatti sono ancora validi, un minuto in più no', () {
      final limite = adesso.subtract(const Duration(days: 8));
      expect(prezzo(1800, quando: limite).vecchio(adesso), isFalse);
      expect(
        prezzo(
          1800,
          quando: limite.subtract(const Duration(minutes: 1)),
        ).vecchio(adesso),
        isTrue,
      );
    });
    test('self con self, servito con servito', () {
      final elenco = [
        impianto(1, [prezzo(1800), prezzo(2100, self: false)]),
        impianto(2, [prezzo(1800)]),
        impianto(3, [prezzo(1800)]),
        impianto(4, [prezzo(2100, self: false)]),
      ];
      expect(esito(elenco)!.confrontati, 3);
      final servito = esito(elenco, 3)!;
      expect(servito.prezzo.self, isFalse);
      expect(servito.confrontati, 1);
    });
    test('carburanti diversi non si mescolano', () {
      final elenco = [
        impianto(1, [prezzo(1800), prezzo(700, gruppo: Gruppi.gpl)]),
        impianto(2, [prezzo(1800)]),
        impianto(3, [prezzo(1800)]),
      ];
      expect(esito(elenco)!.mediaMillesimi, 1800);
      expect(esito(elenco, 1, Gruppi.gpl), isNull);
    });
  });

  test('prezzo minimo di un gruppo: self valido, servito solo se manca', () {
    final elenco = [
      impianto(1, [prezzo(1800)]),
      impianto(2, [prezzo(1750)]),
      impianto(3, [prezzo(1700, self: false)]),
      impianto(4, [prezzo(1000, quando: DateTime(2026, 12, 1))]),
    ];
    final c = Confronto(
      distributori: elenco,
      gruppo: Gruppi.benzina,
      adesso: adesso,
    );
    expect(c.minimo(elenco), 1750);
    expect(c.minimo([elenco[2]]), 1700);
    expect(c.minimo([elenco[3]]), isNull);
  });

  group('prezzo mostrato', () {
    test('self anche se il servito costa meno', () {
      expect(
        impianto(1, [
          prezzo(1700, self: false),
          prezzo(1800),
        ]).prezzoPer(Gruppi.benzina, adesso)!.millesimi,
        1800,
      );
    });
    test('tra prodotti dello stesso gruppo il meno caro valido', () {
      final d = impianto(1, [
        prezzo(2100, gruppo: Gruppi.ottani100, nome: 'A'),
        prezzo(2000, gruppo: Gruppi.ottani100, nome: 'B'),
        prezzo(100, gruppo: Gruppi.ottani100, nome: 'C', anomalo: true),
      ]);
      expect(d.prezzoPer(Gruppi.ottani100, adesso)!.carburante.nome, 'B');
    });
  });

  test('distanza Roma-Milano', () {
    expect(distanzaKm(41.9028, 12.4964, 45.4642, 9.19), closeTo(477, 2));
  });
}
