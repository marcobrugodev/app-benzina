import 'modelli.dart';

/// Il veicolo inserito a mano dall'utente.
class Veicolo {
  const Veicolo({
    required this.nome,
    required this.capacita,
    this.aChili = false,
  });

  final String nome;

  /// Litri del serbatoio, o chili della bombola se [aChili].
  final double capacita;

  /// Il metano si vende al chilo: litri e chili non sono confrontabili.
  final bool aChili;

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
}

/// Costo del pieno in centesimi, arrotondato al centesimo.
int costoPienoCentesimi(Prezzo prezzo, double capacita) =>
    (prezzo.millesimi * capacita / 10).round();
