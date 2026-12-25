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

/// Stile "Segnale": giallo e nero, come la segnaletica stradale.
const giallo = Color(0xFFFFD60A);
const inchiostro = Color(0xFF14130F);

/// Gruppi di distributori sulla mappa chiara.
const gialloTenue = Color(0xFFFFF3B8);
const gialloBordo = Color(0xFFE0B400);
const carattere = 'Barlow Semi Condensed';

ThemeData creaTema(Brightness luminosita) {
  final scuro = luminosita == Brightness.dark;
  // Il giallo su bianco non si legge: nel tema chiaro testi e icone sono
  // neri e il giallo fa solo da sfondo.
  final schema = ColorScheme.fromSeed(seedColor: giallo, brightness: luminosita)
      .copyWith(
        primary: scuro ? giallo : inchiostro,
        onPrimary: scuro ? inchiostro : Colors.white,
        primaryContainer: giallo,
        onPrimaryContainer: inchiostro,
        secondaryContainer: giallo,
        onSecondaryContainer: inchiostro,
        surface: scuro ? const Color(0xFF1B1A16) : Colors.white,
        surfaceContainerLow: scuro
            ? const Color(0xFF100F0C)
            : const Color(0xFFF2F0EA),
        outline: scuro ? const Color(0xFF8B8676) : const Color(0xFF7A766A),
        onSurface: scuro ? const Color(0xFFFFFBEB) : inchiostro,
        onSurfaceVariant: scuro
            ? const Color(0xFFCFC9B8)
            : const Color(0xFF55524A),
      );
  const forma = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  const testoTasto = TextStyle(
    fontFamily: carattere,
    fontSize: 20,
    fontWeight: FontWeight.w800,
  );
  return ThemeData(
    colorScheme: schema,
    fontFamily: carattere,
    appBarTheme: AppBarTheme(
      backgroundColor: schema.surface,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: giallo,
        foregroundColor: inchiostro,
        minimumSize: const Size(64, 56),
        shape: forma,
        textStyle: testoTasto,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: schema.onSurface,
        side: BorderSide(color: schema.outline, width: 1.5),
        minimumSize: const Size(64, 56),
        shape: forma,
        textStyle: testoTasto.copyWith(fontSize: 18),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: forma,
        textStyle: testoTasto.copyWith(fontSize: 17),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      shape: forma,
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
