import 'package:flutter/foundation.dart';

import '../../data/preferenze.dart';
import '../../domain/veicolo.dart';

class ImpostazioniViewModel extends ChangeNotifier {
  ImpostazioniViewModel(this._preferenze)
    : _tema = _preferenze.tema,
      _navigatore = _preferenze.navigatore,
      _veicoli = _preferenze.veicoli,
      _inUso = _preferenze.veicoloInUso;

  final Preferenze _preferenze;

  Tema _tema;
  Tema get tema => _tema;
  set tema(Tema v) {
    _preferenze.tema = _tema = v;
    notifyListeners();
  }

  Navigatore _navigatore;
  Navigatore get navigatore => _navigatore;
  set navigatore(Navigatore v) {
    _preferenze.navigatore = _navigatore = v;
    notifyListeners();
  }

  List<Veicolo> _veicoli;
  List<Veicolo> get veicoli => _veicoli;

  int _inUso;

  /// Posizione del veicolo in uso; il primo se quella salvata non esiste più.
  int get inUso => _inUso < _veicoli.length ? _inUso : 0;

  /// Il veicolo in uso, per il costo del pieno.
  Veicolo? get veicolo => _veicoli.isEmpty ? null : _veicoli[inUso];

  void usa(int posizione) {
    _preferenze.veicoloInUso = _inUso = posizione;
    notifyListeners();
  }

  /// Sostituisce il veicolo in [posizione], o ne aggiunge uno e lo usa.
  void salvaVeicolo(Veicolo v, {int? posizione}) {
    if (posizione == null) {
      _imposta([..._veicoli, v], _veicoli.length);
    } else {
      _imposta([..._veicoli]..[posizione] = v, inUso);
    }
  }

  void togliVeicolo(int posizione) {
    final prima = inUso;
    _imposta(
      [..._veicoli]..removeAt(posizione),
      posizione < prima
          ? prima - 1
          : posizione == prima
          ? 0
          : prima,
    );
  }

  void _imposta(List<Veicolo> veicoli, int inUso) {
    _preferenze.veicoli = _veicoli = veicoli;
    _preferenze.veicoloInUso = _inUso = inUso;
    notifyListeners();
  }
}
