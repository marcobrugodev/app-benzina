import 'dart:math' as math;

import 'modelli.dart';

/// Porzione di mappa visibile.
class Riquadro {
  const Riquadro(this.sud, this.ovest, this.nord, this.est);

  final double sud, ovest, nord, est;

  bool contiene(double lat, double lon) =>
      lat >= sud && lat <= nord && lon >= ovest && lon <= est;

  /// Zona di mappa attorno a un punto, grande quanto lo schermo dato.
  factory Riquadro.intorno(
    double lat,
    double lon,
    double zoom,
    double larghezza,
    double altezza,
  ) {
    final mondo = 256 * math.pow(2, zoom).toDouble();
    final y = _y(lat), dy = altezza / 2 / mondo;
    final dLon = larghezza / 2 / mondo * 360;
    return Riquadro(_lat(y + dy), lon - dLon, _lat(y - dy), lon + dLon);
  }

  /// Allargato su ogni lato, per avere pronti i segnaposto appena fuori.
  Riquadro allargato(double quota) {
    final dLat = (nord - sud) * quota, dLon = (est - ovest) * quota;
    return Riquadro(sud - dLat, ovest - dLon, nord + dLat, est + dLon);
  }
}

/// Uno o più distributori disegnati come un solo segnaposto.
class Gruppo {
  const Gruppo(this.lat, this.lon, this.distributori);

  final double lat;
  final double lon;
  final List<Distributore> distributori;

  bool get singolo => distributori.length == 1;
}

/// Da questo zoom in su ogni distributore è mostrato da solo.
const zoomSenzaGruppi = 16.5;

/// Da questo zoom in su i gruppi mostrano anche il prezzo più basso.
const zoomPrezziNeiGruppi = 11.0;

/// I gruppi cambiano ogni mezzo livello di zoom, non a ogni piccolo gesto.
double livelloGruppi(double zoom) =>
    math.min((zoom * 2).floor() / 2, zoomSenzaGruppi);

/// Spazio occupato da un segnaposto, in pixel logici (larghezza, altezza).
(double, double) ingombro(double livello) =>
    livello < zoomPrezziNeiGruppi ? (66, 60) : (84, 50);

/// Unisce i distributori i cui segnaposto, a questo [livello] di zoom,
/// finirebbero uno sopra l'altro.
///
/// Si calcola su tutta l'Italia, non sulla parte visibile: così spostando la
/// mappa i gruppi restano gli stessi e i segnaposto non "saltano".
List<Gruppo> raggruppa(Iterable<Distributore> distributori, double livello) {
  final (larghezza, altezza) = ingombro(livello);
  if (livello >= zoomSenzaGruppi) {
    return [
      for (final d in distributori) Gruppo(d.lat, d.lon, [d]),
    ];
  }
  // Pixel del mondo nella proiezione di Google Maps a questo zoom.
  final mondo = 256 * math.pow(2, livello).toDouble();
  var elementi = [
    for (final d in distributori)
      _Elemento((d.lon + 180) / 360 * mondo, _y(d.lat) * mondo, [d]),
  ];
  // Unendo due elementi il centro si sposta e può toccarne un terzo: si
  // ripete finché non cambia più nulla (di solito 3-4 giri).
  for (var giro = 0; giro < 12; giro++) {
    final prima = elementi.length;
    elementi = _unisci(elementi, larghezza, altezza);
    if (elementi.length == prima) break;
  }
  return [
    for (final e in elementi)
      Gruppo(_lat(e.y / mondo), e.x / mondo * 360 - 180, e.distributori),
  ];
}

class _Elemento {
  _Elemento(this.x, this.y, this.distributori);

  double x, y;
  final List<Distributore> distributori;

  void assorbi(_Elemento e) {
    final a = distributori.length, b = e.distributori.length;
    x = (x * a + e.x * b) / (a + b);
    y = (y * a + e.y * b) / (a + b);
    distributori.addAll(e.distributori);
  }
}

List<_Elemento> _unisci(
  List<_Elemento> elementi,
  double larghezza,
  double altezza,
) {
  final celle = <(int, int), List<_Elemento>>{};
  final risultato = <_Elemento>[];
  for (final e in elementi) {
    final c = (e.x / larghezza).floor(), r = (e.y / altezza).floor();
    _Elemento? vicino;
    for (var i = c - 1; i <= c + 1 && vicino == null; i++) {
      for (var j = r - 1; j <= r + 1 && vicino == null; j++) {
        for (final v in celle[(i, j)] ?? const <_Elemento>[]) {
          if ((v.x - e.x).abs() < larghezza && (v.y - e.y).abs() < altezza) {
            vicino = v;
            break;
          }
        }
      }
    }
    if (vicino != null) {
      // Resta registrato nella cella di partenza: gli scarti che ne derivano
      // li corregge il giro successivo.
      vicino.assorbi(e);
    } else {
      celle.putIfAbsent((c, r), () => []).add(e);
      risultato.add(e);
    }
  }
  return risultato;
}

double _y(double lat) {
  final s = math.sin(lat * math.pi / 180);
  return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
}

double _lat(double y) {
  final n = math.pi * (1 - 2 * y);
  return math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
}
