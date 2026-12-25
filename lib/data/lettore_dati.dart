import 'dart:convert';

import '../domain/modelli.dart';

const formatoSupportato = 1;

/// Legge dati.json prodotto da strumenti/dati/prepara_dati.py.
/// Solleva [FormatException] se il contenuto non è valido.
DatiCarburanti leggiDati(List<int> byte) {
  try {
    final radice = jsonDecode(utf8.decode(byte)) as Map<String, dynamic>;
    if (radice['formato'] != formatoSupportato) {
      throw FormatException('Formato non supportato: ${radice['formato']}');
    }
    final carburanti = [
      for (final c in radice['carburanti'] as List)
        Carburante(nome: c[0] as String, gruppo: c[2] as String),
    ];
    final distributori = [
      for (final i in radice['impianti'] as List)
        Distributore(
          id: i[0] as int,
          bandiera: i[1] as String,
          nome: i[2] as String,
          indirizzo: i[3] as String,
          comune: i[4] as String,
          provincia: i[5] as String,
          lat: (i[6] as num).toDouble(),
          lon: (i[7] as num).toDouble(),
          autostrada: i[8] == 1,
          prezzi: [
            for (final p in i[9] as List)
              Prezzo(
                carburante: carburanti[p[0] as int],
                self: (p[1] as int) & 1 != 0,
                anomalo: (p[1] as int) & 2 != 0,
                millesimi: p[2] as int,
                comunicato: _oraItaliana(p[3] as int),
              ),
          ],
        ),
    ];
    if (distributori.isEmpty) throw const FormatException('Nessun impianto');
    return DatiCarburanti(
      data: DateTime.parse(radice['data'] as String),
      distributori: distributori,
    );
  } on FormatException {
    rethrow;
  } catch (e) {
    // Campi mancanti o di tipo sbagliato.
    throw FormatException('Dati illeggibili: $e');
  }
}

/// I minuti contano l'ora italiana "da orologio": si riportano gli stessi
/// numeri in un orario locale, senza conversioni di fuso.
DateTime _oraItaliana(int minuti) {
  final u = DateTime.fromMillisecondsSinceEpoch(minuti * 60000, isUtc: true);
  return DateTime(u.year, u.month, u.day, u.hour, u.minute);
}

/// Contenuto di versione.json.
class VersioneDati {
  const VersioneDati({required this.data, required this.sha256});

  factory VersioneDati.daJson(String testo) {
    try {
      final m = jsonDecode(testo) as Map<String, dynamic>;
      if (m['formato'] != formatoSupportato) {
        throw FormatException('Formato non supportato: ${m['formato']}');
      }
      return VersioneDati(
        data: m['data'] as String,
        sha256: m['sha256'] as String,
      );
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Versione illeggibile: $e');
    }
  }

  /// AAAA-MM-GG: si confronta anche come testo.
  final String data;
  final String sha256;
}
