import 'dart:convert';

import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/segnalazioni_firebase.dart';
import 'package:app_benzina/domain/segnalazioni.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Preferenze p;
  late List<http.Request> richieste;
  late DateTime ora;
  late int statoRinnovo;
  Object righe = <Object>[];
  Object scadute = <Object>[];
  late int statoCommit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    p = await Preferenze.apri();
    richieste = [];
    ora = DateTime(2026, 12, 24, 9);
    statoRinnovo = 200;
    statoCommit = 200;
    scadute = <Object>[];
    righe = [
      {'readTime': 'x'},
    ];
  });

  SegnalazioniFirebase archivio() => SegnalazioniFirebase(
    p,
    progetto: 'prova',
    chiave: 'k',
    adesso: () => ora,
    client: MockClient((r) async {
      richieste.add(r);
      final via = r.url.path;
      if (via.endsWith('signUp')) {
        return http.Response(
          jsonEncode({
            'idToken': 'g1',
            'refreshToken': 'r1',
            'localId': 'nuovo',
            'expiresIn': '3600',
          }),
          200,
        );
      }
      if (via.endsWith('/token')) {
        return http.Response(
          jsonEncode({
            'id_token': 'g2',
            'refresh_token': 'r2',
            'user_id': 'nuovo',
            'expires_in': '3600',
          }),
          statoRinnovo,
        );
      }
      return http.Response(
        jsonEncode(
          !via.endsWith('runQuery')
              ? <String, Object>{}
              : r.body.contains('LESS_THAN')
              ? scadute
              : righe,
        ),
        via.endsWith('commit') ? statoCommit : 200,
      );
    }),
  );

  int quante(String fine) =>
      richieste.where((r) => r.url.path.endsWith(fine)).length;

  test('legge, ignorando righe vuote e tipi sconosciuti', () async {
    Object riga(String chi, String problema) => {
      'document': {
        'fields': {
          'autore': {'stringValue': chi},
          'problema': {'stringValue': problema},
          'distributore': {'integerValue': '7'},
          'quando': {'timestampValue': '2026-12-24T08:00:00.123456Z'},
        },
      },
    };
    righe = [riga('a', 'chiusa'), riga('b', 'aPosto'), riga('c', 'futuro')];
    final l = await archivio().leggi(7);
    expect(
      [for (final s in l) (s.autore, s.problema)],
      [('a', Problema.chiusa), ('b', null)],
    );
    expect(l.first.quando.toUtc().hour, 8);
    righe = [
      {'readTime': 'x'},
    ];
    expect(await archivio().leggi(7), isEmpty);
  });

  test('scrive sul proprio documento, con l\'ora del server', () async {
    final a = archivio();
    await a.scrivi(7, Problema.prezzo);
    final r = richieste.last;
    expect(r.headers['Authorization'], 'Bearer g1');
    final w = (jsonDecode(r.body)['writes'] as List).single as Map;
    expect(w['update']['name'], endsWith('/segnalazioni/7_nuovo'));
    expect(w['update']['fields']['problema']['stringValue'], 'prezzo');
    expect(w['update']['fields'], isNot(contains('quando')));
    expect(w['updateTransforms'], hasLength(1));
    // La chiave non finisce negli indirizzi.
    expect(richieste.every((r) => !r.url.hasQuery), isTrue);
    await a.annulla(7);
    expect(richieste.last.body, contains('"delete"'));
  });

  test('entra una volta sola, poi rinnova lo stesso codice', () async {
    final a = archivio();
    await Future.wait([a.leggi(1), a.leggi(2)]);
    await a.leggi(3);
    expect(quante('signUp'), 1);
    ora = ora.add(const Duration(hours: 2));
    await a.leggi(1);
    expect((quante('signUp'), quante('/token')), (1, 1));
    // Riaprendo l'app non nasce una seconda persona.
    await archivio().leggi(1);
    expect((quante('signUp'), quante('/token')), (1, 2));
  });

  test(
    'una volta a settimana cancella le segnalazioni oltre i 335 giorni',
    () async {
      scadute = [
        {
          'document': {
            'name': 'x/segnalazioni/7_a',
            'fields': <String, Object>{},
          },
        },
        {
          'document': {
            'name': 'x/segnalazioni/8_b',
            'fields': <String, Object>{},
          },
        },
      ];
      final a = archivio();
      await a.leggi(1);
      await pumpEventQueue();
      final domanda = richieste.singleWhere(
        (r) => r.body.contains('LESS_THAN'),
      );
      expect(
        domanda.body,
        contains(
          ora.subtract(const Duration(days: 335)).toUtc().toIso8601String(),
        ),
      );
      expect(jsonDecode(richieste.last.body)['writes'], [
        {'delete': 'x/segnalazioni/7_a'},
        {'delete': 'x/segnalazioni/8_b'},
      ]);
      await a.leggi(2);
      await pumpEventQueue();
      expect(quante('commit'), 1);
      // Se il server rifiuta, la lettura funziona lo stesso.
      ora = ora.add(const Duration(days: 8));
      statoCommit = 403;
      expect(await a.leggi(3), isEmpty);
      await pumpEventQueue();
      expect(quante('commit'), 2);
    },
  );

  test('codice scaduto: nuovo accesso; servizio giù: errore', () async {
    p.rinnovoAnonimo = 'vecchio';
    statoRinnovo = 503;
    await expectLater(archivio().leggi(1), throwsA(isA<ErroreServizio>()));
    expect(quante('signUp'), 0);
    statoRinnovo = 400;
    await archivio().leggi(1);
    expect(quante('signUp'), 1);
  });
}
