import 'formati.dart';
import 'modelli.dart';

/// Un posto cercato: un indirizzo preciso o un [Comune] intero.
class Luogo {
  const Luogo(this.nome, this.lat, this.lon);

  final String nome;
  final double lat;
  final double lon;
}

class Comune extends Luogo {
  const Comune(super.nome, this.provincia, super.lat, super.lon, this.impianti);

  final String provincia;
  final int impianti;
}

/// Ricerca dei comuni ricavata dai distributori: gratuita e senza rete.
class ElencoComuni {
  ElencoComuni(List<Distributore> distributori) {
    final gruppi = <(String, String), List<Distributore>>{};
    for (final d in distributori) {
      if (d.comune.isEmpty) continue;
      gruppi
          .putIfAbsent((d.comune.toUpperCase(), d.provincia), () => [])
          .add(d);
    }
    gruppi.forEach((chiave, elenco) {
      _comuni.add((
        semplifica(chiave.$1),
        Comune(
          nomeProprio(chiave.$1),
          chiave.$2,
          _mediana(elenco.map((d) => d.lat)),
          _mediana(elenco.map((d) => d.lon)),
          elenco.length,
        ),
      ));
    });
    // I comuni con più impianti (di solito i più grandi) per primi.
    _comuni.sort((a, b) => b.$2.impianti.compareTo(a.$2.impianti));
  }

  final _comuni = <(String, Comune)>[];

  // La mediana non si sposta se un impianto ha le coordinate sbagliate.
  static double _mediana(Iterable<double> valori) {
    final v = valori.toList()..sort();
    return v[v.length ~/ 2];
  }

  /// Minuscole, senza accenti né apostrofi: "Forlì" e "forli" coincidono.
  static String semplifica(String testo) {
    const accenti = {
      'à': 'a',
      'á': 'a',
      'â': 'a',
      'è': 'e',
      'é': 'e',
      'ê': 'e',
      'ì': 'i',
      'í': 'i',
      'ò': 'o',
      'ó': 'o',
      'ô': 'o',
      'ù': 'u',
      'ú': 'u',
      'ü': 'u',
      'ö': 'o',
      'ä': 'a',
    };
    return testo
        .toLowerCase()
        .split('')
        .map((c) => accenti[c] ?? c)
        .join()
        .replaceAll(RegExp(r"[^a-z0-9]+"), ' ')
        .trim();
  }

  List<Comune> cerca(String testo, {int massimo = 8}) {
    final q = semplifica(testo);
    if (q.isEmpty) return const [];
    final esatti = <Comune>[], inizio = <Comune>[], dentro = <Comune>[];
    final parole = q.split(' ');
    for (final (chiave, comune) in _comuni) {
      if (chiave == q) {
        esatti.add(comune);
      } else if (chiave.startsWith(q)) {
        inizio.add(comune);
        // Anche senza le parole piccole: "reggio calabria".
      } else if (parole.every((p) => ' $chiave'.contains(' $p'))) {
        dentro.add(comune);
      }
    }
    return [...esatti, ...inizio, ...dentro].take(massimo).toList();
  }
}
