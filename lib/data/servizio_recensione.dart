import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';

import 'preferenze.dart';

/// Chiede una recensione di rado, e solo a chi l'app la usa davvero.
///
/// Sceglie il momento; se mostrare la finestra lo decide poi lo store, che
/// non dice com'è andata.
class ServizioRecensione {
  ServizioRecensione(
    this._preferenze, {
    this.adesso = DateTime.now,
    Future<void> Function()? chiedi,
  }) : _chiedi = chiedi ?? _finestraStore;

  static const aperture = 5, giorniDiUso = 3;
  static const giorniTraRichieste = 120, richiesteMassime = 3;

  /// Riaperta dopo così tanto, vale come una nuova apertura.
  static const _pausa = Duration(minutes: 30);

  final Preferenze _preferenze;
  final DateTime Function() adesso;
  final Future<void> Function() _chiedi;
  DateTime? _uscita;

  void apertura() {
    _preferenze.primaApertura ??= adesso();
    _preferenze.aperture++;
  }

  void uscita() => _uscita = adesso();

  void ritorno() {
    final u = _uscita;
    if (u != null && adesso().difference(u) >= _pausa) apertura();
    _uscita = null;
  }

  bool get eMomento {
    final prima = _preferenze.primaApertura;
    final ultima = _preferenze.ultimaRecensione;
    return prima != null &&
        _preferenze.aperture >= aperture &&
        adesso().difference(prima).inDays >= giorniDiUso &&
        _preferenze.richiesteRecensione < richiesteMassime &&
        (ultima == null ||
            adesso().difference(ultima).inDays >= giorniTraRichieste);
  }

  Future<void> forseChiedi() async {
    if (!eMomento) return;
    _preferenze.ultimaRecensione = adesso();
    _preferenze.richiesteRecensione++;
    try {
      await _chiedi();
    } catch (e) {
      debugPrint('Recensione non richiesta: $e');
    }
  }

  static Future<void> _finestraStore() async {
    final store = InAppReview.instance;
    if (await store.isAvailable()) await store.requestReview();
  }

  /// Apre la pagina dell'app: qui l'ha chiesto l'utente.
  static Future<void> apriStore() => InAppReview.instance.openStoreListing();
}
