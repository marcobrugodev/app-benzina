import 'dart:io';
import 'dart:math' as math;

import 'package:app_benzina/data/lettore_dati.dart';
import 'package:app_benzina/domain/comuni.dart';
import 'package:app_benzina/domain/formati.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:app_benzina/domain/raggruppamento.dart';
import 'package:app_benzina/domain/veicolo.dart';
import 'package:flutter_test/flutter_test.dart';

import 'aiuti.dart';

void main() {
  test('indirizzi del ministero ripuliti', () {
    expect(
      testoIndirizzo('VIA MAZZINI 0087 0087 9A 40138'),
      'Via Mazzini 87 9a',
    );
    expect(testoIndirizzo('BERTI PICHAT 20 0020'), 'Berti Pichat 20');
    expect(testoIndirizzo('VIA VIA DELLA PACE 71 40010'), 'Via della Pace 71');
    expect(testoIndirizzo('VIA ROMA 374, 00171 - -'), 'Via Roma 374');
    // Chilometri e numeri veri restano.
    expect(testoIndirizzo('S.P. X KM. 7,050 01010'), contains('7,050'));
    expect(testoIndirizzo('VIA ROMA 10 100'), 'Via Roma 10 100');
  });

  group('costo del pieno', () {
    test('50 litri a 1,799', () {
      expect(testoEuro(costoPienoCentesimi(prezzo(1799), 50)), '89,95 €');
    });
    test('arrotonda al centesimo', () {
      expect(costoPienoCentesimi(prezzo(1799), 45.5), 8185); // 81,8545
    });
    test('litri e chili non si mescolano', () {
      const auto = Veicolo(nome: 'Panda', capacita: 50);
      const metano = Veicolo(
        nome: 'Metano',
        capacita: 12,
        gruppo: Gruppi.metano,
      );
      expect(auto.costoPieno(prezzo(1799)), 8995);
      expect(auto.costoPieno(prezzo(1500, gruppo: Gruppi.metano)), isNull);
      expect(metano.costoPieno(prezzo(1500, gruppo: Gruppi.metano)), 1800);
      expect(metano.costoPieno(prezzo(1799)), isNull);
    });
    test('solo con il carburante del veicolo, o una sua variante', () {
      const punto = Veicolo(nome: 'Punto', capacita: 45, gruppo: Gruppi.diesel);
      const panda = Veicolo(nome: 'Panda', capacita: 37);
      const gpl = Veicolo(nome: 'Gas', capacita: 40, gruppo: Gruppi.gpl);
      bool mostra(Veicolo v, String gruppo) =>
          v.costoPieno(prezzo(1799, gruppo: gruppo)) != null;
      for (final g in [
        'Diesel',
        'Diesel speciale',
        'Gasolio invernale',
        'HVO',
      ]) {
        expect(mostra(punto, g), isTrue, reason: g);
        expect(mostra(panda, g), isFalse, reason: g);
      }
      for (final g in ['Benzina', '100 ottani', 'Benzina speciale']) {
        expect(mostra(panda, g), isTrue, reason: g);
        expect(mostra(punto, g), isFalse, reason: g);
        expect(mostra(gpl, g), isFalse, reason: g);
      }
      expect(mostra(gpl, 'GPL'), isTrue);
    });
    test('capacità con virgola o punto', () {
      expect(Veicolo.leggiCapacita(' 45,5 '), 45.5);
      expect(Veicolo.leggiCapacita('45.5'), 45.5);
    });
    test('capacità non sensate', () {
      for (final t in ['', '0', '-5', 'abc', '99999', 'NaN', 'Infinity']) {
        expect(Veicolo.leggiCapacita(t), isNull, reason: t);
      }
    });
  });

  test('formati italiani', () {
    expect(testoPrezzo(1799), '1,799');
    expect(testoPrezzo(805), '0,805');
    expect(testoEuro(5), '0,05 €');
    expect(testoNumero(45), '45');
    expect(testoNumero(45.5), '45,5');
    expect(testoDistanza(0.34), '340 m');
    expect(testoDistanza(2.345), '2,3 km');
    expect(testoDataOra(DateTime(2026, 1, 5, 7, 3)), '05/01/2026 alle 07:03');
    expect(nomeProprio("REGGIO NELL'EMILIA"), "Reggio nell'Emilia");
    expect(nomeProprio("L'AQUILA"), "L'Aquila");
    expect(nomeProprio("SANT'ANGELO DI BROLO"), "Sant'Angelo di Brolo");
  });

  group('ricerca comuni', () {
    final elenco = ElencoComuni([
      impianto(1, [], comune: 'ROMAGNANO SESIA', provincia: 'NO', lat: 45.6),
      impianto(2, [], comune: 'ROMAGNANO SESIA', provincia: 'NO', lat: 45.6),
      impianto(3, []),
      impianto(4, [], comune: 'FORLÌ', provincia: 'FC'),
      impianto(5, [], comune: "SANT'ANGELO ROMANO"),
    ]);
    test('nome esatto prima, poi inizio, poi parole interne', () {
      expect(elenco.cerca('roma').map((c) => c.nome), [
        'Roma',
        'Romagnano Sesia',
        "Sant'Angelo Romano",
      ]);
    });
    test('ignora accenti, apostrofi e maiuscole', () {
      expect(elenco.cerca('FORLI').single.nome, 'Forlì');
      expect(elenco.cerca('sant angelo').single.provincia, 'RM');
      expect(elenco.cerca('  '), isEmpty);
      expect(elenco.cerca('xyz'), isEmpty);
    });
    test('un impianto con coordinate sbagliate non sposta il comune', () {
      final c = ElencoComuni([
        impianto(1, [], lat: 41.9),
        impianto(2, [], lat: 41.91),
        impianto(3, [], lat: 37),
      ]).cerca('roma').single;
      expect(c.lat, 41.9);
    });
  });

  group('raggruppamento', () {
    final elenco = [for (var i = 0; i < 100; i++) impianto(i, [], km: i * 0.5)];
    test('da lontano unisce senza perdere distributori', () {
      final g = raggruppa(elenco, 6);
      expect(g.length, lessThan(5));
      expect(
        g.expand((x) => x.distributori).map((d) => d.id).toSet().length,
        100,
      );
    });
    test('da vicino ognuno è separato e al suo posto', () {
      final g = raggruppa(elenco, zoomSenzaGruppi);
      expect(g.length, 100);
      expect(g.first.lat, elenco.first.lat);
    });
    test('con i dati veri nessun segnaposto si sovrappone', () {
      final veri = leggiDati(
        gzip.decode(File('assets/dati_iniziali.bin').readAsBytesSync()),
      ).distributori;
      for (final livello in [5.0, 8.5, 11.0, 13.5, 16.0]) {
        final tempo = Stopwatch()..start();
        final g = raggruppa(veri, livello);
        tempo.stop();
        expect(tempo.elapsedMilliseconds, lessThan(1500));
        expect(g.fold(0, (s, x) => s + x.distributori.length), veri.length);
        final (larghezza, altezza) = ingombro(livello);
        final mondo = 256 * math.pow(2, livello);
        final punti = [
          for (final x in g)
            (
              (x.lon + 180) / 360 * mondo,
              (0.5 -
                      math.log(math.tan(math.pi / 4 + x.lat * math.pi / 360)) /
                          (2 * math.pi)) *
                  mondo,
            ),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        var sovrapposti = 0;
        for (var i = 0; i < punti.length; i++) {
          for (
            var j = i + 1;
            j < punti.length && punti[j].$1 - punti[i].$1 < larghezza - 0.1;
            j++
          ) {
            if ((punti[j].$2 - punti[i].$2).abs() < altezza - 0.1) {
              sovrapposti++;
            }
          }
        }
        expect(sovrapposti, 0, reason: 'livello $livello');
      }
    });
    test('i gruppi cambiano solo ogni mezzo livello', () {
      expect(livelloGruppi(9.2), 9.0);
      expect(livelloGruppi(9.7), 9.5);
      expect(livelloGruppi(18), zoomSenzaGruppi);
    });
    test('il riquadro intorno a un punto ha la misura dello schermo', () {
      final r = Riquadro.intorno(44, 11, 8, 256, 256);
      expect(r.est - r.ovest, closeTo(360 / 256, 1e-9));
      expect(r.contiene(44, 11), isTrue);
      // In gradi di latitudine l'Italia è "schiacciata" del coseno.
      expect(
        r.nord - r.sud,
        closeTo(360 / 256 * math.cos(44 * math.pi / 180), 0.01),
      );
    });
    test('il riquadro esclude ciò che è fuori dalla mappa', () {
      const r = Riquadro(44, 6, 48, 19);
      expect(r.contiene(45, 9), isTrue);
      expect(r.contiene(43.9, 9), isFalse);
      expect(r.allargato(0.15).contiene(43.9, 9), isTrue);
    });
  });
}
