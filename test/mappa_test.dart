import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app_benzina/data/archivio_dati.dart';
import 'package:app_benzina/data/lettore_dati.dart';
import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_posizione.dart';
import 'package:app_benzina/data/servizio_pubblicita.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:app_benzina/domain/veicolo.dart';
import 'package:app_benzina/main.dart';
import 'package:app_benzina/ui/distributore/pannello_distributore.dart';
import 'package:app_benzina/ui/impostazioni/impostazioni_view_model.dart';
import 'package:app_benzina/ui/mappa/mappa_view_model.dart';
import 'package:app_benzina/ui/mappa/vista_mappa.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mappa_finta.dart';

/// Cartella in cui salvare le immagini delle schermate, per guardarle:
/// flutter test test/mappa_test.dart --dart-define=SCHERMATE=cartella
const cartellaSchermate = String.fromEnvironment('SCHERMATE');

class _Archivio implements ArchivioDati {
  _Archivio(this.dati);
  final DatiCarburanti dati;
  @override
  Future<DatiCarburanti> caricaLocali() async => dati;
  @override
  Future<DatiCarburanti?> aggiorna() async => null;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Posizione extends ServizioPosizione {
  _Posizione(this.esito, [this.punto]);
  final EsitoPosizione esito;
  final Punto? punto;
  @override
  Future<(EsitoPosizione, Punto?)> trova() async => (esito, punto);
}

class _SenzaPubblicita extends ServizioPubblicita {
  @override
  Future<void> avvia() async {}
}

const bologna = (lat: 44.4949, lon: 11.3426);

void main() {
  // Dati veri: quelli inclusi nell'app.
  final dati = leggiDati(
    gzip.decode(File('assets/dati_iniziali.bin').readAsBytesSync()),
  );
  late MappaFinta mappa;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (cartellaSchermate.isEmpty) return;
    WidgetsApp.debugAllowBannerOverride = false;
    final radice =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    Future<ByteData> leggi(String f) async =>
        ByteData.sublistView(File('$radice/$f').readAsBytesSync());
    final barlow = FontLoader('Barlow Semi Condensed');
    for (final peso in ['Medium', 'Bold', 'ExtraBold']) {
      final f = File('assets/caratteri/BarlowSemiCondensed-$peso.ttf');
      barlow.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await barlow.load();
    await (FontLoader('Roboto')
          ..addFont(leggi('roboto-regular.ttf'))
          ..addFont(leggi('roboto-medium.ttf'))
          ..addFont(leggi('roboto-bold.ttf'))
          ..addFont(leggi('roboto-black.ttf')))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(leggi('materialicons-regular.otf'))).load();
  });

  setUp(() {
    mappa = MappaFinta();
  });

  Future<void> attendi(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<MappaViewModel> avvia(
    WidgetTester t,
    ServizioPosizione posizione, {
    Map<String, Object> salvate = const {},
    Veicolo? veicolo,
  }) async {
    t.view.physicalSize = const Size(1080, 2100);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues(salvate);
    final p = await Preferenze.apri();
    p.veicolo = veicolo;
    final vm = MappaViewModel(
      archivio: _Archivio(dati),
      preferenze: p,
      servizioPosizione: posizione,
      adesso: () => DateTime(2026, 12, 24, 9),
    );
    await t.pumpWidget(
      RepaintBoundary(
        child: AppBenzina(
          mappa: vm,
          impostazioni: ImpostazioniViewModel(p),
          pubblicita: _SenzaPubblicita(),
          costruisciMappa: mappa.costruisci,
        ),
      ),
    );
    await attendi(t);
    return vm;
  }

  void ridisegna(RenderObject r) {
    r.markNeedsPaint();
    r.visitChildren(ridisegna);
  }

  Future<void> scatta(WidgetTester t, String nome) async {
    if (cartellaSchermate.isEmpty) return;
    // Nei test le ombre sono bordi neri: qui servono quelle vere.
    debugDisableShadows = false;
    ridisegna(t.renderObject(find.byType(RepaintBoundary).first));
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump();
    await t.runAsync(() async {
      final r = t.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      final immagine = await r.toImage(pixelRatio: 1.4);
      final byte = await immagine.toByteData(format: ui.ImageByteFormat.png);
      File('$cartellaSchermate/$nome.png')
          .writeAsBytesSync(byte!.buffer.asUint8List());
    });
    debugDisableShadows = true;
  }

  testWidgets('si apre sulla mia posizione con i prezzi', (t) async {
    await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
    expect(mappa.camera.value.lat, bologna.lat);
    expect(mappa.segnaposto.where((s) => s.chiave.startsWith('d')), isNotEmpty);
    await scatta(t, 'a-posizione');
  });

  testWidgets('senza permesso mostra l\'Italia e propone la ricerca', (
    t,
  ) async {
    await avvia(t, _Posizione(EsitoPosizione.negata));
    expect(find.text('Cerca città'), findsOneWidget);
    expect(mappa.segnaposto.length, inInclusiveRange(5, 80));
    expect(mappa.segnaposto.every((s) => s.chiave.startsWith('g')), isTrue);
    await scatta(t, 'b-italia');

    await t.tap(find.text('Cerca città'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'bologna');
    await t.pump();
    await t.tap(find.text('Bologna (BO)'));
    await t.pumpAndSettle();
    await attendi(t);
    expect(mappa.camera.value.lat, closeTo(bologna.lat, 0.05));
    expect(find.text('Cerca città'), findsNothing);
  });

  testWidgets('tocco: si apre il pannello, indietro lo chiude', (t) async {
    final vm = await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, bologna),
      veicolo: const Veicolo(nome: 'Panda', capacita: 37),
    );
    final centro = t.getCenter(find.byType(MaterialApp));
    final vicini = mappa.segnaposto
        .where((s) => s.chiave.startsWith('d'))
        .toList();
    final scelto = vicini.reduce((a, b) {
      double d(Segnaposto m) =>
          (t.getCenter(find.byKey(ValueKey(m.chiave))) - centro).distance;
      return d(a) < d(b) ? a : b;
    });
    scelto.onTocco();
    await attendi(t);
    expect('d${vm.selezionato!.id}', scelto.chiave);
    expect(find.byType(PannelloDistributore), findsOneWidget);
    expect(find.text('Indicazioni').hitTestable(), findsOneWidget);
    expect(
      (mappa.camera.value.lat, mappa.camera.value.lon),
      (scelto.lat, scelto.lon),
    );
    await scatta(t, 'c-pannello');

    await t.binding.handlePopRoute();
    await attendi(t);
    expect(find.byType(PannelloDistributore), findsNothing);
  });

  testWidgets(
    'cambiare carburante cambia i segnaposto; gruppo toccato avvicina',
    (t) async {
      await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
      final benzina = mappa.segnaposto.length;
      await t.tap(find.text('GPL'));
      await attendi(t);
      expect(mappa.segnaposto.length, isNot(benzina));
      await scatta(t, 'd-gpl');
      await t.tap(find.text('Benzina'));
      await attendi(t);
      final zoom = mappa.camera.value.zoom;
      mappa.segnaposto.firstWhere((s) => s.chiave.startsWith('g')).onTocco();
      await attendi(t);
      expect(mappa.camera.value.zoom, greaterThan(zoom));
      await scatta(t, 'e-vicino');
    },
  );

  testWidgets('tema scuro', (t) async {
    await avvia(
      t,
      _Posizione(EsitoPosizione.spenta),
      salvate: {'tema': 'scuro'},
    );
    expect(find.text('Attiva'), findsOneWidget);
    expect(mappa.richiesta.scura, isTrue);
    await scatta(t, 'f-scuro');
  });

  test('gli stili della mappa sono in italiano e senza negozi', () {
    for (final nome in ['chiara', 'scura']) {
      final testo = File('assets/mappa_$nome.json').readAsStringSync();
      final livelli = (jsonDecode(testo) as Map)['layers'] as List;
      expect(livelli.length, greaterThan(30));
      expect(testo, contains('name:it'));
      expect(testo, isNot(contains('name_en')));
      expect(
        livelli.where((l) => (l['id'] as String).startsWith('poi_')),
        isEmpty,
      );
    }
  });
}
