import 'package:app_benzina/data/controllo_versione.dart';
import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/ui/aggiornamento/aggiornamento_page.dart';
import 'package:app_benzina/ui/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Preferenze p;
  late http.Response Function() risposta;
  late List<http.Request> richieste;
  late DateTime ora;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    p = await Preferenze.apri();
    richieste = [];
    ora = DateTime(2026, 12, 26, 9);
  });

  http.Response minima(String campo) =>
      http.Response('{"fields":{"versioneMinima":$campo}}', 200);

  ControlloVersione controllo({int versione = 5}) => ControlloVersione(
    p,
    progetto: 'prova',
    chiave: 'k',
    versione: versione,
    adesso: () => ora,
    client: MockClient((r) async {
      richieste.add(r);
      return risposta();
    }),
  );

  test('blocca solo le versioni più vecchie della minima', () async {
    risposta = () => minima('{"integerValue":"5"}');
    for (final (versione, blocco) in [(4, true), (5, false), (6, false)]) {
      final c = controllo(versione: versione);
      await c.controlla();
      expect(c.daAggiornare, blocco, reason: 'versione $versione');
    }
    expect(richieste.first.url.path, endsWith('/documents/config/app'));
    expect(richieste.first.headers['X-Goog-Api-Key'], 'k');
    expect(richieste.first.headers.keys, isNot(contains('Authorization')));
  });

  test('accetta anche testo e decimali, ignora i valori illeggibili', () async {
    for (final (campo, blocco) in [
      ('{"stringValue":" 6 "}', true),
      ('{"doubleValue":6}', true),
      ('{"stringValue":"boh"}', false),
      ('{"nullValue":null}', false),
      ('{}', false),
    ]) {
      risposta = () => minima(campo);
      p.versioneMinima = 0;
      final c = controllo();
      await c.controlla();
      expect(c.daAggiornare, blocco, reason: campo);
    }
  });

  test('documento assente: nessun obbligo, anche se prima c\'era', () async {
    p.versioneMinima = 9;
    risposta = () => http.Response('{}', 404);
    final c = controllo();
    expect(c.daAggiornare, isTrue);
    await c.controlla();
    expect(c.daAggiornare, isFalse);
  });

  test('senza rete o con un errore vale l\'ultima risposta', () async {
    for (final prima in [0, 9]) {
      p.versioneMinima = prima;
      for (final r in <http.Response Function()>[
        () => throw http.ClientException('senza rete'),
        () => http.Response('{}', 403),
        () => http.Response('<html>', 200),
      ]) {
        risposta = r;
        final c = controllo();
        await c.controlla();
        expect(c.daAggiornare, prima == 9);
      }
    }
  });

  test('chiede una volta all\'ora, ma sempre se è bloccata', () async {
    risposta = () => minima('{"integerValue":"5"}');
    final c = controllo();
    await c.controlla();
    await c.controlla();
    expect(richieste, hasLength(1));
    ora = ora.add(const Duration(hours: 1));
    risposta = () => minima('{"integerValue":"6"}');
    await c.controlla();
    expect(richieste, hasLength(2));
    expect(c.daAggiornare, isTrue);
    risposta = () => minima('{"integerValue":"5"}');
    await c.controlla();
    expect(richieste, hasLength(3));
    expect(c.daAggiornare, isFalse);
  });

  testWidgets('copre tutto, apre lo store e si sblocca da sola', (t) async {
    risposta = () => minima('{"integerValue":"6"}');
    final c = controllo();
    var aperture = 0;
    var guasto = false;
    await t.pumpWidget(
      MaterialApp(
        theme: creaTema(Brightness.light),
        builder: (_, pagine) => AggiornamentoObbligatorio(
          controllo: c,
          apriStore: () async {
            aperture++;
            if (guasto) throw StateError('niente store');
          },
          child: pagine!,
        ),
        home: const Text('la mappa'),
      ),
    );
    expect(find.text('la mappa'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('la mappa'), findsNothing);
    expect(find.text('Aggiorna CarburAuto'), findsOneWidget);

    await t.tap(find.text('Aggiorna'));
    await t.pumpAndSettle();
    expect(aperture, 1);
    expect(find.textContaining('Non riesco'), findsNothing);
    guasto = true;
    await t.tap(find.text('Aggiorna'));
    await t.pumpAndSettle();
    expect(find.textContaining('Non riesco'), findsOneWidget);

    risposta = () => minima('{"integerValue":"5"}');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('la mappa'), findsOneWidget);
  });

  testWidgets('si legge anche con i caratteri grandi', (t) async {
    t.view.physicalSize = const Size(640, 1100);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: creaTema(Brightness.dark),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          child: AggiornamentoPage(apriStore: () async {}),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('Aggiorna'));
  });
}
