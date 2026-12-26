import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'preferenze.dart';

/// Aggiornamento obbligatorio, deciso su Firebase: se in config/app il numero
/// "versioneMinima" supera quello dell'app, si può solo aggiornare.
class ControlloVersione extends ChangeNotifier {
  ControlloVersione(
    this._preferenze, {
    required String progetto,
    required this._chiave,
    required this.versione,
    http.Client? client,
    this.adesso = DateTime.now,
  }) : _indirizzo = Uri.https(
         'firestore.googleapis.com',
         '/v1/projects/$progetto/databases/(default)/documents/config/app',
       ),
       _client = client ?? http.Client();

  static const _ogniQuanto = Duration(hours: 1);
  static const _attesa = Duration(seconds: 10);

  final Preferenze _preferenze;
  final String _chiave;
  final Uri _indirizzo;
  final http.Client _client;
  final DateTime Function() adesso;

  /// Il numero dopo il + in pubspec.yaml.
  final int versione;

  DateTime? _ultimo;

  /// Vale anche senza rete: si ricorda l'ultima risposta di Firebase.
  bool get daAggiornare => _preferenze.versioneMinima > versione;

  /// Se è bloccata controlla sempre, così si sblocca appena cambia il numero.
  Future<void> controlla() async {
    final ora = adesso(), ultimo = _ultimo;
    if (!daAggiornare &&
        ultimo != null &&
        ora.difference(ultimo).abs() < _ogniQuanto) {
      return;
    }
    _ultimo = ora;
    try {
      final r = await _client
          .get(_indirizzo, headers: {'X-Goog-Api-Key': _chiave})
          .timeout(_attesa);
      final minima = switch (r.statusCode) {
        200 => _leggi(jsonDecode(utf8.decode(r.bodyBytes))),
        // Documento mai creato o tolto: nessun obbligo.
        404 => 0,
        final altro => throw http.ClientException('Risposta $altro'),
      };
      if (minima == _preferenze.versioneMinima) return;
      _preferenze.versioneMinima = minima;
      notifyListeners();
    } on Object catch (e) {
      // Si riprova alla prossima apertura.
      _ultimo = null;
      debugPrint('Versione minima non letta: $e');
    }
  }

  /// Nella console si può scegliere per sbaglio "stringa" al posto di
  /// "numero": va bene lo stesso. Un valore illeggibile non blocca nessuno.
  static int _leggi(Object? risposta) {
    if (risposta case {
      'fields': {'versioneMinima': final Map<String, dynamic> campo},
    }) {
      return num.tryParse('${campo.values.firstOrNull}'.trim())?.toInt() ?? 0;
    }
    return 0;
  }
}
