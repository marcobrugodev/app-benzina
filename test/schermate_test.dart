import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_navigazione.dart';
import 'package:app_benzina/data/servizio_pubblicita.dart';
import 'package:app_benzina/domain/comuni.dart';
import 'package:app_benzina/domain/confronto.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:app_benzina/domain/veicolo.dart';
import 'package:app_benzina/ui/comuni/ricerca_comune.dart';
import 'package:app_benzina/ui/distributore/pannello_distributore.dart';
import 'package:app_benzina/ui/impostazioni/impostazioni_page.dart';
import 'package:app_benzina/ui/impostazioni/impostazioni_view_model.dart';
import 'package:app_benzina/ui/mappa/selettore_carburante.dart';
import 'package:app_benzina/ui/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aiuti.dart';

Widget pagina(
  Widget figlio, {
  double testo = 1,
  Brightness tema = Brightness.light,
}) => MaterialApp(
  theme: creaTema(tema),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(testo)),
      child: figlio,
    ),
  ),
);

/// Telefono piccolo: 360 x 640.
void telefonoPiccolo(WidgetTester t) {
  t.view.physicalSize = const Size(720, 1280);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

void main() {
  final d = impianto(1, [
    prezzo(1799),
    prezzo(1999, self: false),
    prezzo(2099, gruppo: Gruppi.diesel),
    prezzo(899, gruppo: Gruppi.gpl, self: false),
    prezzo(
      1500,
      gruppo: Gruppi.metano,
      self: false,
      quando: DateTime(2026, 11, 1),
    ),
  ]);
  final elenco = [
    d,
    impianto(2, [prezzo(1849)]),
    impianto(3, [prezzo(1849)]),
  ];

  Widget pannello(
    String gruppo, {
    Veicolo? veicolo,
    VoidCallback? preferito,
    VoidCallback? naviga,
    VoidCallback? chiudi,
  }) => Scaffold(
    body: Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: PannelloDistributore(
          distributore: d,
          gruppo: gruppo,
          risultato: Confronto(
            distributori: elenco,
            gruppo: gruppo,
            adesso: adesso,
          ).risultato(d),
          adesso: adesso,
          veicolo: veicolo,
          distanza: 1.24,
          preferito: false,
          onPreferito: preferito ?? () {},
          onNaviga: naviga ?? () {},
          onChiudi: chiudi ?? () {},
          onVeicolo: () {},
        ),
      ),
    ),
  );

  group('pannello', () {
    testWidgets('prezzi, confronto, data e pieno', (t) async {
      await t.pumpWidget(
        pagina(
          pannello(
            Gruppi.benzina,
            veicolo: const Veicolo(nome: 'Panda', capacita: 50),
          ),
        ),
      );
      expect(find.text('1,799 €/L'), findsOneWidget);
      expect(
        find.text('Conveniente: 3,3 cent in meno · media entro 5 km: 1,832'),
        findsOneWidget,
      );
      expect(find.text('Il pieno ti costa 89,95 €'), findsOneWidget);
      expect(find.text('Panda · 50 litri'), findsOneWidget);
      expect(
        find.textContaining('Aggiornato il 24/12/2026 alle 12:00'),
        findsWidgets,
      );
      expect(
        find.textContaining('Vecchio: aggiornato il 01/11/2026'),
        findsOneWidget,
      );
      expect(find.text('1,2 km in linea d\'aria'), findsOneWidget);
    });
    testWidgets('servito segnalato e pieno in litri nascosto per il metano', (
      t,
    ) async {
      await t.pumpWidget(
        pagina(
          pannello(
            Gruppi.metano,
            veicolo: const Veicolo(nome: '', capacita: 50),
          ),
        ),
      );
      expect(find.text('Metano servito'), findsOneWidget);
      expect(find.text('1,500 €/kg'), findsOneWidget);
      expect(find.textContaining('Il pieno'), findsNothing);
    });
    testWidgets('tasti', (t) async {
      var navigato = 0, chiuso = 0, preferito = 0;
      await t.pumpWidget(
        pagina(
          pannello(
            Gruppi.benzina,
            naviga: () => navigato++,
            chiudi: () => chiuso++,
            preferito: () => preferito++,
          ),
        ),
      );
      await t.tap(find.text('Indicazioni'));
      await t.tap(find.byTooltip('Chiudi'));
      await t.tap(find.byTooltip('Aggiungi ai preferiti'));
      expect((navigato, chiuso, preferito), (1, 1, 1));
      expect(find.text('Scopri quanto ti costa il pieno'), findsOneWidget);
    });
    testWidgets(
      'telefono piccolo, testo grande, tema scuro: niente fuori posto',
      (t) async {
        telefonoPiccolo(t);
        await t.pumpWidget(
          pagina(
            pannello(
              Gruppi.benzina,
              veicolo: const Veicolo(nome: 'Panda', capacita: 50),
            ),
            testo: 1.6,
            tema: Brightness.dark,
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.text('Indicazioni').hitTestable(), findsOneWidget);
      },
    );
  });

  testWidgets('selettore: principali e altri', (t) async {
    final scelte = <String>[];
    await t.pumpWidget(
      pagina(
        Scaffold(
          body: SelettoreCarburante(
            gruppo: Gruppi.benzina,
            altri: const ['HVO', 'GNL'],
            onScelta: scelte.add,
          ),
        ),
      ),
    );
    await t.tap(find.text('Diesel'));
    await t.ensureVisible(find.text('Altri'));
    await t.tap(find.text('Altri'));
    await t.pumpAndSettle();
    await t.tap(find.text('HVO'));
    await t.pumpAndSettle();
    expect(scelte, [Gruppi.diesel, 'HVO']);
    expect(
      t
          .getSize(
            find.ancestor(
              of: find.text('Diesel'),
              matching: find.byType(InkWell),
            ),
          )
          .height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('ricerca: trova e restituisce il comune', (t) async {
    Comune? scelto;
    await t.pumpWidget(
      pagina(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => scelto = await Navigator.push<Comune>(
              context,
              MaterialPageRoute(
                builder: (_) => RicercaComune(comuni: ElencoComuni(elenco)),
              ),
            ),
            child: const Text('apri'),
          ),
        ),
      ),
    );
    await t.tap(find.text('apri'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'zzz');
    await t.pump();
    expect(find.textContaining('Nessun comune trovato'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'rom');
    await t.pump();
    await t.tap(find.text('Roma (RM)'));
    await t.pumpAndSettle();
    expect(scelto?.nome, 'Roma');
  });

  testWidgets('impostazioni: più veicoli, si aggiungono, usano e tolgono', (
    t,
  ) async {
    telefonoPiccolo(t);
    SharedPreferences.setMockInitialValues({});
    final p = await Preferenze.apri();
    await t.pumpWidget(
      pagina(
        ImpostazioniPage(
          viewModel: ImpostazioniViewModel(p),
          pubblicita: ServizioPubblicita(),
          dataDati: DateTime(2026, 12, 23),
        ),
      ),
    );
    Future<void> aggiungi(String nome, String carburante, String litri) async {
      await t.tap(find.text('Aggiungi veicolo'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).at(0), nome);
      await t.tap(find.text(carburante));
      await t.enterText(find.byType(TextFormField).at(1), litri);
      await t.ensureVisible(find.text('Salva'));
      await t.tap(find.text('Salva'));
      await t.pumpAndSettle();
    }

    await aggiungi('Panda', 'Benzina', 'x');
    expect(find.textContaining('Scrivi un numero'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(1), '37,5');
    await t.enterText(find.byType(TextFormField).at(2), '18');
    await t.tap(find.text('Salva'));
    await t.pumpAndSettle();
    expect(find.text('Benzina · 37,5 litri · 18 km/l'), findsOneWidget);
    await aggiungi('Furgone', 'Diesel', '80');

    var lette = ImpostazioniViewModel(await Preferenze.apri());
    expect(lette.veicoli.map((v) => v.nome), ['Panda', 'Furgone']);
    expect(lette.veicolo!.gruppo, Gruppi.diesel);
    await t.tap(find.text('Panda'));
    await t.pump();
    lette = ImpostazioniViewModel(await Preferenze.apri());
    expect((lette.veicolo!.nome, lette.veicolo!.consumo), ('Panda', 18.0));

    await t.tap(find.byTooltip('Modifica Furgone'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Elimina veicolo'));
    await t.tap(find.text('Elimina veicolo'));
    await t.pumpAndSettle();
    expect(find.text('Furgone'), findsNothing);
    await t.scrollUntilVisible(
      find.textContaining('Fonte: MIMIT'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Dati del 23/12/2026'), findsOneWidget);
  });

  test('il veicolo salvato con la versione di prima non si perde', () async {
    SharedPreferences.setMockInitialValues({
      'veicolo_nome': 'Panda',
      'veicolo_capacita': 37.0,
      'veicolo_chili': false,
      'gruppo': 'Diesel',
    });
    final v = (await Preferenze.apri()).veicoli.single;
    expect((v.nome, v.capacita, v.gruppo), ('Panda', 37.0, Gruppi.diesel));
  });

  test('eliminare un veicolo prima di quello in uso non lo cambia', () async {
    SharedPreferences.setMockInitialValues({});
    final vm = ImpostazioniViewModel(await Preferenze.apri());
    for (final n in ['A', 'B', 'C']) {
      vm.salvaVeicolo(Veicolo(nome: n, capacita: 50));
    }
    vm.usa(1);
    vm.togliVeicolo(0);
    expect(vm.veicolo!.nome, 'B');
    vm.togliVeicolo(0);
    expect(vm.veicolo!.nome, 'C');
    vm.togliVeicolo(0);
    expect(vm.veicolo, isNull);
  });

  test('indirizzo del viaggio con le soste', () {
    final u = indirizzoViaggio(
      arrivo: (lat: 45.4, lon: 9.1),
      soste: [(lat: 42.0, lon: 12.0), (lat: 44.0, lon: 11.0)],
    );
    expect(u.queryParameters['waypoints'], '42.0,12.0|44.0,11.0');
    expect(u.queryParameters['destination'], '45.4,9.1');
    expect(u.queryParameters.containsKey('origin'), isFalse);
  });

  test('indirizzi di navigazione', () {
    expect(
      indirizzoNavigazione(Navigatore.googleMaps, d, ios: false).toString(),
      'https://www.google.com/maps/dir/?api=1&destination=41.9%2C12.5&travelmode=driving',
    );
    expect(
      indirizzoNavigazione(
        Navigatore.waze,
        d,
        ios: false,
      ).queryParameters['ll'],
      '41.9,12.5',
    );
    expect(indirizzoNavigazione(Navigatore.altra, d, ios: false).scheme, 'geo');
    expect(
      indirizzoNavigazione(Navigatore.altra, d, ios: true).host,
      'maps.apple.com',
    );
  });
}
