/// Prezzi passati di un distributore.
library;

typedef PuntoPrezzo = ({DateTime giorno, int millesimi});

typedef LeggiStorico = Future<Storico> Function(int id);

/// Come è cambiato il prezzo di un carburante, self o servito.
class SerieStorica {
  const SerieStorica({
    required this.carburante,
    required this.self,
    required this.tratti,
  });

  final String carburante;
  final bool self;

  /// Periodi continui: tra uno e l'altro il prezzo non si conosce. Ogni
  /// tratto ha i cambi di prezzo e finisce con l'ultimo giorno coperto.
  final List<List<PuntoPrezzo>> tratti;

  Iterable<PuntoPrezzo> get punti => tratti.expand((t) => t);

  /// Il prezzo in un giorno; null se quel giorno manca.
  int? prezzo(DateTime giorno) {
    for (final t in tratti) {
      if (giorno.isBefore(t.first.giorno) || giorno.isAfter(t.last.giorno)) {
        continue;
      }
      return t.lastWhere((p) => !p.giorno.isAfter(giorno)).millesimi;
    }
    return null;
  }
}

class Storico {
  const Storico(this.serie);

  final List<SerieStorica> serie;

  SerieStorica? di(String carburante, {required bool self}) => serie
      .where((s) => s.carburante == carburante && s.self == self)
      .firstOrNull;
}
