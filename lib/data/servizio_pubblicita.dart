import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Consenso (UMP) e avvio degli annunci. Finché il consenso non lo permette
/// nessun annuncio viene richiesto. Gli errori non toccano il resto dell'app.
class ServizioPubblicita extends ChangeNotifier {
  bool _pronta = false;

  /// Si possono caricare annunci.
  bool get pronta => _pronta;

  bool _decisa = false;

  /// Si sa già se gli annunci sono permessi.
  bool get decisa => _decisa;

  bool _sceltePrivacy = false;

  /// L'utente può rivedere il consenso dalle impostazioni.
  bool get sceltePrivacyDisponibili => _sceltePrivacy;

  bool _avviata = false;

  Future<void> avvia() async {
    if (_avviata) return;
    _avviata = true;
    try {
      await _aggiornaConsenso();
      await ConsentForm.loadAndShowConsentFormIfRequired(_registra);
    } catch (e) {
      debugPrint('Consenso non disponibile: $e');
    }
    await _verifica();
  }

  Future<void> _aggiornaConsenso() {
    final fine = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      fine.complete,
      (errore) {
        _registra(errore);
        // Vale il consenso dato in precedenza, se c'è.
        fine.complete();
      },
    );
    return fine.future;
  }

  static void _registra(FormError? errore) {
    if (errore != null) debugPrint('Consenso: ${errore.message}');
  }

  Future<void> _verifica() async {
    try {
      final permesso = await ConsentInformation.instance.canRequestAds();
      _sceltePrivacy =
          await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
      if (permesso && !_pronta) await MobileAds.instance.initialize();
      _pronta = permesso;
    } catch (e) {
      debugPrint('Annunci non disponibili: $e');
    }
    _decisa = true;
    notifyListeners();
  }

  /// Falso se la finestra non si è aperta: Google la prepara all'avvio e per
  /// qualche secondo può non essere pronta.
  Future<bool> mostraSceltePrivacy() async {
    var aperta = true;
    try {
      await ConsentForm.showPrivacyOptionsForm((errore) {
        _registra(errore);
        aperta = errore == null;
      });
    } catch (e) {
      debugPrint('Scelte sulla privacy: $e');
      aperta = false;
    }
    await _verifica();
    return aperta;
  }
}
