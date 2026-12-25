/// Che cosa può non andare in un distributore, e per quanto vale saperlo.
enum Problema {
  prezzo('Il prezzo è diverso', 'Prezzo diverso', Duration(days: 2)),
  chiusa('È chiuso', 'Chiuso', Duration(days: 2)),
  senzaCarburante('Non ha carburante', 'Senza carburante', Duration(days: 1)),
  disuso('È in disuso', 'In disuso', Duration(days: 60));

  const Problema(this.scelta, this.titolo, this.durata);

  /// Come si legge quando lo si segnala e quando lo si mostra.
  final String scelta, titolo;
  final Duration durata;
}

/// Quello che una persona dice di un distributore. Ne vale una a testa: una
/// nuova prende il posto della precedente.
class Segnalazione {
  const Segnalazione({
    required this.autore,
    required this.problema,
    required this.quando,
  });

  /// Codice casuale, non dice chi è.
  final String autore;

  /// Null: "ora è a posto".
  final Problema? problema;
  final DateTime quando;
}

/// Un problema ancora attuale, riassunto da più segnalazioni.
class Avviso {
  const Avviso({
    required this.problema,
    required this.persone,
    required this.ultima,
    required this.confermato,
    required this.mio,
  });

  final Problema problema;
  final int persone;
  final DateTime ultima;

  /// Lo dicono almeno due persone, tolte quelle che poi l'hanno smentito.
  final bool confermato;

  /// Tra chi l'ha segnalato c'è chi sta guardando.
  final bool mio;
}

/// Gli avvisi da mostrare, prima quelli confermati e più recenti.
List<Avviso> riassumi(
  Iterable<Segnalazione> tutte, {
  required String io,
  required DateTime adesso,
}) {
  final perAutore = <String, Segnalazione>{};
  for (final s in tutte) {
    final altra = perAutore[s.autore];
    if (altra == null || s.quando.isAfter(altra.quando)) {
      perAutore[s.autore] = s;
    }
  }
  final avvisi = <Avviso>[];
  for (final p in Problema.values) {
    final attive = [
      for (final s in perAutore.values)
        if (s.problema == p && adesso.difference(s.quando) < p.durata) s,
    ];
    if (attive.isEmpty) continue;
    final ultima = attive
        .map((s) => s.quando)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final smentite = perAutore.values
        .where((s) => s.problema == null && s.quando.isAfter(ultima))
        .length;
    final saldo = attive.length - smentite;
    if (saldo <= 0) continue;
    avvisi.add(
      Avviso(
        problema: p,
        persone: attive.length,
        ultima: ultima,
        confermato: saldo >= 2,
        mio: attive.any((s) => s.autore == io),
      ),
    );
  }
  return avvisi..sort(
    (a, b) => a.confermato != b.confermato
        ? (a.confermato ? -1 : 1)
        : b.ultima.compareTo(a.ultima),
  );
}
