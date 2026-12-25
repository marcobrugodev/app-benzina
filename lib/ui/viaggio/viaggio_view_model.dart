import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../../data/servizio_posizione.dart';
import '../../domain/comuni.dart';
import '../../domain/modelli.dart';
import '../../domain/soste.dart';
import '../../domain/strade.dart';
import '../../domain/veicolo.dart';

/// Un distributore lungo il percorso, con quello che serve per mostrarlo.
class Tappa {
  const Tappa(this.distributore, this.prezzo, this.dove, [this.sosta]);

  final Distributore distributore;
  final Prezzo prezzo;
  final Candidata dove;

  /// Null se non è una delle soste consigliate.
  final Sosta? sosta;
}

/// Il risultato del calcolo.
class Viaggio {
  const Viaggio({
    required this.da,
    required this.a,
    required this.daQui,
    required this.gruppo,
    required this.percorso,
    required this.piano,
    required this.soste,
    required this.convenienti,
    required this.mediaMillesimi,
  });

  final String da, a;

  /// Si parte dalla propria posizione, non da una città.
  final bool daQui;
  final String gruppo;
  final Percorso percorso;

  /// Null se con quel serbatoio un tratto resta scoperto.
  final Piano? piano;
  final List<Tappa> soste;

  /// I meno cari lungo la strada, in ordine di percorso.
  final List<Tappa> convenienti;

  /// Prezzo medio lungo il percorso; null senza distributori.
  final double? mediaMillesimi;

  /// Centesimi risparmiati rispetto a fermarsi dove capita.
  int get risparmio {
    final p = piano, m = mediaMillesimi;
    if (p == null || m == null) return 0;
    return (p.quantita * m / 10).round() - p.centesimi;
  }
}

enum ErroreViaggio { nessunaStrada, guasto }

class ViaggioViewModel extends ChangeNotifier {
  ViaggioViewModel({required this.caricaStrade, required this.adesso});

  final Future<Uint8List> Function() caricaStrade;
  final DateTime Function() adesso;

  static const minutiMassimi = 10.0;
  static const _quantiConvenienti = 6;

  Comune? _partenza, _arrivo;

  /// Null per partire dalla propria posizione.
  Comune? get partenza => _partenza;
  Comune? get arrivo => _arrivo;

  double _livello = 0.5;

  /// Quanto è pieno il serbatoio, da 0 a 1.
  double get livello => _livello;

  bool _inCorso = false;
  bool get inCorso => _inCorso;

  Viaggio? _viaggio;
  Viaggio? get viaggio => _viaggio;

  ErroreViaggio? _errore;
  ErroreViaggio? get errore => _errore;

  int _richiesta = 0;

  set partenza(Comune? v) => _cambia(() => _partenza = v);
  set arrivo(Comune? v) => _cambia(() => _arrivo = v);
  set livello(double v) => _cambia(() => _livello = v);

  /// Cambiata una scelta, il risultato di prima non vale più.
  void azzera() => _cambia(() {});

  void _cambia(void Function() modifica) {
    modifica();
    _richiesta++;
    _inCorso = false;
    _viaggio = null;
    _errore = null;
    notifyListeners();
  }

  /// Consumo prudente quando non è stato indicato, in km con un litro.
  static double consumoStimato(String gruppo) => switch (gruppo) {
    Gruppi.diesel => 17,
    Gruppi.gpl => 11,
    Gruppi.metano => 21,
    _ => 14,
  };

  Future<void> calcola({
    required DatiCarburanti dati,
    required Veicolo veicolo,
    required Punto? posizione,
  }) async {
    final arrivo = _arrivo;
    final da = switch (_partenza) {
      final c? => (lat: c.lat, lon: c.lon),
      null => posizione,
    };
    if (arrivo == null || da == null) return;
    final numero = ++_richiesta;
    _inCorso = true;
    _viaggio = null;
    _errore = null;
    notifyListeners();
    try {
      final ora = adesso();
      final offerte = <int, (Distributore, Prezzo)>{
        for (final d in dati.distributori)
          if (d.prezzoPer(veicolo.gruppo, ora) case final p? when p.valido(ora))
            d.id: (d, p),
      };
      final percorso = await _percorso(
        await caricaStrade(),
        da,
        (lat: arrivo.lat, lon: arrivo.lon),
        [
          for (final (d, _) in offerte.values)
            (id: d.id, lat: d.lat, lon: d.lon, autostrada: d.autostrada),
        ],
      );
      if (numero != _richiesta) return;
      if (percorso == null) {
        _errore = ErroreViaggio.nessunaStrada;
      } else {
        _viaggio = _componi(percorso, offerte, veicolo, arrivo);
      }
    } catch (e) {
      if (numero != _richiesta) return;
      debugPrint('Viaggio non calcolato: $e');
      _errore = ErroreViaggio.guasto;
    }
    _inCorso = false;
    notifyListeners();
  }

  /// Fuori dalla schermata, che altrimenti si bloccherebbe per un attimo.
  static Future<Percorso?> _percorso(
    Uint8List strade,
    Coordinate da,
    Coordinate a,
    List<Fermata> fermate,
  ) => Isolate.run(
    () =>
        ReteStradale(Uint8List.fromList(gzip.decode(strade)))
            .calcola(da, a, fermate, minutiMassimi: minutiMassimi),
  );

  Viaggio _componi(
    Percorso percorso,
    Map<int, (Distributore, Prezzo)> offerte,
    Veicolo veicolo,
    Comune arrivo,
  ) {
    final candidate = [
      for (final f in percorso.fermate)
        Candidata(
          id: f.id,
          millesimi: offerte[f.id]!.$2.millesimi,
          km: f.km,
          kmInPiu: f.kmInPiu,
          minutiInPiu: f.minutiInPiu,
        ),
    ];
    final piano = pianificaSoste(
      candidate: candidate,
      km: percorso.km,
      capacita: veicolo.capacita,
      iniziale: veicolo.capacita * _livello,
      consumo: veicolo.consumo ?? consumoStimato(veicolo.gruppo),
    );
    Tappa tappa(Candidata c, [Sosta? s]) =>
        Tappa(offerte[c.id]!.$1, offerte[c.id]!.$2, c, s);
    final soste = [
      for (final s in piano?.soste ?? const <Sosta>[]) tappa(s.dove, s),
    ];
    final scelte = {for (final s in soste) s.dove.id};
    // Il meno caro di ogni pezzo di strada: i più economici in assoluto
    // sarebbero spesso tutti nella stessa zona.
    final altre = <int, Candidata>{};
    for (final c in candidate) {
      if (scelte.contains(c.id)) continue;
      final pezzo = (c.km / percorso.km * _quantiConvenienti).floor().clamp(
        0,
        _quantiConvenienti - 1,
      );
      final prima = altre[pezzo];
      if (prima == null || c.millesimi < prima.millesimi) altre[pezzo] = c;
    }
    return Viaggio(
      da: _partenza?.nome ?? 'La mia posizione',
      a: arrivo.nome,
      daQui: _partenza == null,
      gruppo: veicolo.gruppo,
      percorso: percorso,
      piano: piano,
      soste: soste,
      convenienti: [for (final c in altre.values) tappa(c)]
        ..sort((a, b) => a.dove.km.compareTo(b.dove.km)),
      mediaMillesimi: candidate.isEmpty
          ? null
          : candidate.fold(0, (s, c) => s + c.millesimi) / candidate.length,
    );
  }
}
