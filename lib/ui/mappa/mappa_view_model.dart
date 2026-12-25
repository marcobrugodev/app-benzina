import 'package:flutter/foundation.dart';

import '../../data/archivio_dati.dart';
import '../../data/preferenze.dart';
import '../../data/servizio_posizione.dart';
import '../../domain/comuni.dart';
import '../../domain/confronto.dart';
import '../../domain/modelli.dart';

enum StatoDati { caricamento, pronti, errore }

class MappaViewModel extends ChangeNotifier {
  MappaViewModel({
    required this.archivio,
    required this.preferenze,
    required this.servizioPosizione,
    this.adesso = DateTime.now,
  }) : _gruppo = preferenze.gruppo;

  final ArchivioDati archivio;
  final Preferenze preferenze;
  final ServizioPosizione servizioPosizione;
  final DateTime Function() adesso;

  static const intervalloAggiornamento = Duration(hours: 1);

  StatoDati _stato = StatoDati.caricamento;
  StatoDati get stato => _stato;

  DatiCarburanti? _dati;
  DatiCarburanti? get dati => _dati;

  Confronto? _confronto;
  Confronto? get confronto => _confronto;

  ElencoComuni? _comuni;
  ElencoComuni? get comuni => _comuni;

  List<String> _altri = const [];
  List<String> get altriGruppi => _altri;

  String _gruppo;
  String get gruppo => _gruppo;

  Distributore? _selezionato;
  Distributore? get selezionato => _selezionato;

  Punto? _posizione;
  Punto? get posizione => _posizione;

  EsitoPosizione? _esitoPosizione;
  EsitoPosizione? get esitoPosizione => _esitoPosizione;

  bool _aggiornamentoFallito = false;

  /// I dati mostrati sono gli ultimi salvati perché la rete non risponde.
  bool get aggiornamentoFallito => _aggiornamentoFallito;

  DateTime? _ultimoControllo;
  bool _controlloInCorso = false;

  Future<void> avvia() async {
    _stato = StatoDati.caricamento;
    notifyListeners();
    try {
      _imposta(await archivio.caricaLocali());
    } catch (_) {
      _stato = StatoDati.errore;
      notifyListeners();
    }
    await aggiorna();
  }

  /// Da chiamare anche quando l'app torna in primo piano.
  Future<void> aggiorna() async {
    final ultimo = _ultimoControllo;
    if (_controlloInCorso ||
        (ultimo != null &&
            adesso().difference(ultimo) < intervalloAggiornamento)) {
      return;
    }
    _controlloInCorso = true;
    try {
      final nuovi = await archivio.aggiorna();
      _ultimoControllo = adesso();
      _aggiornamentoFallito = false;
      if (nuovi != null) {
        _imposta(nuovi);
      } else {
        notifyListeners();
      }
    } catch (_) {
      _aggiornamentoFallito = true;
      notifyListeners();
    } finally {
      _controlloInCorso = false;
    }
  }

  void _imposta(DatiCarburanti dati) {
    _dati = dati;
    _comuni = ElencoComuni(dati.distributori);
    _altri = dati.altriGruppi;
    if (!Gruppi.principali.contains(_gruppo) && !_altri.contains(_gruppo)) {
      _gruppo = Gruppi.benzina;
    }
    final id = _selezionato?.id;
    _selezionato = id == null
        ? null
        : dati.distributori.where((d) => d.id == id).firstOrNull;
    _stato = StatoDati.pronti;
    _ricalcola();
  }

  void _ricalcola() {
    final dati = _dati;
    if (dati != null) {
      _confronto = Confronto(
        distributori: dati.distributori,
        gruppo: _gruppo,
        adesso: adesso(),
      );
    }
    notifyListeners();
  }

  void scegliGruppo(String gruppo) {
    if (gruppo == _gruppo) return;
    preferenze.gruppo = _gruppo = gruppo;
    _ricalcola();
  }

  void seleziona(Distributore? d) {
    if (d?.id == _selezionato?.id) return;
    _selezionato = d;
    notifyListeners();
  }

  Future<Punto?> trovaPosizione() async {
    final (esito, punto) = await servizioPosizione.trova();
    _esitoPosizione = esito;
    _posizione = punto ?? _posizione;
    notifyListeners();
    return punto;
  }
}
