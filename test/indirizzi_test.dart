import 'dart:async';

import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/ricerca_indirizzi.dart';
import 'package:app_benzina/data/servizio_pubblicita.dart';
import 'package:app_benzina/domain/comuni.dart';
import 'package:app_benzina/ui/comuni/ricerca_luogo.dart';
import 'package:app_benzina/ui/mappa/banner_pubblicita.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aiuti.dart';

class _Indirizzi extends RicercaIndirizzi {
  Object esito = const <Luogo>[];
  final domande = <String>[];
  Completer<void>? blocco;

  @override
  Future<List<Luogo>> cerca(String testo) async {
    domande.add(testo);
    await blocco?.future;
    if (esito case final List<Luogo> l) return l;
    throw esito;
  }
}

class _Annunci extends ServizioPubblicita {
  bool _fatto = false;
  @override
  bool get decisa => _fatto;
  void rifiuta() {
    _fatto = true;
    notifyListeners();
  }
}

void main() {
  test('nome di un indirizzo', () {
    expect(
      nomeIndirizzo(via: 'Via Emilia', numero: '10', comune: 'Modena'),
      'Via Emilia 10, Modena',
    );
    expect(
      nomeIndirizzo(altro: 'Piazza Maggiore', comune: 'Bologna'),
      'Piazza Maggiore, Bologna',
    );
    // Solo la città, o niente di utile.
    expect(nomeIndirizzo(altro: 'Modena', comune: 'Modena'), isNull);
    expect(nomeIndirizzo(altro: 'Italia'), isNull);
    expect(nomeIndirizzo(via: ' '), isNull);
  });

  group('ricerca', () {
    late _Indirizzi servizio;
    Luogo? scelto;
    const via = Luogo('Via Emilia 10, Modena', 44.64, 10.92);
    const altra = Luogo('Via Emilia 10, Rubiera', 44.65, 10.78);

    Future<void> apri(WidgetTester t) async {
      servizio = _Indirizzi();
      scelto = null;
      final comuni = ElencoComuni([
        impianto(1, const [], comune: 'MODENA', provincia: 'MO'),
      ]);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => scelto = await Navigator.push<Luogo>(
                c,
                MaterialPageRoute(
                  builder: (_) =>
                      RicercaLuogo(comuni: comuni, indirizzi: servizio),
                ),
              ),
              child: const Text('apri'),
            ),
          ),
        ),
      );
      await t.tap(find.text('apri'));
      await t.pumpAndSettle();
    }

    testWidgets('una città si sceglie senza usare la rete', (t) async {
      await apri(t);
      await t.enterText(find.byType(TextField), 'modena');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(scelto, isA<Comune>());
      expect(servizio.domande, isEmpty);
    });

    testWidgets('un solo indirizzo: ci va subito', (t) async {
      await apri(t);
      servizio.esito = const [via];
      await t.enterText(find.byType(TextField), 'via emilia 10 modena');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(scelto, via);
      expect(servizio.domande, ['via emilia 10 modena']);
    });

    testWidgets('più indirizzi: si sceglie', (t) async {
      await apri(t);
      servizio.esito = const [via, altra];
      await t.enterText(find.byType(TextField), 'via emilia 10');
      await t.pump();
      await t.tap(find.textContaining('Cerca l\'indirizzo'));
      await t.pumpAndSettle();
      await t.tap(find.text(altra.nome));
      await t.pumpAndSettle();
      expect(scelto, altra);
    });

    testWidgets('niente rete, niente trovato, testo cambiato', (t) async {
      await apri(t);
      Future<void> cerca(Object esito) async {
        servizio.esito = esito;
        await t.enterText(find.byType(TextField), 'via ${esito.hashCode}');
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
      }

      await cerca(TimeoutException('rete'));
      expect(find.textContaining('serve internet'), findsOneWidget);
      // Si può riprovare.
      expect(find.textContaining('Cerca l\'indirizzo'), findsOneWidget);
      await cerca(const <Luogo>[]);
      expect(find.textContaining('Indirizzo non trovato'), findsOneWidget);

      // Una risposta arrivata tardi non vale più.
      servizio
        ..blocco = Completer()
        ..esito = const [via];
      await t.enterText(find.byType(TextField), 'via emilia');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pump();
      await t.enterText(find.byType(TextField), 'mode');
      servizio.blocco!.complete();
      await t.pumpAndSettle();
      expect(scelto, isNull);
      expect(find.text('Modena (MO)'), findsOneWidget);
    });
  });

  testWidgets('banner: spazio tenuto finché non si sa se arriva', (t) async {
    SharedPreferences.setMockInitialValues({'altezza_banner': 64.0});
    final p = await Preferenze.apri();
    final annunci = _Annunci();
    await t.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            const Spacer(),
            BannerPubblicita(servizio: annunci, preferenze: p),
          ],
        ),
      ),
    );
    expect(t.getSize(find.byType(BannerPubblicita)).height, 64);
    annunci.rifiuta();
    await t.pump();
    expect(t.getSize(find.byType(BannerPubblicita)).height, 0);
    expect(p.altezzaBanner, isNull);
  });
}
