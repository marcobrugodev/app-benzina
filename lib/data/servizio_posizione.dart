import 'dart:io';

import 'package:geolocator/geolocator.dart';

typedef Punto = ({double lat, double lon});

enum EsitoPosizione { trovata, negata, negataSempre, spenta, nonDisponibile }

/// Posizione del telefono. Resta sul telefono: non viene mai inviata.
class ServizioPosizione {
  static const _attesa = Duration(seconds: 12);

  Future<(EsitoPosizione, Punto?)> trova() async {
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
              const Duration(minutes: 2)) {
        return (
          EsitoPosizione.trovata,
          (lat: nota.latitude, lon: nota.longitude),
        );
      }
      try {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: Platform.isAndroid
              // Il servizio di Google aprirebbe una seconda finestra se la
              // sua "precisione della posizione" è spenta.
              ? AndroidSettings(
                  accuracy: LocationAccuracy.medium,
                  timeLimit: _attesa,
                  forceLocationManager: true,
                )
              : const LocationSettings(
                  accuracy: LocationAccuracy.medium,
                  timeLimit: _attesa,
                ),
        );
        return (EsitoPosizione.trovata, (lat: p.latitude, lon: p.longitude));
      } catch (_) {
        if (nota == null) rethrow;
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
