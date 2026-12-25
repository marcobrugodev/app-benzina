import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/segnalazioni.dart';
import 'archivio_segnalazioni.dart';
import 'preferenze.dart';

/// Segnalazioni condivise, su Cloud Firestore.
///
/// Usa le API web invece delle librerie Firebase: bastano tre chiamate, e
/// l'app resta leggera e senza raccolta di dati in più.
class SegnalazioniFirebase implements ArchivioSegnalazioni {
  SegnalazioniFirebase(
    this._preferenze, {
    required String progetto,
    required this._chiave,
    http.Client? client,
    this.adesso = DateTime.now,
  }) : _documenti = 'projects/$progetto/databases/(default)/documents',
       _client = client ?? http.Client();

  static const _attesa = Duration(seconds: 10);
  static const _aPosto = 'aPosto';

  /// La privacy promette la cancellazione entro 12 mesi. Le regole del
  /// database la permettono a tutti dopo 330 giorni: qui un po' di margine.
  static const _conservazione = Duration(days: 335);
  static const _ogniQuanto = Duration(days: 7);

  final Preferenze _preferenze;
  final String _chiave, _documenti;
  final http.Client _client;
  final DateTime Function() adesso;

  String? _gettone;
  DateTime? _scadenza;
  Future<String>? _accesso;

  /// Vuoto finché non si è entrati la prima volta.
  @override
  String get io => _preferenze.codiceAnonimo ?? '';

  @override
  bool get diProva => false;

  @override
  Future<List<Segnalazione>> leggi(int distributore) async {
    final righe = await _firestore('runQuery', {
      'structuredQuery': {
        'from': [
          {'collectionId': 'segnalazioni'},
        ],
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': 'distributore'},
            'op': 'EQUAL',
            'value': {'integerValue': '$distributore'},
          },
        },
        'limit': 100,
      },
    }) as List;
    unawaited(_pulisci());
    return [
      for (final r in righe)
        if (r case {'document': {'fields': final Map<String, dynamic> campi}})
          ?_segnalazione(campi),
    ];
  }

  /// Cancella un po' di segnalazioni scadute, di chiunque siano: il piano
  /// gratuito di Firestore non lo fa da solo. Se non riesce si riprova la
  /// settimana dopo; chi usa l'app non se ne accorge.
  Future<void> _pulisci() async {
    final ora = adesso();
    final ultima = DateTime.fromMillisecondsSinceEpoch(
      _preferenze.ultimaPulizia,
    );
    if (ora.difference(ultima).abs() < _ogniQuanto) return;
    _preferenze.ultimaPulizia = ora.millisecondsSinceEpoch;
    try {
      final limite = ora.subtract(_conservazione).toUtc().toIso8601String();
      final righe = await _firestore('runQuery', {
        'structuredQuery': {
          'from': [
            {'collectionId': 'segnalazioni'},
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': 'quando'},
              'op': 'LESS_THAN',
              'value': {'timestampValue': limite},
            },
          },
          'limit': 50,
        },
      }) as List;
      final scadute = [
        for (final r in righe)
          if (r case {'document': {'name': final String nome}})
            {'delete': nome},
      ];
      if (scadute.isNotEmpty) await _firestore('commit', {'writes': scadute});
    } on Object {
      return;
    }
  }

  static Segnalazione? _segnalazione(Map<String, dynamic> campi) {
    if (campi case {
      'autore': {'stringValue': final String autore},
      'problema': {'stringValue': final String nome},
      'quando': {'timestampValue': final String quando},
    }) {
      final problema = Problema.values.where((p) => p.name == nome).firstOrNull;
      // Un tipo aggiunto in futuro: questa versione non saprebbe mostrarlo.
      if (problema == null && nome != _aPosto) return null;
      return Segnalazione(
        autore: autore,
        problema: problema,
        quando: DateTime.parse(quando).toLocal(),
      );
    }
    return null;
  }

  @override
  Future<void> scrivi(int distributore, Problema? problema) async {
    await _entra();
    await _firestore('commit', {
      'writes': [
        {
          'update': {
            'name': _nome(distributore),
            'fields': {
              'distributore': {'integerValue': '$distributore'},
              'autore': {'stringValue': io},
              'problema': {'stringValue': problema?.name ?? _aPosto},
            },
          },
          // L'ora la mette il server: quella del telefono può essere sbagliata.
          'updateTransforms': [
            {'fieldPath': 'quando', 'setToServerValue': 'REQUEST_TIME'},
          ],
        },
      ],
    });
  }

  @override
  Future<void> annulla(int distributore) async {
    await _entra();
    await _firestore('commit', {
      'writes': [
        {'delete': _nome(distributore)},
      ],
    });
  }

  String _nome(int distributore) =>
      '$_documenti/segnalazioni/${distributore}_$io';

  Future<Object?> _firestore(String azione, Object corpo) async {
    final gettone = await _entra();
    return _chiama(
      Uri.parse('https://firestore.googleapis.com/v1/$_documenti:$azione'),
      corpo,
      gettone: gettone,
    );
  }

  /// Accesso anonimo, uno solo anche con più richieste insieme.
  Future<String> _entra() {
    final g = _gettone, s = _scadenza;
    if (g != null && s != null && adesso().isBefore(s)) return Future.value(g);
    return _accesso ??= _nuovoGettone().whenComplete(() => _accesso = null);
  }

  Future<String> _nuovoGettone() async {
    final rinnovo = _preferenze.rinnovoAnonimo;
    if (rinnovo != null) {
      try {
        final r = await _chiama(
          Uri.https('securetoken.googleapis.com', '/v1/token'),
          {'grant_type': 'refresh_token', 'refresh_token': rinnovo},
        );
        if (r case {
          'id_token': final String gettone,
          'refresh_token': final String nuovo,
          'user_id': final String codice,
          'expires_in': final String durata,
        }) {
          return _ricorda(gettone, nuovo, codice, durata);
        }
      } on ErroreServizio catch (e) {
        // Codice non più valido: se ne prende un altro. Gli altri errori
        // passano, per non perdere le segnalazioni già fatte.
        if (e.stato != 400) rethrow;
      }
    }
    final r = await _chiama(
      Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:signUp'),
      {'returnSecureToken': true},
    );
    if (r case {
      'idToken': final String gettone,
      'refreshToken': final String nuovo,
      'localId': final String codice,
      'expiresIn': final String durata,
    }) {
      return _ricorda(gettone, nuovo, codice, durata);
    }
    throw const FormatException('Risposta di accesso inattesa');
  }

  String _ricorda(
    String gettone,
    String rinnovo,
    String codice,
    String durata,
  ) {
    _preferenze
      ..rinnovoAnonimo = rinnovo
      ..codiceAnonimo = codice;
    // Cinque minuti di margine sulla scadenza.
    _scadenza = adesso().add(Duration(seconds: int.parse(durata) - 300));
    return _gettone = gettone;
  }

  Future<Object?> _chiama(
    Uri indirizzo,
    Object corpo, {
    String? gettone,
  }) async {
    final r = await _client
        .post(
          indirizzo,
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': _chiave,
            if (gettone != null) 'Authorization': 'Bearer $gettone',
          },
          body: jsonEncode(corpo),
        )
        .timeout(_attesa);
    if (r.statusCode == 401) _gettone = null;
    if (r.statusCode != 200) throw ErroreServizio(r.statusCode);
    return jsonDecode(utf8.decode(r.bodyBytes));
  }
}

class ErroreServizio implements Exception {
  const ErroreServizio(this.stato);
  final int stato;
  @override
  String toString() => 'ErroreServizio($stato)';
}
