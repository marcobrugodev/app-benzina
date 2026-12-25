import 'package:flutter/widgets.dart';
import 'package:geocoding/geocoding.dart';

import '../domain/comuni.dart';

/// Trova vie e piazze con il servizio già presente nel telefono: gratuito e
/// senza chiavi, ma serve la rete.
class RicercaIndirizzi {
  static const _attesa = Duration(seconds: 10);

  /// Vuoto se non c'è niente; errore se il servizio non risponde.
  Future<List<Luogo>> cerca(String testo) async {
    final servizio = Geocoding(locale: const Locale('it', 'IT'));
    final domanda = '$testo, Italia';
    // Le coordinate e i nomi arrivano da due richieste, nello stesso ordine.
    // Senza rete il servizio di Android può non rispondere mai.
    final (punti, nomi) = await (
      servizio.locationFromAddress(domanda),
      servizio.placemarkFromAddress(domanda),
    ).wait.timeout(_attesa);
    if (punti.length != nomi.length) return const [];
    final trovati = <String, Luogo>{};
    for (final (i, n) in nomi.indexed) {
      if (n.isoCountryCode != 'IT') continue;
      final nome = nomeIndirizzo(
        via: n.thoroughfare,
        numero: n.subThoroughfare,
        altro: n.name,
        comune: n.locality ?? n.subAdministrativeArea,
      );
      if (nome == null) continue;
      trovati.putIfAbsent(
        nome,
        () => Luogo(nome, punti[i].latitude, punti[i].longitude),
      );
    }
    return trovati.values.toList();
  }
}

/// "Via Emilia 10, Modena"; null se è solo una città o l'Italia intera.
String? nomeIndirizzo({
  String? via,
  String? numero,
  String? altro,
  String? comune,
}) {
  String? pieno(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
  final strada = pieno(via), citta = pieno(comune);
  final posto = strada == null
      ? pieno(altro)
      : [strada, ?pieno(numero)].join(' ');
  if (posto == null || posto == 'Italia' || posto == citta) return null;
  return [posto, ?citta].join(', ');
}
