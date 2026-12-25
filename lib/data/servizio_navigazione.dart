import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

import '../domain/modelli.dart';
import 'preferenze.dart';

/// Indirizzo che apre il navigatore sulle coordinate del distributore.
Uri indirizzoNavigazione(
  Navigatore navigatore,
  Distributore d, {
  required bool ios,
}) {
  final punto = '${d.lat},${d.lon}';
  return switch (navigatore) {
    Navigatore.googleMaps => Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': punto,
      'travelmode': 'driving',
    }),
    Navigatore.waze => Uri.https('waze.com', '/ul', {
      'll': punto,
      'navigate': 'yes',
    }),
    // Android mostra l'elenco delle app di mappe installate.
    Navigatore.altra when !ios => Uri.parse(
      'geo:$punto?q=$punto(${Uri.encodeComponent(d.bandiera)})',
    ),
    Navigatore.altra => Uri.https('maps.apple.com', '/', {
      'daddr': punto,
      'dirflg': 'd',
    }),
  };
}

/// Restituisce false se nessuna app può aprire la navigazione.
Future<bool> naviga(Navigatore navigatore, Distributore d) async {
  for (final n in {navigatore, Navigatore.googleMaps}) {
    try {
      final uri = indirizzoNavigazione(n, d, ios: Platform.isIOS);
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return true;
      }
    } catch (_) {
      // Si prova con Google Maps, che ripiega sul browser.
    }
  }
  return false;
}
