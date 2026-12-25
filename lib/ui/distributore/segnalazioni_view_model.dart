import 'package:flutter/foundation.dart';

import '../../data/archivio_segnalazioni.dart';
import '../../data/servizio_posizione.dart';
import '../../domain/confronto.dart';
import '../../domain/modelli.dart';
import '../../domain/segnalazioni.dart';

enum EsitoInvio { inviata, lontano, senzaPosizione, errore }

/// Le segnalazioni del distributore aperto.
class SegnalazioniViewModel extends ChangeNotifier {
  SegnalazioniViewModel({
    required this.archivio,
    required this.trovaPosizione,
    required this.adesso,
  });

  final ArchivioSegnalazioni archivio;
  final Future<Punto?> Function() trovaPosizione;
  final DateTime Function() adesso;

  /// Le coordinate del ministero non sono sempre precise.
  static const distanzaMassimaKm = 0.5;

  Distributore? _aperto;
  List<Avviso> _avvisi = const [];
  List<Avviso> get avvisi => _avvisi;

  bool _invio = false;
  bool get invioInCorso => _invio;

  bool _chiuso = false;

  Future<void> apri(Distributore? d) async {
    if (d?.id == _aperto?.id) return;
    _aperto = d;
    _avvisi = const [];
    _avvisa();
    if (d != null) await _leggi(d);
  }

  Future<void> _leggi(Distributore d) async {
    try {
      final tutte = await archivio.leggi(d.id);
      // Nel frattempo se n'è aperto un altro.
      if (_aperto?.id != d.id) return;
      _avvisi = riassumi(tutte, io: archivio.io, adesso: adesso());
      _avvisa();
    } catch (e) {
      // Senza rete il distributore si vede lo stesso, solo senza avvisi.
      debugPrint('Segnalazioni non lette: $e');
    }
  }

  /// [problema] null: "ora è a posto".
  Future<EsitoInvio> segnala(Problema? problema) => _invia((d) async {
    if (!archivio.diProva) {
      final p = await trovaPosizione();
      if (p == null) return EsitoInvio.senzaPosizione;
      if (distanzaKm(p.lat, p.lon, d.lat, d.lon) > distanzaMassimaKm) {
        return EsitoInvio.lontano;
      }
    }
    await archivio.scrivi(d.id, problema);
    return EsitoInvio.inviata;
  });

  /// Ci si può ripensare anche da lontano.
  Future<EsitoInvio> annulla() => _invia((d) async {
    await archivio.annulla(d.id);
    return EsitoInvio.inviata;
  });

  Future<EsitoInvio> _invia(
    Future<EsitoInvio> Function(Distributore) azione,
  ) async {
    final d = _aperto;
    if (d == null || _invio) return EsitoInvio.errore;
    _invio = true;
    _avvisa();
    try {
      final esito = await azione(d);
      if (esito == EsitoInvio.inviata) await _leggi(d);
      return esito;
    } catch (e) {
      debugPrint('Segnalazione non inviata: $e');
      return EsitoInvio.errore;
    } finally {
      _invio = false;
      _avvisa();
    }
  }

  void _avvisa() {
    if (!_chiuso) notifyListeners();
  }

  @override
  void dispose() {
    _chiuso = true;
    super.dispose();
  }
}
