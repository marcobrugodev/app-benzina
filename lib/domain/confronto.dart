import 'dart:math' as math;

import 'modelli.dart';

/// Come si colloca un prezzo rispetto ai distributori vicini.
enum Esito {
  conveniente,
  medio,
  caro,

  /// Meno di tre prezzi confrontabili nel raggio.
  senzaConfronto,

  /// Comunicato da più di 8 giorni.
  vecchio,

  /// Valore palesemente errato nel file del ministero.
  anomalo,
}

class Risultato {
  const Risultato({
    required this.prezzo,
    required this.esito,
    this.mediaMillesimi,
    this.confrontati = 0,
  });

  final Prezzo prezzo;
  final Esito esito;

  /// Media nel raggio, distributore compreso; null se non calcolabile.
  final double? mediaMillesimi;
  final int confrontati;
}

/// Confronta ogni distributore con quelli entro 5 km, a parità di gruppo di
/// carburante e di modalità (self con self, servito con servito).
class Confronto {
  Confronto({
    required List<Distributore> distributori,
    required this.gruppo,
    required this.adesso,
  }) {
    for (final d in distributori) {
      final p = d.prezzoPer(gruppo, adesso);
      if (p == null) continue;
      _voci[d.id] = (d, p);
      if (p.valido(adesso)) {
        _griglia.putIfAbsent(_cella(d.lat, d.lon), () => []).add((d, p));
      }
    }
  }

  static const raggioKm = 5.0;
  static const sogliaMillesimi = 20;
  static const minimoConfrontati = 3;

  // Celle di almeno 5 km di lato in tutta Italia: bastano le 9 celle attorno.
  static const _passoLat = 0.05;
  static const _passoLon = 0.07;

  final String gruppo;
  final DateTime adesso;
  final _voci = <int, (Distributore, Prezzo)>{};
  final _griglia = <(int, int), List<(Distributore, Prezzo)>>{};
  final _calcolati = <int, Risultato>{};

  static (int, int) _cella(double lat, double lon) =>
      ((lat / _passoLat).floor(), (lon / _passoLon).floor());

  /// Distributori che vendono il gruppo scelto.
  Iterable<Distributore> get distributori => _voci.values.map((v) => v.$1);

  Risultato? risultato(Distributore d) {
    final voce = _voci[d.id];
    if (voce == null) return null;
    return _calcolati[d.id] ??= _calcola(voce.$1, voce.$2);
  }

  /// Il prezzo valido più basso tra alcuni distributori, a parità di
  /// modalità: self se almeno uno lo offre, altrimenti servito.
  int? minimo(Iterable<Distributore> elenco) {
    int? self, servito;
    for (final d in elenco) {
      final p = _voci[d.id]?.$2;
      if (p == null || !p.valido(adesso)) continue;
      if (p.self) {
        if (self == null || p.millesimi < self) self = p.millesimi;
      } else if (servito == null || p.millesimi < servito) {
        servito = p.millesimi;
      }
    }
    return self ?? servito;
  }

  Risultato _calcola(Distributore d, Prezzo p) {
    if (p.anomalo) return Risultato(prezzo: p, esito: Esito.anomalo);
    if (p.vecchio(adesso)) return Risultato(prezzo: p, esito: Esito.vecchio);

    var somma = 0;
    var quanti = 0;
    final (r, c) = _cella(d.lat, d.lon);
    for (var i = r - 1; i <= r + 1; i++) {
      for (var j = c - 1; j <= c + 1; j++) {
        for (final (altro, prezzo)
            in _griglia[(i, j)] ?? const <(Distributore, Prezzo)>[]) {
          if (prezzo.self == p.self &&
              distanzaKm(d.lat, d.lon, altro.lat, altro.lon) <= raggioKm) {
            somma += prezzo.millesimi;
            quanti++;
          }
        }
      }
    }
    if (quanti < minimoConfrontati) {
      return Risultato(
        prezzo: p,
        esito: Esito.senzaConfronto,
        confrontati: quanti,
      );
    }
    // Confronto tra interi: "almeno 2 centesimi" è esatto anche al limite.
    final scarto = p.millesimi * quanti - somma;
    final soglia = sogliaMillesimi * quanti;
    final esito = scarto <= -soglia
        ? Esito.conveniente
        : scarto >= soglia
        ? Esito.caro
        : Esito.medio;
    return Risultato(
      prezzo: p,
      esito: esito,
      mediaMillesimi: somma / quanti,
      confrontati: quanti,
    );
  }
}

/// Distanza in linea d'aria (formula dell'emisenoverso).
double distanzaKm(double lat1, double lon1, double lat2, double lon2) {
  const raggioTerra = 6371.0;
  const rad = math.pi / 180;
  final a =
      math.pow(math.sin((lat2 - lat1) * rad / 2), 2) +
      math.cos(lat1 * rad) *
          math.cos(lat2 * rad) *
          math.pow(math.sin((lon2 - lon1) * rad / 2), 2);
  return 2 * raggioTerra * math.asin(math.sqrt(a));
}
