import 'modelli.dart';

/// Un veicolo inserito a mano dall'utente.
class Veicolo {
  const Veicolo({
    required this.nome,
    required this.capacita,
    this.gruppo = Gruppi.benzina,
    this.consumo,
  });

  /// Null se i dati salvati non sono leggibili.
  static Veicolo? daJson(Object? j) => switch (j) {
    {
      'nome': final String nome,
      'capacita': final num capacita,
      'gruppo': final String gruppo,
    }
        when capacita > 0 =>
      Veicolo(
        nome: nome,
        capacita: capacita.toDouble(),
        gruppo: gruppo,
        consumo: (j['consumo'] as num?)?.toDouble(),
      ),
    _ => null,
  };

  Map<String, Object?> get json => {
    'nome': nome,
    'capacita': capacita,
    'gruppo': gruppo,
    'consumo': ?consumo,
  };

  /// Carburanti proposti per un veicolo.
  static const carburanti = [
    Gruppi.benzina,
    Gruppi.diesel,
    Gruppi.gpl,
    Gruppi.metano,
  ];

  final String nome;

  /// Litri del serbatoio, o chili della bombola se [aChili].
  final double capacita;

  /// Carburante che usa, ad esempio "Diesel".
  final String gruppo;

  /// Chilometri percorsi con un litro (o un chilo); null se non indicati.
  final double? consumo;

  /// Il metano si vende al chilo: litri e chili non sono confrontabili.
  bool get aChili => Gruppi.alChilo(gruppo);

  /// Il nome, o in mancanza il carburante.
  String get titolo => nome.isEmpty ? 'Veicolo $gruppo' : nome;

  /// Costo del pieno in centesimi; null se il carburante si vende in un'altra
  /// unità di misura.
  int? costoPieno(Prezzo prezzo) =>
      Gruppi.alChilo(prezzo.carburante.gruppo) == aChili
      ? costoPienoCentesimi(prezzo, capacita)
      : null;

  static const capacitaMassima = 2000.0;

  /// Accetta sia "45,5" sia "45.5"; null se non è una capacità sensata.
  static double? leggiCapacita(String testo) {
    final v = double.tryParse(testo.trim().replaceAll(',', '.'));
    if (v == null || !v.isFinite || v <= 0 || v > capacitaMassima) return null;
    return v;
  }

  /// Chilometri con un litro: oltre 100 è di sicuro un errore.
  static double? leggiConsumo(String testo) {
    final v = leggiCapacita(testo);
    return v == null || v < 1 || v > 100 ? null : v;
  }
}

/// Costo del pieno in centesimi, arrotondato al centesimo.
int costoPienoCentesimi(Prezzo prezzo, double capacita) =>
    (prezzo.millesimi * capacita / 10).round();
