import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../domain/modelli.dart';
import 'lettore_dati.dart';

/// Unica fonte dei dati per l'app: ultimi salvati, copia iniziale inclusa
/// nell'app e aggiornamenti da GitHub Pages.
class ArchivioDati {
  ArchivioDati({
    required this.cartella,
    required this.copiaIniziale,
    required this.indirizzo,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final Directory cartella;

  /// dati.json compresso (gzip) distribuito insieme all'app.
  final Future<List<int>> Function() copiaIniziale;

  /// Cartella online con versione.json e dati.json; null se non configurata.
  final Uri? indirizzo;
  final http.Client _client;

  static const attesaVersione = Duration(seconds: 15);
  static const attesaDati = Duration(seconds: 90);

  File get _file => File('${cartella.path}/dati.json');

  DatiCarburanti? _correnti;
  String? _impronta;

  /// Dati disponibili subito, senza rete: i più recenti tra quelli salvati e
  /// quelli inclusi nell'app.
  Future<DatiCarburanti> caricaLocali() async {
    final salvati = await _provaSalvati();
    final iniziali = await _provaIniziali();
    final scelti = switch ((salvati, iniziali)) {
      (final s?, final i?) => i.$1.data.isAfter(s.$1.data) ? i : s,
      (final s?, null) => s,
      (null, final i?) => i,
      (null, null) => throw const FormatException('Nessun dato disponibile'),
    };
    _impronta = scelti.$2;
    return _correnti = scelti.$1;
  }

  Future<(DatiCarburanti, String)?> _provaSalvati() async {
    try {
      if (!await _file.exists()) return null;
      return await _interpreta(await _file.readAsBytes());
    } catch (_) {
      return null; // File rovinato: si usa la copia iniziale.
    }
  }

  Future<(DatiCarburanti, String)?> _provaIniziali() async {
    try {
      return await _interpreta(gzip.decode(await copiaIniziale()));
    } catch (_) {
      return null;
    }
  }

  // Fuori dal filo principale: oltre 4 MB di testo bloccherebbero l'interfaccia.
  static Future<(DatiCarburanti, String)> _interpreta(List<int> byte) =>
      Isolate.run(() => (leggiDati(byte), sha256.convert(byte).toString()));

  /// Scarica i dati solo se online ce ne sono di più nuovi.
  /// Restituisce null se quelli presenti sono già aggiornati.
  /// Solleva un'eccezione se la rete manca o i dati online non sono validi:
  /// in quel caso quelli salvati restano intatti.
  Future<DatiCarburanti?> aggiorna() async {
    final base = indirizzo;
    if (base == null) return null;
    final v = await _client
        .get(base.resolve('versione.json'))
        .timeout(attesaVersione);
    _controlla(v);
    final versione = VersioneDati.daJson(utf8.decode(v.bodyBytes));
    final attuali = _correnti;
    if (versione.sha256 == _impronta ||
        (attuali != null &&
            DateTime.parse(versione.data).isBefore(attuali.data))) {
      return null;
    }

    final d = await _client.get(base.resolve('dati.json')).timeout(attesaDati);
    _controlla(d);
    final (nuovi, impronta) = await _interpreta(d.bodyBytes);
    if (impronta != versione.sha256) {
      throw const FormatException('Scaricamento incompleto');
    }
    // Prima un file provvisorio, poi il cambio di nome: se l'app si chiude a
    // metà scrittura i dati vecchi restano utilizzabili.
    final provvisorio = File('${_file.path}.nuovo');
    await provvisorio.writeAsBytes(d.bodyBytes, flush: true);
    await provvisorio.rename(_file.path);
    _impronta = impronta;
    return _correnti = nuovi;
  }

  static void _controlla(http.Response r) {
    if (r.statusCode != 200) {
      throw HttpException('Risposta ${r.statusCode}', uri: r.request?.url);
    }
  }
}
