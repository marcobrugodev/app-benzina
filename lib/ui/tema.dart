import 'package:material_ui/material_ui.dart';

import '../domain/confronto.dart';

/// Colori degli esiti: abbastanza scuri da reggere il testo bianco al sole
/// (contrasto di almeno 4,5:1), uguali in chiaro e scuro.
extension AspettoEsito on Esito {
  Color get colore => switch (this) {
    Esito.conveniente => const Color(0xFF15703A),
    Esito.medio => const Color(0xFFB45309),
    Esito.caro => const Color(0xFFB91C1C),
    Esito.senzaConfronto => const Color(0xFF334155),
    Esito.vecchio || Esito.anomalo => const Color(0xFF6B7280),
  };

  /// Simbolo oltre al colore, per chi non distingue i colori.
  IconData get icona => switch (this) {
    Esito.conveniente => Icons.arrow_drop_down,
    Esito.medio => Icons.circle,
    Esito.caro => Icons.arrow_drop_up,
    Esito.senzaConfronto => Icons.remove,
    Esito.vecchio => Icons.schedule,
    Esito.anomalo => Icons.priority_high,
  };

  String get descrizione => switch (this) {
    Esito.conveniente => 'Conveniente',
    Esito.medio => 'Nella media',
    Esito.caro => 'Caro',
    Esito.senzaConfronto => 'Pochi prezzi vicini da confrontare',
    Esito.vecchio => 'Prezzo vecchio di oltre 8 giorni',
    Esito.anomalo => 'Prezzo da verificare',
  };
}

ThemeData creaTema(Brightness luminosita) {
  final scuro = luminosita == Brightness.dark;
  final schema =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF0B4F8A),
        brightness: luminosita,
      ).copyWith(
        primary: scuro ? const Color(0xFF9CCBFF) : const Color(0xFF0B4F8A),
        surface: scuro ? const Color(0xFF12171D) : Colors.white,
        onSurface: scuro ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
      );
  const forma = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(16)),
  );
  return ThemeData(
    colorScheme: schema,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        shape: forma,
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    ),
  );
}

/// Durata zero se il telefono chiede di ridurre le animazioni.
Duration durata(BuildContext context, int millisecondi) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: millisecondi);
