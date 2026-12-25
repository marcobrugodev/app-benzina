import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../domain/strade.dart';

/// Punto e zoom inquadrati. Lo zoom è quello usato nel resto dell'app: a
/// livello 0 il mondo è largo 256 pixel.
typedef Inquadratura = ({double lat, double lon, double zoom});

/// Immagine di un segnaposto; a [nome] uguale corrisponde lo stesso disegno.
typedef Icona = ({String nome, Uint8List png, double pixelRatio});

class Segnaposto {
  const Segnaposto({
    required this.chiave,
    required this.lat,
    required this.lon,
    required this.icona,
    required this.onTocco,
    this.centrato = false,
    this.ordine = 0,
  });

  final String chiave;
  final double lat, lon;
  final Icona icona;
  final VoidCallback onTocco;

  /// Centrato sul punto invece che appoggiato sopra con la punta.
  final bool centrato;

  /// I numeri più alti stanno davanti.
  final int ordine;
}

abstract interface class ComandiMappa {
  Future<void> vai(Inquadratura dove, {bool animata = true});
}

/// Quello che la schermata chiede alla mappa. Solo chi lo realizza conosce
/// la libreria usata: per cambiare fornitore si tocca un file solo.
class RichiestaMappa {
  const RichiestaMappa({
    required this.iniziale,
    required this.segnaposto,
    this.percorso = const [],
    required this.scura,
    required this.miaPosizione,
    required this.margini,
    required this.onPronta,
    required this.onMovimento,
    required this.onFerma,
    required this.onTocco,
  });

  final Inquadratura iniziale;
  final List<Segnaposto> segnaposto;

  /// Strada da evidenziare; vuota se non c'è un viaggio.
  final List<Coordinate> percorso;
  final bool scura;

  /// Mostra il punto blu; richiede il permesso già concesso.
  final bool miaPosizione;

  /// Parti coperte dai comandi: il centro è quello dello spazio libero.
  final EdgeInsets margini;

  final ValueChanged<ComandiMappa> onPronta;
  final ValueChanged<Inquadratura> onMovimento;
  final VoidCallback onFerma;

  /// Tocco su un punto senza segnaposto.
  final VoidCallback onTocco;
}

typedef CostruttoreMappa = Widget Function(RichiestaMappa richiesta);
