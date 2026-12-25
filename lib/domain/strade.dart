import 'dart:math' as math;
import 'dart:typed_data';

typedef Coordinate = ({double lat, double lon});

/// Un distributore da cercare lungo la strada.
typedef Fermata = ({int id, double lat, double lon, bool autostrada});

/// Un distributore raggiungibile con una piccola deviazione.
typedef FermataTrovata = ({
  int id,

  /// Chilometri dalla partenza.
  double km,

  /// Strada e tempo in più rispetto a tirare dritto.
  double kmInPiu,
  double minutiInPiu,
});

class Percorso {
  const Percorso({
    required this.km,
    required this.minuti,
    required this.linea,
    required this.fermate,
  });

  final double km;

  /// Tempo di guida stimato, senza traffico.
  final double minuti;
  final List<Coordinate> linea;
  final List<FermataTrovata> fermate;
}

/// Le strade principali d'Italia, preparate da strumenti/strade.
class ReteStradale {
  ReteStradale._(
    this._lat,
    this._da,
    this._a,
    this._metri,
    this._tempo,
    this._tipo,
    this._inizioPunti,
    this._puntiLat,
    this._puntiLon,
  );

  factory ReteStradale(Uint8List byte) {
    var i = 0;
    int u() {
      var v = 0, s = 0;
      while (true) {
        final b = byte[i++];
        v |= (b & 127) << s;
        if (b < 128) return v;
        s += 7;
      }
    }

    int s() {
      final v = u();
      return v.isEven ? v >> 1 : -((v + 1) >> 1);
    }

    if (u() != 1) throw const FormatException('Rete stradale sconosciuta');
    final n = u();
    final lat = Int32List(n), lon = Int32List(n);
    var y = 0, x = 0;
    for (var k = 0; k < n; k++) {
      lat[k] = y += s();
      lon[k] = x += s();
    }
    final m = u();
    final da = Int32List(m), a = Int32List(m), metri = Int32List(m);
    final tempo = Int32List(m), tipo = Uint8List(m);
    final inizio = Int32List(m + 1);
    var pLat = Int32List(m * 4), pLon = Int32List(m * 4);
    var p = 0, prima = 0;
    void punto(int la, int lo) {
      if (p == pLat.length) {
        pLat = Int32List(p * 2)..setAll(0, pLat);
        pLon = Int32List(p * 2)..setAll(0, pLon);
      }
      pLat[p] = la;
      pLon[p++] = lo;
    }

    for (var k = 0; k < m; k++) {
      da[k] = prima += u();
      a[k] = prima + s();
      metri[k] = u();
      tempo[k] = u();
      tipo[k] = u();
      final interni = u();
      y = lat[da[k]];
      x = lon[da[k]];
      punto(y, x);
      for (var j = 0; j < interni; j++) {
        punto(y += s(), x += s());
      }
      punto(lat[a[k]], lon[a[k]]);
      inizio[k + 1] = p;
    }
    return ReteStradale._(lat, da, a, metri, tempo, tipo, inizio, pLat, pLon);
  }

  static const _e5 = 1e-5, _infinito = 1 << 60;
  static const _metriPerGrado = 111195.0;

  final Int32List _lat;
  final Int32List _da, _a, _metri;

  /// Decimi di secondo.
  final Int32List _tempo;

  /// Classe * 2 + senso unico; classe 0 autostrada, 1 superstrada, 2 altre.
  final Uint8List _tipo;
  final Int32List _inizioPunti, _puntiLat, _puntiLon;

  int get nodi => _lat.length;
  int get tratti => _da.length;

  bool _unico(int k) => _tipo[k].isOdd;
  int _classe(int k) => _tipo[k] >> 1;

  /// Null se non c'è strada tra i due punti, ad esempio verso la Sardegna.
  ///
  /// Le deviazioni sono esatte sulla rete: per ogni distributore si sommano
  /// il tempo dalla partenza e quello fino all'arrivo passando di lì.
  Percorso? calcola(
    Coordinate partenza,
    Coordinate arrivo,
    List<Fermata> fermate, {
    double minutiMassimi = 10,
  }) {
    final p = _aggancia(partenza), q = _aggancia(arrivo);
    if (p == null || q == null) return null;
    if (p.$1 == q.$1) {
      final quota = (p.$2 - q.$2).abs();
      return Percorso(
        km: _metri[p.$1] * quota / 1000,
        minuti: _tempo[p.$1] * quota / 600,
        linea: [partenza, arrivo],
        fermate: const [],
      );
    }
    final andata = _Ricerca(this, p.$1, p.$2, false);
    final ritorno = _Ricerca(this, q.$1, q.$2, true);

    // Si arriva sul tratto di destinazione da uno dei suoi estremi.
    final (k, f) = q;
    final w = _tempo[k];
    final daInizio = andata.tempo[_da[k]] + (w * f).round();
    final daFine = _unico(k)
        ? _infinito
        : andata.tempo[_a[k]] + (w * (1 - f)).round();
    final totale = math.min(daInizio, daFine);
    if (totale >= _infinito) return null;
    final ultimo = daInizio <= daFine ? _da[k] : _a[k];
    final metri =
        andata.metri[ultimo] +
        (_metri[k] * (daInizio <= daFine ? f : 1 - f)).round();

    return Percorso(
      km: metri / 1000,
      minuti: totale / 600,
      linea: _linea(partenza, arrivo, p, q, andata.arrivo, ultimo),
      fermate: _cerca(
        fermate,
        andata,
        ritorno,
        totale,
        metri,
        (minutiMassimi * 600).round(),
      ),
    );
  }

  /// Il tratto (non autostradale) più vicino e a che punto, da 0 a 1.
  (int, double)? _aggancia(Coordinate c) {
    var migliore = 30000.0;
    (int, double)? trovato;
    final y = c.lat / _e5, x = c.lon / _e5;
    for (var k = 0; k < tratti; k++) {
      if (_classe(k) == 0) continue;
      // Scarta subito i tratti lontani da entrambi i capi: quasi tutti.
      bool lontano(int i) =>
          (_puntiLat[i] - y).abs() > 40000 || (_puntiLon[i] - x).abs() > 55000;
      if (lontano(_inizioPunti[k]) && lontano(_inizioPunti[k + 1] - 1)) {
        continue;
      }
      final (d, f, _) = _vicino(k, y, x);
      if (d < migliore) {
        migliore = d;
        trovato = (k, f);
      }
    }
    return trovato;
  }

  /// Distanza in metri dal tratto, frazione percorsa e se sta a destra.
  (double, double, bool) _vicino(int k, double y, double x) {
    final kx = math.cos(y * _e5 * math.pi / 180);
    var minimo = double.infinity, dove = 0.0, fatta = 0.0;
    var destra = false;
    for (var i = _inizioPunti[k]; i < _inizioPunti[k + 1] - 1; i++) {
      final ax = (_puntiLon[i] - x) * kx, ay = _puntiLat[i] - y;
      final dx = (_puntiLon[i + 1] - _puntiLon[i]) * kx;
      final dy = (_puntiLat[i + 1] - _puntiLat[i]).toDouble();
      final l2 = dx * dx + dy * dy, l = math.sqrt(l2);
      final t = l2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / l2).clamp(0.0, 1.0);
      final ex = ax + t * dx, ey = ay + t * dy;
      final d = math.sqrt(ex * ex + ey * ey);
      if (d < minimo) {
        minimo = d;
        dove = fatta + t * l;
        // Prodotto vettoriale tra direzione e punto: negativo a destra.
        destra = dx * -ay - dy * -ax < 0;
      }
      fatta += l;
    }
    return (
      minimo * _e5 * _metriPerGrado,
      fatta == 0 ? 0 : dove / fatta,
      destra,
    );
  }

  List<Coordinate> _linea(
    Coordinate partenza,
    Coordinate arrivo,
    (int, double) primo,
    (int, double) finale,
    Int32List arrivoDa,
    int ultimo,
  ) {
    // All'indietro, dall'ultimo incrocio al primo.
    final tratti = <(int, bool)>[];
    var nodo = ultimo;
    while (arrivoDa[nodo] >= 0) {
      final k = arrivoDa[nodo];
      final avanti = _a[k] == nodo;
      tratti.add((k, avanti));
      nodo = avanti ? _da[k] : _a[k];
    }
    final versoFine = _a[primo.$1] == nodo;
    return [
      partenza,
      ..._punti(primo.$1, primo.$2, versoFine ? 1 : 0),
      for (final (k, avanti) in tratti.reversed)
        ..._punti(k, avanti ? 0 : 1, avanti ? 1 : 0),
      ..._punti(finale.$1, _da[finale.$1] == ultimo ? 0 : 1, finale.$2),
      arrivo,
    ];
  }

  /// I punti di un tratto tra due quote, nel verso di marcia.
  List<Coordinate> _punti(int k, double da, double a) {
    if (da > a) return _punti(k, a, da).reversed.toList();
    final i = _inizioPunti[k], j = _inizioPunti[k + 1];
    final lunghi = [
      for (var n = i; n < j - 1; n++)
        _distanza(
          _puntiLat[n],
          _puntiLon[n],
          _puntiLat[n + 1],
          _puntiLon[n + 1],
        ),
    ];
    final totale = lunghi.fold(0.0, (s, l) => s + l);
    Coordinate aQuota(double q) {
      var resta = q * totale;
      for (var n = 0; n < lunghi.length; n++) {
        if (resta <= lunghi[n] || n == lunghi.length - 1) {
          final t = lunghi[n] == 0 ? 0.0 : math.min(1.0, resta / lunghi[n]);
          final p = i + n;
          return (
            lat: (_puntiLat[p] + (_puntiLat[p + 1] - _puntiLat[p]) * t) * _e5,
            lon: (_puntiLon[p] + (_puntiLon[p + 1] - _puntiLon[p]) * t) * _e5,
          );
        }
        resta -= lunghi[n];
      }
      return (lat: _puntiLat[i] * _e5, lon: _puntiLon[i] * _e5);
    }

    var fatta = 0.0;
    final dentro = <Coordinate>[];
    for (var n = 0; n < lunghi.length - 1; n++) {
      fatta += lunghi[n];
      if (fatta > da * totale && fatta < a * totale) {
        dentro.add((
          lat: _puntiLat[i + n + 1] * _e5,
          lon: _puntiLon[i + n + 1] * _e5,
        ));
      }
    }
    return [aQuota(da), ...dentro, aQuota(a)];
  }

  static double _distanza(int lat1, int lon1, int lat2, int lon2) {
    final x = (lon2 - lon1) * math.cos(lat1 * _e5 * math.pi / 180);
    final y = (lat2 - lat1).toDouble();
    return math.sqrt(x * x + y * y);
  }

  static const _cella = 1000; // Un centesimo di grado, circa un chilometro.

  /// Quanto un distributore può stare lontano dalla strada, in metri.
  static const _fuoriStrada = 500.0, _areaServizio = 300.0;

  List<FermataTrovata> _cerca(
    List<Fermata> fermate,
    _Ricerca andata,
    _Ricerca ritorno,
    int totale,
    int metriTotali,
    int massimo,
  ) {
    final griglia = <int, List<int>>{};
    int chiave(int r, int c) => r * 100000 + c;
    for (final (i, f) in fermate.indexed) {
      griglia
          .putIfAbsent(
            chiave(
              (f.lat / _e5 / _cella).floor(),
              (f.lon / _e5 / _cella).floor(),
            ),
            () => [],
          )
          .add(i);
    }
    final migliori = <int, (int, FermataTrovata)>{};

    void prova(int k, int i) {
      final f = fermate[i];
      final classe = _classe(k);
      if (f.autostrada != (classe == 0)) return;
      final (d, quota, destra) = _vicino(k, f.lat / _e5, f.lon / _e5);
      if (d > (f.autostrada ? _areaServizio : _fuoriStrada)) return;
      // Con le carreggiate separate si entra solo dal proprio lato.
      if (classe < 2 && _unico(k) && !destra) return;
      final accesso = (2 * d * 3.6 / 25 * 10).round();
      final (t1, m1) = andata.fino(k, quota);
      final (t2, m2) = ritorno.fino(k, quota);
      if (t1 >= _infinito || t2 >= _infinito) return;
      final piu = t1 + t2 - totale + accesso;
      if (piu > massimo || (migliori[i]?.$1 ?? _infinito) <= piu) return;
      final inPiu = math.max(0.0, m1 + m2 + 2 * d - metriTotali);
      migliori[i] = (
        piu,
        (
          id: f.id,
          km: math.max(0.0, m1 - inPiu / 2) / 1000,
          kmInPiu: inPiu / 1000,
          minutiInPiu: math.max(0, piu) / 600,
        ),
      );
    }

    for (var k = 0; k < tratti; k++) {
      final avanti =
          andata.tempo[_da[k]] + ritorno.tempo[_a[k]] + _tempo[k] - totale;
      final indietro = _unico(k)
          ? _infinito
          : andata.tempo[_a[k]] + ritorno.tempo[_da[k]] + _tempo[k] - totale;
      // Un estremo entro il limite basta: il distributore può stare a metà.
      final daUnCapo = _unico(k)
          ? _infinito
          : math.min(
                  andata.tempo[_da[k]] + ritorno.tempo[_da[k]],
                  andata.tempo[_a[k]] + ritorno.tempo[_a[k]],
                ) -
                totale;
      if (math.min(avanti, math.min(indietro, daUnCapo)) > massimo) continue;
      var sud = 1 << 30, nord = -(1 << 30), ovest = 1 << 30, est = -(1 << 30);
      for (var i = _inizioPunti[k]; i < _inizioPunti[k + 1]; i++) {
        sud = math.min(sud, _puntiLat[i]);
        nord = math.max(nord, _puntiLat[i]);
        ovest = math.min(ovest, _puntiLon[i]);
        est = math.max(est, _puntiLon[i]);
      }
      const bordo = 700; // Oltre 500 metri anche in longitudine.
      for (
        var r = ((sud - bordo) / _cella).floor();
        r <= ((nord + bordo) / _cella).floor();
        r++
      ) {
        for (
          var c = ((ovest - bordo) / _cella).floor();
          c <= ((est + bordo) / _cella).floor();
          c++
        ) {
          for (final i in griglia[chiave(r, c)] ?? const <int>[]) {
            prova(k, i);
          }
        }
      }
    }
    return [for (final m in migliori.values) m.$2]
      ..sort((a, b) => a.km.compareTo(b.km));
  }
}

/// Cammini più veloci da un punto a tutti i nodi (o verso, se [inverso]).
class _Ricerca {
  _Ricerca(this.r, this.tratto, this.quota, this.inverso)
    : tempo = Int64List(r.nodi)..fillRange(0, r.nodi, ReteStradale._infinito),
      metri = Int32List(r.nodi),
      arrivo = Int32List(r.nodi)..fillRange(0, r.nodi, -1) {
    final n = r.nodi, m = r.tratti;
    // Tratti in uscita da ogni nodo, uno dopo l'altro.
    final inizio = Int32List(n + 1);
    void ogni(void Function(int da, int a, int k) f) {
      for (var k = 0; k < m; k++) {
        final doppio = !r._unico(k);
        if (!inverso || doppio) f(r._da[k], r._a[k], k);
        if (inverso || doppio) f(r._a[k], r._da[k], k);
      }
    }

    ogni((da, _, _) => inizio[da + 1]++);
    for (var i = 0; i < n; i++) {
      inizio[i + 1] += inizio[i];
    }
    final posto = Int32List.fromList(inizio);
    final verso = Int32List(inizio[n]), quale = Int32List(inizio[n]);
    ogni((da, a, k) {
      verso[posto[da]] = a;
      quale[posto[da]++] = k;
    });

    final coda = _Coda();
    void parti(int nodo, double parte) {
      final t = (r._tempo[tratto] * parte).round();
      if (t >= tempo[nodo]) return;
      tempo[nodo] = t;
      metri[nodo] = (r._metri[tratto] * parte).round();
      coda.metti(t, nodo);
    }

    final unico = r._unico(tratto);
    if (!inverso || !unico) parti(r._a[tratto], 1 - quota);
    if (inverso || !unico) parti(r._da[tratto], quota);

    while (!coda.vuota) {
      final (t, nodo) = coda.togli();
      if (t > tempo[nodo]) continue;
      for (var i = inizio[nodo]; i < inizio[nodo + 1]; i++) {
        final k = quale[i], a = verso[i];
        final nuovo = t + r._tempo[k];
        if (nuovo < tempo[a]) {
          tempo[a] = nuovo;
          metri[a] = metri[nodo] + r._metri[k];
          arrivo[a] = k;
          coda.metti(nuovo, a);
        }
      }
    }
  }

  final ReteStradale r;

  /// Punto di partenza: tratto e quota percorsa, da 0 a 1.
  final int tratto;
  final double quota;
  final bool inverso;

  /// Tempo e metri fino a un punto a metà di un tratto.
  (int, double) fino(int k, double q) {
    final w = r._tempo[k], m = r._metri[k];
    final doppio = !r._unico(k);
    var migliore = (ReteStradale._infinito, 0.0);
    void prova(int t, double metri) {
      if (t < migliore.$1) migliore = (t, metri);
    }

    final da = r._da[k], a = r._a[k];
    if (!inverso || doppio) {
      prova(tempo[da] + (w * q).round(), metri[da] + m * q);
    }
    if (inverso || doppio) {
      prova(tempo[a] + (w * (1 - q)).round(), metri[a] + m * (1 - q));
    }
    // Sullo stesso tratto della partenza ci si arriva direttamente.
    if (k == tratto && (doppio || (inverso ? q <= quota : q >= quota))) {
      prova((w * (q - quota).abs()).round(), m * (q - quota).abs());
    }
    return migliore;
  }

  final Int64List tempo;
  final Int32List metri;

  /// Tratto da cui si arriva a ogni nodo; -1 alla partenza.
  final Int32List arrivo;
}

/// Coda di priorità su un vettore di interi: tempo e nodo in un numero solo.
class _Coda {
  var _v = Int64List(1024);
  var _n = 0;

  bool get vuota => _n == 0;

  void metti(int tempo, int nodo) {
    if (_n == _v.length) _v = Int64List(_n * 2)..setAll(0, _v);
    final x = tempo << 24 | nodo;
    var i = _n++;
    while (i > 0) {
      final su = (i - 1) >> 1;
      if (_v[su] <= x) break;
      _v[i] = _v[su];
      i = su;
    }
    _v[i] = x;
  }

  (int, int) togli() {
    final primo = _v[0], x = _v[--_n];
    var i = 0;
    while (true) {
      var giu = 2 * i + 1;
      if (giu >= _n) break;
      if (giu + 1 < _n && _v[giu + 1] < _v[giu]) giu++;
      if (_v[giu] >= x) break;
      _v[i] = _v[giu];
      i = giu;
    }
    _v[i] = x;
    return (primo >> 24, primo & 0xFFFFFF);
  }
}
