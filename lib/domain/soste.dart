import 'dart:math' as math;

/// Un distributore lungo il percorso con il suo prezzo.
class Candidata {
  const Candidata({
    required this.id,
    required this.millesimi,
    required this.km,
    required this.kmInPiu,
    required this.minutiInPiu,
  });

  final int id;

  /// Millesimi di euro al litro o al chilo.
  final int millesimi;
  final double km, kmInPiu, minutiInPiu;
}

class Sosta {
  const Sosta(this.dove, this.quantita);

  final Candidata dove;

  /// Litri o chili da mettere.
  final double quantita;

  int get centesimi => (dove.millesimi * quantita / 10).round();
}

class Piano {
  const Piano(this.soste, this.arrivo);

  final List<Sosta> soste;

  /// Carburante che resta all'arrivo.
  final double arrivo;

  int get centesimi => soste.fold(0, (s, x) => s + x.centesimi);
  double get quantita => soste.fold(0, (s, x) => s + x.quantita);
}

const _passi = 100;

/// Centesimi di serbatoio: quanto resta sempre tra una sosta e l'altra,
/// all'arrivo, e il meno che vale la pena di mettere.
const _riserva = 10, _riservaArrivo = 5, _minimo = 15;

/// Quanto pesano una fermata e un minuto di deviazione, in millesimi di
/// euro: senza, per risparmiare pochi centesimi si farebbero dieci soste.
const _costoFermata = 1500.0, _costoMinuto = 100.0;

/// Le soste che fanno spendere meno, senza mai restare in riserva. Null se tra due distributori c'è troppa strada.
///
/// Programmazione dinamica: a ogni distributore si calcola la spesa minima
/// per ripartire con ciascun livello di carburante.
Piano? pianificaSoste({
  required List<Candidata> candidate,
  required double km,
  required double capacita,
  required double iniziale,
  required double consumo,
}) {
  final unita = capacita / _passi;
  final elenco = _sfoltisci(candidate, consumo, capacita);
  final n = elenco.length;
  final partenza = (iniziale / unita).floor().clamp(0, _passi);
  int serve(double km) => (math.max(0.0, km) / consumo / unita).ceil();

  // Già in riserva alla partenza: la prima sosta può intaccarla.
  final minimoPrima = math.min(_riserva, partenza ~/ 3);
  final resta = partenza - serve(km);
  if (resta >= _riservaArrivo) return Piano(const [], resta * unita);

  const infinito = double.infinity;
  final costo = List.generate(n, (_) => List.filled(_passi + 1, infinito));
  // Da dove si arriva: (sosta precedente, livello con cui se ne riparte).
  final da = List.generate(
    n,
    (_) => List<(int, int)?>.filled(_passi + 1, null),
  );
  // Dopo il rifornimento: spesa e livello con cui si era arrivati.
  final dopo = List.generate(n, (_) => List.filled(_passi + 1, infinito));
  final prima = List.generate(n, (_) => List.filled(_passi + 1, -1));
  var migliore = infinito;
  (int, int)? fine;

  for (var i = 0; i < n; i++) {
    final c = elenco[i];
    final fisso = _costoFermata + c.minutiInPiu * _costoMinuto;
    final livello = partenza - serve(c.km + c.kmInPiu / 2);
    if (livello >= minimoPrima && fisso < costo[i][livello]) {
      costo[i][livello] = fisso;
      da[i][livello] = null;
    }
    // Si mette almeno il minimo, poi un passo alla volta.
    for (var q = _minimo; q <= _passi; q++) {
      final subito = costo[i][q - _minimo] + c.millesimi * unita * _minimo;
      final ancora = dopo[i][q - 1] + c.millesimi * unita;
      if (subito == infinito && ancora == infinito) continue;
      dopo[i][q] = math.min(subito, ancora);
      prima[i][q] = subito <= ancora ? q - _minimo : prima[i][q - 1];
    }
    final arrivo = serve(km - c.km + c.kmInPiu / 2);
    for (var q = arrivo + _riservaArrivo; q <= _passi; q++) {
      if (dopo[i][q] < migliore) {
        migliore = dopo[i][q];
        fine = (i, q);
      }
    }
    for (var j = i + 1; j < n; j++) {
      final d = elenco[j];
      final passi = serve(d.km - c.km + (c.kmInPiu + d.kmInPiu) / 2);
      if (passi + _riserva > _passi) continue;
      final extra = _costoFermata + d.minutiInPiu * _costoMinuto;
      for (var q = passi + _riserva; q <= _passi; q++) {
        final nuovo = dopo[i][q] + extra;
        if (nuovo < costo[j][q - passi]) {
          costo[j][q - passi] = nuovo;
          da[j][q - passi] = (i, q);
        }
      }
    }
  }
  if (fine == null) return null;

  final soste = <Sosta>[];
  final (ultima, livelloFinale) = fine;
  (int, int)? stato = fine;
  while (stato != null) {
    final (i, q) = stato;
    final entrata = prima[i][q];
    soste.add(Sosta(elenco[i], (q - entrata) * unita));
    stato = da[i][entrata];
  }
  final c = elenco[ultima];
  return Piano(
    soste.reversed.toList(),
    (livelloFinale - serve(km - c.km + c.kmInPiu / 2)) * unita,
  );
}

/// In ogni tratto di 15 km bastano i tre distributori più convenienti,
/// deviazione compresa: gli altri non verrebbero mai scelti.
List<Candidata> _sfoltisci(
  List<Candidata> candidate,
  double consumo,
  double capacita,
) {
  double valore(Candidata c) =>
      c.millesimi * (capacita / 2 + c.kmInPiu / consumo) +
      c.minutiInPiu * _costoMinuto;
  final zone = <int, List<Candidata>>{};
  for (final c in candidate) {
    zone.putIfAbsent(c.km ~/ 15, () => []).add(c);
  }
  return [
    for (final z in zone.values)
      ...(z..sort((a, b) => valore(a).compareTo(valore(b)))).take(3),
  ]..sort((a, b) => a.km.compareTo(b.km));
}
