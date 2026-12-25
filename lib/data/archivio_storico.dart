import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/storico.dart';

/// Prezzi passati, preparati ogni giorno da strumenti/dati/storico.py.
/// Si scarica solo il pezzo che contiene il distributore aperto.
class ArchivioStorico {
  ArchivioStorico(this.indirizzo, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri indirizzo;
  final http.Client _client;

  static const pezzi = 500;
  static const attesa = Duration(seconds: 15);
  final _letti = <int, Storico>{};

  /// Solleva un'eccezione se manca la rete o i dati non sono validi.
  Future<Storico> leggi(int id) async {
    final gia = _letti[id];
    if (gia != null) return gia;
    final r = await _client
        .get(indirizzo.resolve('storico/${id % pezzi}.json'))
        .timeout(attesa);
    if (r.statusCode != 200) {
      throw http.ClientException('Risposta ${r.statusCode}');
    }
    return _letti[id] = leggiStorico(utf8.decode(r.bodyBytes), id);
  }
}

Storico leggiStorico(String testo, int id) {
  try {
    final m = jsonDecode(testo) as Map<String, dynamic>;
    if (m['formato'] != 1) throw const FormatException('Formato sconosciuto');
    final giorni = [
      for (final g in m['giorni'] as List) (g[0] as int, g[1] as int),
    ];
    final serie = (m['impianti'] as Map)['$id'] as List? ?? const [];
    return Storico([
      for (final s in serie)
        SerieStorica(
          carburante: s[0] as String,
          self: s[1] == 1,
          tratti: _tratti((s[2] as List).cast<int>(), giorni),
        ),
    ]);
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('Storico illeggibile: $e');
  }
}

/// [cambi]: giorno, prezzo, giorno, prezzo... con 0 per "non venduto".
List<List<PuntoPrezzo>> _tratti(List<int> cambi, List<(int, int)> giorni) {
  final tratti = <List<PuntoPrezzo>>[];
  for (final (primo, ultimo) in giorni) {
    var corrente = <PuntoPrezzo>[];
    void chiudi(int g) {
      if (corrente.isEmpty) return;
      if (corrente.last.giorno != _data(g)) {
        corrente.add((giorno: _data(g), millesimi: corrente.last.millesimi));
      }
      tratti.add(corrente);
      corrente = [];
    }

    var prima = 0;
    for (var i = 0; i < cambi.length; i += 2) {
      if (cambi[i] <= primo) prima = cambi[i + 1];
    }
    if (prima > 0) corrente.add((giorno: _data(primo), millesimi: prima));
    for (var i = 0; i < cambi.length; i += 2) {
      final g = cambi[i], p = cambi[i + 1];
      if (g <= primo || g > ultimo) continue;
      if (p == 0) {
        chiudi(g - 1);
      } else {
        corrente.add((giorno: _data(g), millesimi: p));
      }
    }
    chiudi(ultimo);
  }
  return tratti;
}

/// In UTC: contando i giorni l'ora legale non deve spostare niente.
DateTime _data(int giorno) => DateTime.utc(1970, 1, 1 + giorno);
