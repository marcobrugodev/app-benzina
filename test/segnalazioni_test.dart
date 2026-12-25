import 'package:app_benzina/data/archivio_segnalazioni.dart';
import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_posizione.dart';
import 'package:app_benzina/domain/formati.dart';
import 'package:app_benzina/domain/segnalazioni.dart';
import 'package:app_benzina/ui/distributore/segnalazioni_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aiuti.dart';

/// Come il servizio online: una segnalazione a persona, condivisa.
class ArchivioFinto implements ArchivioSegnalazioni {
  final tutte = <int, Map<String, Segnalazione>>{};
  DateTime ora = DateTime(2026, 12, 24, 9);
  bool guasto = false;

  @override
  String io = 'io';
  @override
  bool get diProva => false;

  @override
  Future<List<Segnalazione>> leggi(int d) async =>
      guasto ? throw Exception('rete') : [...?tutte[d]?.values];

  @override
  Future<void> scrivi(int d, Problema? p) async => guasto
      ? throw Exception('rete')
      : (tutte[d] ??= {})[io] = Segnalazione(
          autore: io,
          problema: p,
          quando: ora,
        );

  @override
  Future<void> annulla(int d) async => tutte[d]?.remove(io);
}

void main() {
  final adesso = DateTime(2026, 12, 24, 9);
  Segnalazione s(String chi, Problema? p, {int oreFa = 1}) => Segnalazione(
    autore: chi,
    problema: p,
    quando: adesso.subtract(Duration(hours: oreFa)),
  );
  List<Avviso> avvisi(List<Segnalazione> l) =>
      riassumi(l, io: 'io', adesso: adesso);

  group('riassunto', () {
    test('una persona è un dubbio, due una conferma', () {
      final uno = avvisi([s('a', Problema.chiusa)]).single;
      expect((uno.persone, uno.confermato, uno.mio), (1, false, false));
      final due = avvisi([
        s('a', Problema.chiusa, oreFa: 3),
        s('io', Problema.chiusa),
      ]).single;
      expect((due.persone, due.confermato, due.mio), (2, true, true));
      expect(due.ultima, adesso.subtract(const Duration(hours: 1)));
    });

    test('la stessa persona conta una volta, con l\'ultima versione', () {
      final a = avvisi([
        s('a', Problema.chiusa, oreFa: 5),
        s('a', Problema.chiusa, oreFa: 4),
        s('a', Problema.prezzo),
      ]);
      expect(a.single.problema, Problema.prezzo);
      expect(a.single.persone, 1);
    });

    test('scadono da sole', () {
      for (final p in Problema.values) {
        final ore = p.durata.inHours;
        expect(avvisi([s('a', p, oreFa: ore - 1)]), hasLength(1));
        expect(avvisi([s('a', p, oreFa: ore)]), isEmpty);
      }
    });

    test('"a posto" smentisce solo quello che è venuto prima', () {
      expect(
        avvisi([s('a', Problema.chiusa, oreFa: 2), s('b', null)]),
        isEmpty,
      );
      expect(
        avvisi([s('a', Problema.chiusa), s('b', null, oreFa: 2)]),
        hasLength(1),
      );
      final tre = avvisi([
        for (final chi in ['a', 'b', 'c']) s(chi, Problema.chiusa, oreFa: 2),
        s('d', null),
      ]).single;
      expect(tre.confermato, isTrue);
    });

    test('prima gli avvisi confermati', () {
      final a = avvisi([
        s('a', Problema.prezzo),
        s('b', Problema.chiusa, oreFa: 5),
        s('c', Problema.chiusa, oreFa: 5),
      ]);
      expect(
        [for (final x in a) x.problema],
        [Problema.chiusa, Problema.prezzo],
      );
    });
  });

  group('invio', () {
    final d = impianto(1, [prezzo(1800)]);
    late ArchivioFinto archivio;
    Punto? io;
    late SegnalazioniViewModel vm;
    setUp(() async {
      archivio = ArchivioFinto();
      io = (lat: d.lat, lon: d.lon);
      vm = SegnalazioniViewModel(
        archivio: archivio,
        trovaPosizione: () async => io,
        adesso: () => adesso,
      );
      await vm.apri(d);
    });

    test('solo da vicino e con la posizione', () async {
      io = (lat: d.lat + 0.01, lon: d.lon);
      expect(await vm.segnala(Problema.chiusa), EsitoInvio.lontano);
      io = null;
      expect(await vm.segnala(Problema.chiusa), EsitoInvio.senzaPosizione);
      expect(archivio.tutte, isEmpty);
      io = (lat: d.lat + 0.003, lon: d.lon);
      expect(await vm.segnala(Problema.chiusa), EsitoInvio.inviata);
      expect(vm.avvisi.single.mio, isTrue);
    });

    test('si annulla anche da lontano', () async {
      await vm.segnala(Problema.chiusa);
      io = null;
      expect(await vm.annulla(), EsitoInvio.inviata);
      expect(vm.avvisi, isEmpty);
    });

    test('senza rete: errore, poi si può riprovare', () async {
      archivio.guasto = true;
      expect(await vm.segnala(Problema.chiusa), EsitoInvio.errore);
      expect(vm.invioInCorso, isFalse);
      archivio.guasto = false;
      expect(await vm.segnala(Problema.chiusa), EsitoInvio.inviata);
    });

    test('cambiando distributore gli avvisi non restano', () async {
      await vm.segnala(Problema.chiusa);
      await vm.apri(impianto(2, [prezzo(1800)]));
      expect(vm.avvisi, isEmpty);
    });
  });

  test('archivio di prova: si ritrova riaprendo l\'app', () async {
    SharedPreferences.setMockInitialValues({});
    final a = SegnalazioniDiProva(await Preferenze.apri());
    await a.scrivi(7, Problema.disuso);
    await a.scrivi(8, null);
    final b = SegnalazioniDiProva(await Preferenze.apri());
    expect((await b.leggi(7)).single.problema, Problema.disuso);
    expect((await b.leggi(8)).single.problema, isNull);
    await b.annulla(7);
    expect(await a.leggi(7), isEmpty);
  });

  test('tempo trascorso', () {
    expect(testoTempoFa(const Duration(seconds: 20)), 'adesso');
    expect(testoTempoFa(const Duration(minutes: 20)), '20 min fa');
    expect(testoTempoFa(const Duration(minutes: 70)), '1 ora fa');
    expect(testoTempoFa(const Duration(hours: 5)), '5 ore fa');
    expect(testoTempoFa(const Duration(hours: 30)), '1 giorno fa');
    expect(testoTempoFa(const Duration(days: 3)), '3 giorni fa');
  });
}
