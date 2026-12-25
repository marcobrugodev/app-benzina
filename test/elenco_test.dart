import 'package:app_benzina/domain/confronto.dart';
import 'package:app_benzina/domain/elenco.dart';
import 'package:app_benzina/domain/modelli.dart';
import 'package:flutter_test/flutter_test.dart';

import 'aiuti.dart';

void main() {
  final distributori = [
    impianto(1, [prezzo(1800)], km: 3),
    impianto(2, [prezzo(1700)], km: 8),
    impianto(3, [prezzo(1750, self: false)], km: 1),
    // Il più basso, ma comunicato troppo tempo fa.
    impianto(4, [prezzo(1500, quando: DateTime(2026, 11, 1))], km: 2),
    impianto(5, [prezzo(1600)], km: 60),
    impianto(6, [prezzo(1650, gruppo: Gruppi.diesel)], km: 1),
  ];
  final dati = DatiCarburanti(
    data: DateTime(2026, 12, 24),
    distributori: distributori,
  );
  List<int> elenco({
    ({double lat, double lon})? centro = (lat: 41.9, lon: 12.5),
    double raggio = 10,
    OrdineElenco ordine = OrdineElenco.distanza,
    Set<int>? preferiti,
    bool soloSelf = false,
    String? marca,
  }) => [
    for (final v in creaElenco(
      dati: dati,
      confronto: Confronto(
        distributori: distributori,
        gruppo: Gruppi.benzina,
        adesso: adesso,
      ),
      centro: centro,
      raggioKm: raggio,
      ordine: ordine,
      preferiti: preferiti,
      soloSelf: soloSelf,
      marca: marca,
    ))
      v.distributore.id,
  ];

  test('per distanza, solo entro il raggio e con quel carburante', () {
    expect(elenco(), [3, 4, 1, 2]);
    expect(elenco(raggio: 5), [3, 4, 1]);
  });
  test('per prezzo, i prezzi vecchi in fondo', () {
    expect(elenco(ordine: OrdineElenco.prezzo), [2, 3, 1, 4]);
  });
  test('filtri', () {
    expect(elenco(soloSelf: true), [4, 1, 2]);
    expect(elenco(marca: 'Q8'), hasLength(4));
    expect(elenco(marca: 'Esso'), isEmpty);
  });
  test('preferiti a ogni distanza, anche senza quel carburante', () {
    expect(elenco(preferiti: {5, 6, 1, 999}), [6, 1, 5]);
    expect(elenco(preferiti: {5, 6, 1}, ordine: OrdineElenco.prezzo), [
      5,
      1,
      6,
    ]);
    expect(elenco(preferiti: {5}, centro: null), [5]);
  });
  test('senza un punto di riferimento non c\'è elenco', () {
    expect(elenco(centro: null), isEmpty);
  });
}
