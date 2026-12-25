/// Dati di base dell'app: carburanti, prezzi, distributori.
library;

/// Gruppi di prodotti confrontabili tra loro, come scritti in dati.json.
abstract final class Gruppi {
  static const benzina = 'Benzina';
  static const diesel = 'Diesel';
  static const gpl = 'GPL';
  static const metano = 'Metano';
  static const ottani100 = '100 ottani';
  static const gnl = 'GNL';

  /// Tasti sempre visibili sopra la mappa, in ordine.
  static const principali = [benzina, diesel, gpl, metano, ottani100];

  /// Prodotti che vanno nello stesso serbatoio, oltre a quello normale.
  static const _varianti = {
    benzina: {ottani100, 'Benzina speciale'},
    diesel: {'Diesel speciale', 'Gasolio invernale', 'HVO'},
  };

  /// Se [gruppo] va bene per un veicolo che usa [delVeicolo].
  static bool adatto(String gruppo, String delVeicolo) =>
      gruppo == delVeicolo ||
      (_varianti[delVeicolo]?.contains(gruppo) ?? false);

  /// Metano e GNL si vendono al chilo, gli altri al litro.
  static bool alChilo(String gruppo) => gruppo == metano || gruppo == gnl;

  static String unita(String gruppo) => alChilo(gruppo) ? '€/kg' : '€/L';
}

class Carburante {
  const Carburante({required this.nome, required this.gruppo});

  /// Nome commerciale, ad esempio "Blue Super".
  final String nome;

  /// Prodotti confrontabili, ad esempio "100 ottani".
  final String gruppo;
}

class Prezzo {
  const Prezzo({
    required this.carburante,
    required this.self,
    required this.millesimi,
    required this.comunicato,
    this.anomalo = false,
  });

  final Carburante carburante;
  final bool self;

  /// Prezzo in millesimi di euro (1,799 € = 1799): interi, senza errori
  /// di arrotondamento nei confronti.
  final int millesimi;

  /// Quando il gestore ha comunicato il prezzo, in ora italiana.
  final DateTime comunicato;

  /// Prezzo palesemente sbagliato nel file (es. 8,888 €).
  final bool anomalo;

  static const etaMassima = Duration(days: 8);

  bool vecchio(DateTime adesso) => adesso.difference(comunicato) > etaMassima;

  /// Può entrare nella media e ricevere un colore.
  bool valido(DateTime adesso) => !anomalo && !vecchio(adesso);
}

class Distributore {
  const Distributore({
    required this.id,
    required this.bandiera,
    required this.nome,
    required this.indirizzo,
    required this.comune,
    required this.provincia,
    required this.lat,
    required this.lon,
    required this.autostrada,
    required this.prezzi,
  });

  final int id;
  final String bandiera;
  final String nome;
  final String indirizzo;
  final String comune;
  final String provincia;
  final double lat;
  final double lon;
  final bool autostrada;
  final List<Prezzo> prezzi;

  /// Il prezzo da mostrare per un gruppo: self se esiste, altrimenti servito.
  /// Tra più prodotti dello stesso gruppo vince il meno caro ancora valido.
  Prezzo? prezzoPer(String gruppo, DateTime adesso) {
    Prezzo? migliore;
    for (final p in prezzi) {
      if (p.carburante.gruppo != gruppo) continue;
      if (migliore == null || _preferito(p, migliore, adesso)) migliore = p;
    }
    return migliore;
  }

  static bool _preferito(Prezzo a, Prezzo b, DateTime adesso) {
    if (a.self != b.self) return a.self;
    final va = a.valido(adesso), vb = b.valido(adesso);
    if (va != vb) return va;
    return a.millesimi < b.millesimi;
  }
}

class DatiCarburanti {
  const DatiCarburanti({required this.data, required this.distributori});

  /// Giorno a cui si riferiscono i prezzi.
  final DateTime data;
  final List<Distributore> distributori;

  /// Gruppi presenti oltre ai principali, per il tasto "Altri".
  List<String> get altriGruppi {
    final conteggio = <String, int>{};
    for (final d in distributori) {
      for (final p in d.prezzi) {
        final g = p.carburante.gruppo;
        if (!Gruppi.principali.contains(g)) {
          conteggio[g] = (conteggio[g] ?? 0) + 1;
        }
      }
    }
    return conteggio.keys.toList()
      ..sort((a, b) => conteggio[b]!.compareTo(conteggio[a]!));
  }
}
