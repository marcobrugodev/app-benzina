import 'dart:async';
import 'dart:convert';

import 'package:app_benzina/data/archivio_storico.dart';
import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_widget.dart';
import 'package:app_benzina/domain/confronto.dart';
import 'package:app_benzina/domain/elenco.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:app_benzina/domain/storico.dart';
import 'package:app_benzina/ui/distributore/andamento.dart';
import 'package:app_benzina/ui/distributore/pannello_distributore.dart';
import 'package:app_benzina/ui/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aiuti.dart';

String pezzo(List<int> cambi, {List<List<int>>? giorni, String id = '501'}) =>
    jsonEncode({
      'formato': 1,
      'data': '2026-12-24',
      'giorni':
          giorni ??
          [
            [100, 110],
            [120, 121],
          ],
      'impianti': {
        id: [
          ['Benzina', 1, cambi, 5],
          ['Gasolio', 0, cambi, null],
        ],
      },
    });

void main() {
  DateTime g(int n) => DateTime.utc(1970, 1, 1 + n);

  test('tratti: buchi, cambi e carburante sospeso', () {
    final s = leggiStorico(
      pezzo([90, 1700, 103, 1750, 105, 0, 107, 1800, 120, 1900]),
      501,
    ).di('Benzina', self: true)!;
    expect(s.tratti, [
      [
        (giorno: g(100), millesimi: 1700),
        (giorno: g(103), millesimi: 1750),
        (giorno: g(104), millesimi: 1750),
      ],
      [(giorno: g(107), millesimi: 1800), (giorno: g(110), millesimi: 1800)],
      [(giorno: g(120), millesimi: 1900), (giorno: g(121), millesimi: 1900)],
    ]);
    expect(s.prezzo(g(102)), 1700);
    expect(s.prezzo(g(106)), isNull);
    expect(s.prezzo(g(115)), isNull);
    expect(s.prezzo(g(121)), 1900);
  });

  test('distributore assente o contenuto rotto', () {
    expect(leggiStorico(pezzo([100, 1700]), 1).serie, isEmpty);
    for (final t in ['', '{}', '{"formato":1}', '[1]']) {
      expect(() => leggiStorico(t, 1), throwsFormatException);
    }
  });

  test('si scarica il pezzo giusto, una volta sola', () async {
    final chieste = <String>[];
    final a = ArchivioStorico(
      Uri.parse('https://esempio.it/dati/'),
      client: MockClient((r) async {
        chieste.add(r.url.path);
        return http.Response(pezzo([100, 1700]), 200);
      }),
    );
    await a.leggi(501);
    expect((await a.leggi(501)).serie, hasLength(2));
    expect(chieste, ['/dati/storico/1.json']);
    final guasto = ArchivioStorico(
      Uri.parse('https://esempio.it/'),
      client: MockClient((_) async => http.Response('', 404)),
    );
    expect(guasto.leggi(1), throwsA(isA<http.ClientException>()));
  });

  test('filtro dei prezzi recenti', () {
    Distributore d(int id, DateTime quando) =>
        impianto(id, [prezzo(1800, quando: quando)]);
    final dati = DatiCarburanti(
      data: DateTime(2026, 12, 24),
      distributori: [
        d(1, DateTime(2026, 12, 24, 7)),
        d(2, DateTime(2026, 12, 22)),
        d(3, DateTime(2026, 12, 21, 23, 59)),
      ],
    );
    final voci = creaElenco(
      dati: dati,
      confronto: Confronto(
        distributori: dati.distributori,
        gruppo: Gruppi.benzina,
        adesso: adesso,
      ),
      centro: (lat: 41.9, lon: 12.5),
      raggioKm: 10,
      ordine: OrdineElenco.distanza,
      soloRecenti: true,
    );
    expect({for (final v in voci) v.distributore.id}, {1, 2});
  });

  group('grafico nel pannello', () {
    final d = impianto(501, [
      prezzo(1800),
      prezzo(1900, self: false),
      prezzo(1700, gruppo: Gruppi.diesel, nome: 'Gasolio', self: false),
    ]);

    Future<void> apri(WidgetTester t, LeggiStorico leggi) => t.pumpWidget(
      MaterialApp(
        theme: creaTema(Brightness.dark),
        home: Scaffold(
          body: PannelloDistributore(
            distributore: d,
            gruppo: Gruppi.benzina,
            risultato: null,
            adesso: adesso,
            veicolo: null,
            distanza: null,
            preferito: false,
            onPreferito: () {},
            onNaviga: () {},
            onChiudi: () {},
            onVeicolo: () {},
            storico: leggi,
          ),
        ),
      ),
    );

    testWidgets('si apre, cambia carburante e si richiude', (t) async {
      await apri(
        t,
        (id) async => leggiStorico(pezzo([100, 1700, 103, 1850]), id),
      );
      expect(find.byType(AndamentoPrezzo), findsNothing);
      await t.tap(find.text('Benzina'));
      await t.pumpAndSettle();
      expect(find.textContaining('Self · tocca'), findsOneWidget);
      expect(find.textContaining('giorni senza dati'), findsOneWidget);
      // Toccando il lato sinistro si legge il primo giorno.
      final grafico = find.descendant(
        of: find.byType(AndamentoPrezzo),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter != null,
        ),
      );
      await t.tapAt(t.getTopLeft(grafico) + const Offset(4, 60));
      await t.pump();
      expect(find.text('Self · 11 apr: 1,700'), findsOneWidget);

      // Uno alla volta: il diesel qui è solo servito.
      await t.tap(find.text('Gasolio'));
      await t.pumpAndSettle();
      expect(find.byType(AndamentoPrezzo), findsOneWidget);
      expect(find.textContaining('Servito · tocca'), findsOneWidget);
      // Il grafico si porta da solo tutto in vista, sopra il tasto.
      expect(
        t.getBottomLeft(find.byType(AndamentoPrezzo)).dy,
        lessThanOrEqualTo(t.getTopLeft(find.text('Indicazioni')).dy),
      );
      await t.tap(find.text('Gasolio'));
      await t.pumpAndSettle();
      expect(find.byType(AndamentoPrezzo), findsNothing);
    });

    testWidgets('senza rete si riprova; prezzo fisso o nuovo', (t) async {
      var esito = '';
      await apri(t, (id) async {
        if (esito.isEmpty) throw TimeoutException('rete');
        return leggiStorico(esito, id);
      });
      await t.tap(find.text('Benzina'));
      await t.pumpAndSettle();
      expect(find.textContaining('serve internet'), findsOneWidget);
      esito = pezzo([100, 1700]);
      await t.tap(find.text('Riprova'));
      await t.pumpAndSettle();
      expect(find.textContaining('Self · tocca'), findsOneWidget);
      esito = pezzo(
        [121, 1700],
        giorni: [
          [121, 121],
        ],
      );
      await t.tap(find.text('Gasolio'));
      await t.pumpAndSettle();
      expect(find.textContaining('ancora uno storico'), findsOneWidget);
    });
  });

  testWidgets('widget: salva i preferiti e avvisa una volta sola', (t) async {
    SharedPreferences.setMockInitialValues({});
    var avvisi = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ServizioWidget.canale,
      (_) async => avvisi++,
    );
    final p = await Preferenze.apri();
    final s = ServizioWidget(p, Uri.parse('https://esempio.it/'), attivo: true);
    final buono = prezzo(1799, quando: DateTime(1970, 1, 1, 1, 30));
    Future<void> mostra() => s.mostra(
      gruppo: Gruppi.benzina,
      data: DateTime(2026, 12, 24),
      voci: [
        VoceElenco(
          impianto(7, [buono]),
          Risultato(prezzo: buono, esito: Esito.medio),
          null,
        ),
        VoceElenco(impianto(8, []), null, null),
        VoceElenco(
          impianto(9, []),
          Risultato(prezzo: prezzo(8888, anomalo: true), esito: Esito.anomalo),
          null,
        ),
      ],
    );
    await mostra();
    await mostra();
    expect(avvisi, 1);
    final sp = await SharedPreferences.getInstance();
    final m = jsonDecode(sp.getString('widget')!) as Map;
    expect(m['data'], '2026-12-24');
    expect(m['righe'], [
      {
        'id': 7,
        'nome': 'Q8',
        'via': 'Via Roma 7',
        'carburante': 'Benzina',
        'self': true,
        'prezzo': 1799,
        'comunicato': 90,
      },
    ]);
  });
}
