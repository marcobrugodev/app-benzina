import 'dart:io';

/// Valori che cambiano tra prove e pubblicazione. Si passano alla
/// compilazione con --dart-define-from-file=configurazione.json.
abstract final class Configurazione {
  /// Cartella pubblicata da GitHub Pages, con la barra finale, ad esempio
  /// https://utente.github.io/app-benzina/. Vuota: solo dati inclusi nell'app.
  static const _urlDati = String.fromEnvironment('URL_DATI');

  static Uri? get indirizzoDati {
    if (_urlDati.isEmpty) return null;
    return Uri.parse(_urlDati.endsWith('/') ? _urlDati : '$_urlDati/');
  }

  static const urlPrivacy = String.fromEnvironment('URL_PRIVACY');

  /// Senza un ID proprio si usano gli annunci di prova di Google.
  static const _bannerAndroid = String.fromEnvironment(
    'ADMOB_BANNER_ANDROID',
    defaultValue: 'ca-app-pub-3940256099942544/9214589741',
  );
  static const _bannerIos = String.fromEnvironment(
    'ADMOB_BANNER_IOS',
    defaultValue: 'ca-app-pub-3940256099942544/2435281174',
  );

  static String get banner => Platform.isIOS ? _bannerIos : _bannerAndroid;
}
