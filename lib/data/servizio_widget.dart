import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../domain/elenco.dart';
import '../domain/formati.dart';
import 'preferenze.dart';

/// Passa i preferiti al riquadro sulla schermata del telefono, che poi si
/// aggiorna da solo (WidgetPreferiti.kt). Per ora solo Android.
class ServizioWidget {
  ServizioWidget(this._preferenze, this._indirizzo, {bool? attivo})
    : _attivo = attivo ?? Platform.isAndroid;

  final Preferenze _preferenze;
  final Uri? _indirizzo;
  final bool _attivo;

  static const massimo = 6;
  static const canale = MethodChannel('app_benzina/widget');

  String? _ultimo;

  Future<void> mostra({
    required String gruppo,
    required DateTime data,
    required List<VoceElenco> voci,
  }) async {
    if (!_attivo) return;
    final testo = jsonEncode({
      'gruppo': gruppo,
      'data': data.toIso8601String().substring(0, 10),
      'indirizzo': _indirizzo?.toString(),
      'righe': [
        for (final v
            in voci
                .where((v) => !(v.risultato?.prezzo.anomalo ?? true))
                .take(massimo))
          {
            'id': v.distributore.id,
            'nome': v.distributore.bandiera.isEmpty
                ? 'Distributore'
                : v.distributore.bandiera,
            'via': testoIndirizzo(
              v.distributore.indirizzo.isEmpty
                  ? v.distributore.comune
                  : v.distributore.indirizzo,
            ),
            'carburante': v.risultato!.prezzo.carburante.nome,
            'self': v.risultato!.prezzo.self,
            'prezzo': v.risultato!.prezzo.millesimi,
            // Minuti in ora italiana, come nei dati del ministero.
            'comunicato': _minuti(v.risultato!.prezzo.comunicato),
          },
      ],
    });
    if (testo == _ultimo) return;
    _ultimo = testo;
    try {
      await _preferenze.salvaWidget(testo);
      await canale.invokeMethod<void>('aggiorna');
    } on PlatformException {
      // Il riquadro si aggiornerà al prossimo giro.
    } on MissingPluginException {
      // Idem.
    }
  }

  static int _minuti(DateTime d) =>
      DateTime.utc(
        d.year,
        d.month,
        d.day,
        d.hour,
        d.minute,
      ).millisecondsSinceEpoch ~/
      60000;
}
