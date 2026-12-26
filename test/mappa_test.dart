import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app_benzina/data/archivio_dati.dart';
import 'package:app_benzina/domain/segnalazioni.dart';
import 'package:app_benzina/data/archivio_segnalazioni.dart';
import 'package:app_benzina/data/lettore_dati.dart';
import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_posizione.dart';
import 'package:app_benzina/data/servizio_pubblicita.dart';
import 'package:app_benzina/data/servizio_recensione.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:app_benzina/domain/comuni.dart';
import 'package:app_benzina/domain/confronto.dart';
import 'package:app_benzina/domain/formati.dart';
import 'package:app_benzina/ui/elenco/elenco_distributori.dart';
import 'package:app_benzina/domain/veicolo.dart';
import 'package:app_benzina/main.dart';
import 'package:app_benzina/ui/distributore/pannello_distributore.dart';
import 'package:app_benzina/ui/impostazioni/impostazioni_page.dart';
import 'package:app_benzina/ui/impostazioni/impostazioni_view_model.dart';
import 'package:app_benzina/ui/mappa/mappa_view_model.dart';
import 'package:app_benzina/ui/mappa/segnaposto.dart';
import 'package:app_benzina/ui/mappa/vista_mappa.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mappa_finta.dart';
import 'segnalazioni_test.dart' show ArchivioFinto;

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
  Punto? nota;
  Completer<void>? attesa;
  @override
  Future<Punto?> ultima() async => nota;
  @override
  Future<(EsitoPosizione, Punto?)> trova({bool precisa = false}) async {
    await attesa?.future;
    return (esito, punto);
  }
}

class _SenzaPubblicita extends ServizioPubblicita {
  @override
  Future<void> avvia() async {}
}

class _ScelteNonPronte extends ServizioPubblicita {
  @override
  bool get sceltePrivacyDisponibili => true;
  @override
  Future<bool> mostraSceltePrivacy() async => false;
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
    // Sempre il carattere vero: quello dei test è molto più largo.
    final barlow = FontLoader('Barlow Semi Condensed');
    for (final peso in ['Medium', 'Bold', 'ExtraBold']) {
      final f = File('assets/caratteri/BarlowSemiCondensed-$peso.ttf');
      barlow.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await barlow.load();
    if (cartellaSchermate.isEmpty) return;
    WidgetsApp.debugAllowBannerOverride = false;
    final radice =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    Future<ByteData> leggi(String f) async =>
        ByteData.sublistView(File('$radice/$f').readAsBytesSync());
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
    ServizioRecensione Function(Preferenze)? recensione,
    ArchivioSegnalazioni? segnalazioni,
    Widget Function(RichiestaMappa)? costruisci,
  }) async {
    t.view.physicalSize = const Size(1080, 2100);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues(salvate);
    final p = await Preferenze.apri();
    p.veicoli = [?veicolo];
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
          recensione: recensione?.call(p),
          segnalazioni: segnalazioni,
          costruisciMappa: costruisci ?? mappa.costruisci,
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

  testWidgets('avvio: prima l\'ultima posizione nota, poi quella vera', (
    t,
  ) async {
    const modena = (lat: 44.6471, lon: 10.9252);
    final p = _Posizione(EsitoPosizione.trovata, bologna)
      ..nota = modena
      ..attesa = Completer();
    await avvia(t, p);
    expect(mappa.camera.value.lon, closeTo(modena.lon, 0.001));
    p.attesa!.complete();
    await attendi(t);
    expect(mappa.camera.value.lon, closeTo(bologna.lon, 0.001));
  });

  testWidgets('avvio: la mappa lenta a crearsi non fa perdere la posizione', (
    t,
  ) async {
    // MapLibre comunica dov'è mentre si crea, prima di essere pronta.
    late RichiestaMappa r;
    await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, bologna)..nota = bologna,
      costruisci: (richiesta) {
        mappa.richiesta = r = richiesta;
        return const SizedBox();
      },
    );
    r.onMovimento((lat: 42, lon: 12.5, zoom: 5));
    r.onPronta(mappa);
    await attendi(t);
    expect(mappa.camera.value.lat, bologna.lat);
  });

  testWidgets('indirizzo cercato: spillo e distributori in vista', (t) async {
    final vm = await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
    bool spillo() => mappa.segnaposto.any((s) => s.chiave == 'luogo');
    vm.scegliLuogo(const Luogo('Via Prova 1, Bologna', 44.5, 11.35));
    await attendi(t);
    expect(spillo(), isTrue);
    // Di una città non si segna il centro.
    vm.scegliLuogo(vm.comuni!.cerca('bologna').first);
    await attendi(t);
    expect(spillo(), isFalse);
  });

  testWidgets('senza permesso mostra l\'Italia e propone la ricerca', (
    t,
  ) async {
    await avvia(t, _Posizione(EsitoPosizione.negata));
    expect(find.text('Cerca'), findsOneWidget);
    expect(mappa.segnaposto.length, inInclusiveRange(5, 80));
    expect(mappa.segnaposto.every((s) => s.chiave.startsWith('g')), isTrue);
    await scatta(t, 'b-italia');

    await t.tap(find.text('Cerca'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'bologna');
    await t.pump();
    await t.tap(find.text('Bologna (BO)'));
    await t.pumpAndSettle();
    await attendi(t);
    expect(mappa.camera.value.lat, closeTo(bologna.lat, 0.05));
    expect(find.text('Cerca'), findsNothing);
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

  testWidgets('preferiti: stellina, filtro e salvataggio', (t) async {
    final vm = await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
    // Uno finito dentro un gruppo: da preferito deve uscirne.
    final prima = mappa.segnaposto.map((s) => s.chiave).toSet();
    final d = vm.confronto!.distributori.firstWhere(
      (d) =>
          distanzaKm(d.lat, d.lon, bologna.lat, bologna.lon) < 1.5 &&
          !prima.contains('d${d.id}'),
    );
    vm.cambiaPreferito(d);
    await attendi(t);
    final s = mappa.segnaposto.singleWhere((s) => s.chiave == 'd${d.id}');
    expect(s.icona.nome, endsWith('true'));
    expect((await Preferenze.apri()).preferiti, {d.id});
    await scatta(t, 'g-preferito');

    await t.tap(find.text('Preferiti'));
    await attendi(t);
    expect(mappa.segnaposto.map((s) => s.chiave), ['d${d.id}']);
    vm.cambiaPreferito(d);
    await attendi(t);
    expect(mappa.segnaposto, isEmpty);
    expect(find.textContaining('Non hai ancora preferiti'), findsOneWidget);
    await t.tap(find.text('Mostra tutti'));
    await attendi(t);
    expect(mappa.segnaposto.length, greaterThan(5));
  });

  testWidgets('filtro preferiti: se non ce ne sono qui, va al più vicino', (
    t,
  ) async {
    final vm = await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
    final lontano = vm.confronto!.distributori.firstWhere(
      (d) => d.comune.toUpperCase() == 'NAPOLI',
    );
    vm.cambiaPreferito(lontano);
    await t.tap(find.text('Preferiti'));
    await attendi(t);
    expect(mappa.camera.value.lat, lontano.lat);
  });

  testWidgets('elenco: ordine, pannello, mappa e tasto indietro', (t) async {
    final vm = await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, bologna),
      veicolo: const Veicolo(nome: 'Panda', capacita: 37),
    );
    await t.tap(find.text('Elenco'));
    await attendi(t);
    expect(find.textContaining('vicino a te'), findsOneWidget);
    await scatta(t, 'h-elenco');
    expect(find.byTooltip('Aggiungi ai preferiti'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Preferito')), findsNothing);
    expect(find.text('self'), findsNothing);
    await t.tap(find.text('Meno cari'));
    await attendi(t);
    final voci = vm.elenco();
    final prezzi = [
      for (final v in voci)
        if (v.risultato!.prezzo.valido(vm.adesso()))
          v.risultato!.prezzo.millesimi,
    ];
    expect(prezzi, [...prezzi]..sort());
    await scatta(t, 'i-meno-cari');

    final primo = voci.first.distributore;
    await t.tap(
      find.text(testoPrezzo(voci.first.risultato!.prezzo.millesimi)).first,
    );
    await attendi(t);
    expect(vm.selezionato!.id, primo.id);
    await scatta(t, 'l-elenco-pannello');
    // La stella si mette dal pannello; nell'elenco poi si vede soltanto.
    await t.tap(find.byTooltip('Aggiungi ai preferiti'));
    await attendi(t);
    await t.binding.handlePopRoute();
    await attendi(t);
    expect(find.byType(PannelloDistributore), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Preferito')), findsOneWidget);
    expect(find.byTooltip('Togli dai preferiti'), findsNothing);
    await scatta(t, 'l-elenco-preferito');
    expect(find.byType(ElencoDistributori), findsOneWidget);

    vm.seleziona(primo);
    await attendi(t);
    await t.tap(find.byTooltip('Vedi sulla mappa'));
    await attendi(t);
    expect(find.byType(ElencoDistributori), findsNothing);
    expect(mappa.camera.value.lat, primo.lat);

    vm.seleziona(null);
    await t.pump();
    await attendi(t);
    await t.tap(find.text('Elenco'));
    await attendi(t);
    await t.binding.handlePopRoute();
    await attendi(t);
    expect(find.byType(ElencoDistributori), findsNothing);
  });

  testWidgets('elenco senza posizione: spiega cosa fare, poi usa la città', (
    t,
  ) async {
    final vm = await avvia(t, _Posizione(EsitoPosizione.negata));
    await t.tap(find.text('Elenco'));
    await attendi(t);
    expect(find.text('Usa la mia posizione'), findsOneWidget);
    await scatta(t, 'm-elenco-vuoto');
    vm.scegliLuogo(vm.comuni!.cerca('bologna').first);
    await attendi(t);
    expect(find.textContaining('vicino a Bologna'), findsOneWidget);
  });

  for (final scala in [1.5, 2.0]) {
    testWidgets('telefono piccolo e testo a $scala: niente fuori posto', (
      t,
    ) async {
      final vm = await avvia(
        t,
        _Posizione(EsitoPosizione.trovata, bologna),
        veicolo: const Veicolo(nome: 'Panda', capacita: 37),
      );
      t.view.physicalSize = const Size(720, 1280);
      t.view.devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = scala;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await attendi(t);
      expect(t.takeException(), isNull);
      await scatta(t, 'n-mappa-$scala');
      expect(find.text('Preferiti').hitTestable(), findsOneWidget);
      await t.tap(find.text('Elenco'));
      await attendi(t);
      expect(t.takeException(), isNull);
      await scatta(t, 'n-piccolo-$scala');
      vm.seleziona(vm.elenco().first.distributore);
      await attendi(t);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('recensione: solo dopo aver chiuso un distributore', (t) async {
    var chieste = 0;
    final vm = await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, bologna),
      salvate: {
        'aperture': 4,
        'prima_apertura': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      },
      recensione: (p) => ServizioRecensione(
        p,
        adesso: () => DateTime(2026, 12, 24, 9),
        chiedi: () async => chieste++,
      ),
    );
    vm.seleziona(vm.elenco().first.distributore);
    await attendi(t);
    await t.pump(const Duration(seconds: 2));
    expect(chieste, 0);
    await t.tap(find.byTooltip('Chiudi'));
    await attendi(t);
    await t.pump(const Duration(seconds: 2));
    expect(chieste, 1);
  });

  testWidgets('segnalazioni: si vedono, si fanno e si annullano', (t) async {
    final archivio = ArchivioFinto();
    final d = dati.distributori.firstWhere(
      (d) => distanzaKm(bologna.lat, bologna.lon, d.lat, d.lon) < 1.5,
    );
    final vm = await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, (lat: d.lat, lon: d.lon)),
      segnalazioni: archivio,
    );
    archivio.io = 'altro';
    archivio.ora = DateTime(2026, 12, 24, 7);
    await archivio.scrivi(d.id, Problema.chiusa);
    archivio.io = 'io';
    archivio.ora = DateTime(2026, 12, 24, 9);

    vm.seleziona(d);
    await attendi(t);
    expect(find.text('Chiuso?'), findsOneWidget);
    expect(find.text('Segnalato da 1 persona, 2 ore fa'), findsOneWidget);
    await scatta(t, 's-una');

    await t.ensureVisible(find.text('Segnala un problema'));
    await t.pumpAndSettle();
    await t.tap(find.text('Segnala un problema'));
    await t.pumpAndSettle();
    await scatta(t, 's-scelta');
    await t.tap(find.text('È chiuso'));
    await attendi(t);
    await t.pumpAndSettle();
    expect(find.text('Chiuso'), findsOneWidget);
    expect(find.textContaining('Grazie!'), findsOneWidget);
    await scatta(t, 's-due');

    await t.tap(find.text('Annulla'));
    await attendi(t);
    expect(find.text('Chiuso?'), findsOneWidget);
    expect(find.text('È a posto'), findsOneWidget);
  });

  testWidgets('pannello: si chiude trascinandolo in basso', (t) async {
    final vm = await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
    final d = vm.elenco().first.distributore;
    vm.seleziona(d);
    await attendi(t);
    final chiudi = find.byTooltip('Chiudi');
    final prima = t.getCenter(chiudi);
    final presa = prima - const Offset(150, 0);

    // Poco e piano: segue il dito, poi torna al suo posto.
    final dito = await t.startGesture(presa);
    for (var i = 0; i < 6; i++) {
      await dito.moveBy(const Offset(0, 10));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getCenter(chiudi).dy, greaterThan(prima.dy + 30));
    await t.pump(const Duration(seconds: 1));
    await dito.up();
    await t.pumpAndSettle();
    expect(vm.selezionato, isNotNull);
    expect(t.getCenter(chiudi).dy, closeTo(prima.dy, 0.5));

    // Più giù, anche piano: si chiude.
    final ancora = await t.startGesture(presa);
    for (var i = 0; i < 16; i++) {
      await ancora.moveBy(const Offset(0, 10));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(seconds: 1));
    await ancora.up();
    await attendi(t);
    expect(vm.selezionato, isNull);
    expect(find.byType(PannelloDistributore), findsNothing);

    // Uno scatto breve basta.
    vm.seleziona(d);
    await attendi(t);
    await t.flingFrom(presa, const Offset(0, 60), 1200);
    await attendi(t);
    expect(vm.selezionato, isNull);
  });

  testWidgets('segnalazioni spente: nessun tasto', (t) async {
    final vm = await avvia(t, _Posizione(EsitoPosizione.trovata, bologna));
    vm.seleziona(vm.elenco().first.distributore);
    await attendi(t);
    expect(find.text('Segnala un problema'), findsNothing);
  });

  testWidgets('gruppi: disegno diverso per tema chiaro e scuro', (t) async {
    await t.runAsync(() async {
      for (final minimo in [null, 1787]) {
        final chiaro = await PittoreSegnaposto(
          1,
          scuro: false,
        ).gruppo(7, minimo: minimo);
        final scuro = await PittoreSegnaposto(
          1,
          scuro: true,
        ).gruppo(7, minimo: minimo);
        expect(chiaro.nome, isNot(scuro.nome));
        expect(chiaro.png, isNot(scuro.png));
      }
    });
  });

  testWidgets('cambiando veicolo cambia il carburante', (t) async {
    final vm = await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, bologna),
      veicolo: const Veicolo(nome: 'Panda', capacita: 37),
    );
    final app = t.widget<AppBenzina>(find.byType(AppBenzina));
    app.impostazioni.salvaVeicolo(
      const Veicolo(nome: 'Furgone', capacita: 80, gruppo: Gruppi.diesel),
    );
    await attendi(t);
    expect(vm.gruppo, Gruppi.diesel);
    vm.seleziona(
      vm.elenco().firstWhere((v) => !v.risultato!.prezzo.anomalo).distributore,
    );
    await attendi(t);
    await t.tap(find.textContaining('Furgone'));
    await t.pumpAndSettle();
    // Qui si sceglie soltanto: le modifiche stanno nelle impostazioni.
    expect(find.textContaining('Modifica'), findsNothing);
    await t.tap(find.textContaining('Panda'));
    await t.pumpAndSettle();
    await attendi(t);
    expect(vm.gruppo, Gruppi.benzina);
    expect(find.textContaining('Panda'), findsOneWidget);
  });

  testWidgets('viaggio: soste consigliate, mappa e ritorno', (t) async {
    final vm = await avvia(
      t,
      _Posizione(EsitoPosizione.trovata, bologna),
      veicolo: const Veicolo(
        nome: 'Punto',
        capacita: 45,
        gruppo: Gruppi.diesel,
        consumo: 18,
      ),
    );
    await t.tap(find.text('Viaggio'));
    await t.pumpAndSettle();
    expect(find.text('La mia posizione'), findsOneWidget);
    await t.tap(find.text('Arrivo'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'reggio calabria');
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    await t.tap(find.text('1/4'));
    await t.pump();
    await t.ensureVisible(find.text('Trova le soste'));
    await t.tap(find.text('Trova le soste'));
    for (var i = 0; i < 40; i++) {
      await attendi(t);
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    expect(find.textContaining('di guida senza traffico'), findsOneWidget);
    expect(find.textContaining('Spendi'), findsOneWidget);
    await scatta(t, 'o-viaggio');
    await t.ensureVisible(find.text('Vedi sulla mappa'));
    await t.pumpAndSettle();
    await t.tap(find.text('Vedi sulla mappa'));
    await t.pumpAndSettle();
    await attendi(t);
    expect(vm.gruppo, Gruppi.diesel);
    expect(mappa.richiesta.percorso.length, greaterThan(100));
    expect(mappa.segnaposto.length, inInclusiveRange(2, 12));
    expect(find.textContaining('Verso Reggio di Calabria'), findsOneWidget);
    await scatta(t, 'p-viaggio-mappa');
    await t.binding.handlePopRoute();
    await attendi(t);
    expect(mappa.richiesta.percorso, isEmpty);
    expect(find.text('Preferiti'), findsOneWidget);
  });

  testWidgets('scelte sulla pubblicità non pronte: lo dice', (t) async {
    SharedPreferences.setMockInitialValues({});
    final p = await Preferenze.apri();
    await t.pumpWidget(
      MaterialApp(
        home: ImpostazioniPage(
          viewModel: ImpostazioniViewModel(p),
          pubblicita: _ScelteNonPronte(),
          dataDati: null,
        ),
      ),
    );
    final voce = find.text('Scelte sulla pubblicità');
    await t.scrollUntilVisible(voce, 300);
    await t.ensureVisible(voce);
    await t.pumpAndSettle();
    await t.tap(voce);
    await t.pump();
    await t.pump();
    expect(find.textContaining('non è ancora pronta'), findsOneWidget);
  });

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

  test('ricerca: "reggio calabria" trova Reggio di Calabria', () {
    final trovati = ElencoComuni(dati.distributori).cerca('reggio calabria');
    expect(trovati.first.provincia, 'RC');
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
