import 'dart:convert';

import '../domain/segnalazioni.dart';
import 'preferenze.dart';

/// Dove stanno le segnalazioni.
abstract class ArchivioSegnalazioni {
  /// Codice casuale di chi usa l'app.
  String get io;

  /// Solo per provare: niente è condiviso e si può segnalare da lontano.
  bool get diProva;

  Future<List<Segnalazione>> leggi(int distributore);

  /// Prende il posto di quella che c'era; [problema] null: "ora è a posto".
  Future<void> scrivi(int distributore, Problema? problema);

  Future<void> annulla(int distributore);
}

/// Tiene le segnalazioni su questo telefono, finché non c'è un servizio
/// online. Mai nell'app pubblicata: sembrerebbero condivise.
class SegnalazioniDiProva implements ArchivioSegnalazioni {
  SegnalazioniDiProva(this._preferenze, {this.adesso = DateTime.now});

  final Preferenze _preferenze;
  final DateTime Function() adesso;

  @override
  String get io => 'io';

  @override
  bool get diProva => true;

  Map<String, dynamic> get _tutte =>
      jsonDecode(_preferenze.segnalazioniDiProva) as Map<String, dynamic>;

  @override
  Future<List<Segnalazione>> leggi(int distributore) async {
    final s = _tutte['$distributore'] as Map<String, dynamic>?;
    if (s == null) return const [];
    return [
      Segnalazione(
        autore: io,
        problema: Problema.values
            .where((p) => p.name == s['problema'])
            .firstOrNull,
        quando: DateTime.fromMillisecondsSinceEpoch(s['quando'] as int),
      ),
    ];
  }

  @override
  Future<void> scrivi(int distributore, Problema? problema) async =>
      _preferenze.segnalazioniDiProva = jsonEncode({
        ..._tutte,
        '$distributore': {
          'problema': problema?.name,
          'quando': adesso().millisecondsSinceEpoch,
        },
      });

  @override
  Future<void> annulla(int distributore) async =>
      _preferenze.segnalazioniDiProva = jsonEncode(
        _tutte..remove('$distributore'),
      );
}
