import 'package:flutter/foundation.dart';

import '../../data/preferenze.dart';
import '../../domain/veicolo.dart';

class ImpostazioniViewModel extends ChangeNotifier {
  ImpostazioniViewModel(this._preferenze)
    : _tema = _preferenze.tema,
      _navigatore = _preferenze.navigatore,
      _veicolo = _preferenze.veicolo;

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

  Veicolo? _veicolo;
  Veicolo? get veicolo => _veicolo;
  set veicolo(Veicolo? v) {
    _preferenze.veicolo = _veicolo = v;
    notifyListeners();
  }
}
