import 'dart:convert';
import 'dart:io';

import 'package:app_benzina/data/archivio_dati.dart';
import 'package:app_benzina/data/lettore_dati.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

List<int> dati({
  String data = '2026-12-23',
  int formato = 1,
  int millesimi = 1799,
}) => utf8.encode(
  jsonEncode({
    'formato': formato,
    'data': data,
    'carburanti': [
      ['Benzina', 'benzina', 'Benzina'],
      ['HVOlution', 'altri', 'HVO'],
    ],
    'impianti': [
      [
        7,
        'Q8',
        'NOME',
        'VIA À',
        'ROMA',
        'RM',
        41.9,
        12,
        1,
        [
          [0, 1, millesimi, 90],
          [1, 2, 8888, 0],
        ],
      ],
    ],
  }),
);

List<int> versione(List<int> d, {String data = '2026-12-23'}) => utf8.encode(
  jsonEncode({
    'formato': 1,
    'data': data,
    'sha256': sha256.convert(d).toString(),
  }),
);

void main() {
  group('lettura', () {
    test('campi, modalità e orario italiano', () {
      final d = leggiDati(dati());
      final i = d.distributori.single;
      expect(
        (i.id, i.indirizzo, i.lon, i.autostrada),
        (7, 'VIA À', 12.0, true),
      );
      expect(i.prezzi.first.self, isTrue);
      expect(i.prezzi.first.comunicato, DateTime(1970, 1, 1, 1, 30));
      expect((i.prezzi.last.self, i.prezzi.last.anomalo), (false, true));
      expect(d.altriGruppi, ['HVO']);
    });
    test('contenuti rotti danno sempre FormatException', () {
      for (final b in [
        <int>[],
        utf8.encode('<html>'),
        utf8.encode('[]'),
        utf8.encode('{"formato":1}'),
        dati(formato: 2),
        dati().sublist(0, 100),
      ]) {
        expect(() => leggiDati(b), throwsFormatException);
      }
    });
    test('copia iniziale inclusa nell\'app', () {
      final d = leggiDati(
        gzip.decode(File('assets/dati_iniziali.bin').readAsBytesSync()),
      );
      expect(d.distributori.length, greaterThan(15000));
      final gruppi = {
        for (final i in d.distributori)
          for (final p in i.prezzi) p.carburante.gruppo,
      };
      expect(gruppi, containsAll(Gruppi.principali));
    });
  });

  group('archivio', () {
    late Directory cartella;
    setUp(() => cartella = Directory.systemTemp.createTempSync('benzina'));
    tearDown(() => cartella.deleteSync(recursive: true));

    ArchivioDati archivio(MockClientHandler risposta, {Uri? indirizzo}) =>
        ArchivioDati(
          cartella: cartella,
          copiaIniziale: () async => gzip.encode(dati()),
          indirizzo: indirizzo ?? Uri.parse('https://esempio.test/dati/'),
          client: MockClient(risposta),
        );

    test(
      'scarica solo se ci sono dati nuovi, poi li ritrova senza rete',
      () async {
        final nuovi = dati(data: '2026-12-24', millesimi: 1750);
        final richieste = <String>[];
        Future<http.Response> server(http.Request r) async {
          richieste.add(r.url.path);
          return http.Response.bytes(
            r.url.path.endsWith('versione.json')
                ? versione(nuovi, data: '2026-12-24')
                : nuovi,
            200,
          );
        }

        final a = archivio(server);
        expect((await a.caricaLocali()).data, DateTime(2026, 12, 23));
        expect((await a.aggiorna())!.data, DateTime(2026, 12, 24));
        expect(await a.aggiorna(), isNull);
        expect(richieste, [
          '/dati/versione.json',
          '/dati/dati.json',
          '/dati/versione.json',
        ]);

        final senzaRete = archivio(
          (_) async => throw const SocketException('assente'),
        );
        expect((await senzaRete.caricaLocali()).data, DateTime(2026, 12, 24));
        await expectLater(
          senzaRete.aggiorna(),
          throwsA(isA<SocketException>()),
        );
      },
    );

    test('scaricamento incompleto: restano i dati precedenti', () async {
      final nuovi = dati(data: '2026-12-24');
      final a = archivio(
        (r) async => http.Response.bytes(
          r.url.path.endsWith('versione.json')
              ? versione(nuovi, data: '2026-12-24')
              : dati(data: '2026-12-25'),
          200,
        ),
      );
      await a.caricaLocali();
      await expectLater(a.aggiorna(), throwsFormatException);
      expect((await a.caricaLocali()).data, DateTime(2026, 12, 23));
    });

    test('dati online più vecchi: ignorati', () async {
      final a = archivio(
        (r) async =>
            http.Response.bytes(versione([1], data: '2026-12-01'), 200),
      );
      await a.caricaLocali();
      expect(await a.aggiorna(), isNull);
    });

    test('errore del server: eccezione', () async {
      final a = archivio((_) async => http.Response('no', 503));
      await a.caricaLocali();
      await expectLater(a.aggiorna(), throwsA(isA<HttpException>()));
    });

    test('file salvato rovinato: usa la copia iniziale', () async {
      File('${cartella.path}/dati.json').writeAsStringSync('{rotto');
      final a = archivio((_) async => http.Response('', 500));
      expect((await a.caricaLocali()).data, DateTime(2026, 12, 23));
    });
  });
}
