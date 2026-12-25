import 'dart:io';

import 'package:geolocator/geolocator.dart';

typedef Punto = ({double lat, double lon});

enum EsitoPosizione { trovata, negata, negataSempre, spenta, nonDisponibile }

/// Posizione del telefono. Resta sul telefono: non viene mai inviata.
class ServizioPosizione {
  static const _attesa = Duration(seconds: 12);

  /// L'ultima posizione nota, anche vecchia: subito e senza chiedere niente.
  Future<Punto?> ultima() async {
    try {
      final permesso = await Geolocator.checkPermission();
      if (permesso != LocationPermission.always &&
          permesso != LocationPermission.whileInUse) {
        return null;
      }
      final p = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: Platform.isAndroid,
      );
      return p == null ? null : (lat: p.latitude, lon: p.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Oltre questa incertezza (metri) la posizione non è precisa.
  static const _incertezzaMassima = 500.0;

  /// [precisa]: solo una posizione di adesso e con poca incertezza, per
  /// sapere se si è davvero in un posto. In auto quella di due minuti fa può
  /// essere lontana chilometri.
  Future<(EsitoPosizione, Punto?)> trova({bool precisa = false}) async {
    try {
      var permesso = await Geolocator.checkPermission();
      if (permesso == LocationPermission.denied) {
        permesso = await Geolocator.requestPermission();
      }
      if (permesso == LocationPermission.deniedForever) {
        return (EsitoPosizione.negataSempre, null);
      }
      if (permesso == LocationPermission.denied ||
          permesso == LocationPermission.unableToDetermine) {
        return (EsitoPosizione.negata, null);
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (EsitoPosizione.spenta, null);
      }
      // Una posizione recente basta e arriva subito.
      final nota = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: Platform.isAndroid,
      );
      if (nota != null &&
          DateTime.now().difference(nota.timestamp) <
              Duration(seconds: precisa ? 15 : 120) &&
          (!precisa || nota.accuracy <= _incertezzaMassima)) {
        return (
          EsitoPosizione.trovata,
          (lat: nota.latitude, lon: nota.longitude),
        );
      }
      try {
        final p = await Geolocator.getCurrentPosition(
          // Con meno precisione Android non accende il GPS: senza rete non
          // si troverebbe niente.
          locationSettings: Platform.isAndroid
              // Il servizio di Google aprirebbe una seconda finestra se la
              // sua "precisione della posizione" è spenta.
              ? AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  timeLimit: _attesa,
                  forceLocationManager: true,
                )
              : const LocationSettings(
                  accuracy: LocationAccuracy.high,
                  timeLimit: _attesa,
                ),
        );
        if (precisa && p.accuracy > _incertezzaMassima) {
          return (EsitoPosizione.nonDisponibile, null);
        }
        return (EsitoPosizione.trovata, (lat: p.latitude, lon: p.longitude));
      } catch (_) {
        if (nota == null || precisa) rethrow;
        return (
          EsitoPosizione.trovata,
          (lat: nota.latitude, lon: nota.longitude),
        );
      }
    } catch (_) {
      return (EsitoPosizione.nonDisponibile, null);
    }
  }

  Future<void> apriImpostazioni(EsitoPosizione motivo) async {
    if (motivo == EsitoPosizione.spenta) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}
