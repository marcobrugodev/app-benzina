import 'dart:io';

import 'package:app_benzina/data/archivio_dati.dart';
import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_posizione.dart';
import 'package:app_benzina/domain/confronto.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:app_benzina/ui/mappa/mappa_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aiuti.dart';

class _Archivio implements ArchivioDati {
  _Archivio(this.locali, this.online);

  final DatiCarburanti? locali;
  Future<DatiCarburanti?> Function() online;
  int controlli = 0;

  @override
  Future<DatiCarburanti> caricaLocali() async =>
      locali ?? (throw const FormatException());

  @override
  Future<DatiCarburanti?> aggiorna() {
    controlli++;
    return online();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Posizione extends ServizioPosizione {
  @override
  Future<(EsitoPosizione, Punto?)> trova({bool precisa = false}) async =>
      (EsitoPosizione.negata, null);
}

DatiCarburanti dati(int giorno, int millesimi) => DatiCarburanti(
  data: DateTime(2026, 12, giorno),
  distributori: [
    impianto(1, [prezzo(millesimi), prezzo(2100, gruppo: Gruppi.diesel)]),
    impianto(2, [prezzo(1800)]),
    impianto(3, [prezzo(1800)]),
  ],
);

void main() {
  var ora = adesso;
  setUp(() {
    ora = adesso;
    SharedPreferences.setMockInitialValues({});
  });

  Future<MappaViewModel> crea(_Archivio a) async => MappaViewModel(
    archivio: a,
    preferenze: await Preferenze.apri(),
    servizioPosizione: _Posizione(),
    adesso: () => ora,
  );

  test(
    'mostra i dati salvati, poi quelli nuovi mantenendo la selezione',
    () async {
      final a = _Archivio(dati(23, 1800), () async => dati(24, 1700));
      final vm = await crea(a);
      final stati = <DateTime?>[];
      vm.addListener(() {
        stati.add(vm.dati?.data);
        if (vm.dati != null) {
          vm.seleziona(vm.selezionato ?? vm.dati!.distributori.first);
        }
      });
      await vm.avvia();
      expect(
        stati,
        containsAllInOrder([DateTime(2026, 12, 23), DateTime(2026, 12, 24)]),
      );
      expect(vm.selezionato!.prezzi.first.millesimi, 1700);
      expect(
        vm.confronto!.risultato(vm.selezionato!)!.esito,
        Esito.conveniente,
      );
    },
  );

  test('senza rete restano i dati salvati e si riprova', () async {
    final a = _Archivio(
      dati(23, 1800),
      () async => throw const SocketException('assente'),
    );
    final vm = await crea(a);
    await vm.avvia();
    expect((vm.stato, vm.aggiornamentoFallito), (StatoDati.pronti, true));
    a.online = () async => null;
    await vm.aggiorna();
    expect(vm.aggiornamentoFallito, isFalse);
    expect(a.controlli, 2);
    await vm.aggiorna(); // Appena controllato: non chiede di nuovo.
    expect(a.controlli, 2);
    ora = ora.add(const Duration(hours: 2));
    await vm.aggiorna();
    expect(a.controlli, 3);
  });

  test('nessun dato: errore, poi si riprende', () async {
    final a = _Archivio(
      null,
      () async => throw const SocketException('assente'),
    );
    final vm = await crea(a);
    await vm.avvia();
    expect(vm.stato, StatoDati.errore);
    a.online = () async => dati(24, 1800);
    await vm.avvia();
    expect(vm.stato, StatoDati.pronti);
  });

  test('il carburante scelto resta salvato', () async {
    final vm = await crea(_Archivio(dati(23, 1800), () async => null));
    await vm.avvia();
    vm.scegliGruppo(Gruppi.diesel);
    expect(vm.confronto!.distributori.single.id, 1);
    expect((await Preferenze.apri()).gruppo, Gruppi.diesel);
  });

  test('posizione negata: nessun punto e motivo noto', () async {
    final vm = await crea(_Archivio(dati(23, 1800), () async => null));
    expect(await vm.trovaPosizione(), isNull);
    expect(vm.esitoPosizione, EsitoPosizione.negata);
  });
}
