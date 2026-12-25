import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../configurazione.dart';
import '../../data/preferenze.dart';
import '../../data/servizio_pubblicita.dart';

/// Banner sotto la mappa: occupa spazio proprio, quindi non copre nulla.
class BannerPubblicita extends StatefulWidget {
  const BannerPubblicita({
    super.key,
    required this.servizio,
    required this.preferenze,
  });

  final ServizioPubblicita servizio;
  final Preferenze preferenze;

  @override
  State<BannerPubblicita> createState() => _BannerPubblicitaState();
}

class _BannerPubblicitaState extends State<BannerPubblicita> {
  static const _nuovoTentativo = Duration(minutes: 1);

  BannerAd? _annuncio;
  bool _caricato = false;
  int? _larghezza;

  /// Spazio tenuto da parte finché non si sa se arriva un annuncio: senza, i
  /// tasti in basso si sposterebbero sotto il dito poco dopo l'avvio.
  late double? _riservata = widget.preferenze.altezzaBanner;
  int _richiesta = 0;
  Timer? _attesa;

  @override
  void initState() {
    super.initState();
    widget.servizio.addListener(_carica);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ruotando il telefono serve un banner della nuova larghezza.
    final larghezza = MediaQuery.sizeOf(context).width.truncate();
    if (larghezza != _larghezza) {
      _larghezza = larghezza;
      _togli();
      unawaited(_carica());
    }
  }

  void _togli() {
    _richiesta++;
    _attesa?.cancel();
    _annuncio?.dispose();
    _annuncio = null;
    _caricato = false;
  }

  Future<void> _carica() async {
    if (!widget.servizio.pronta) {
      if (!widget.servizio.decisa) return;
      widget.preferenze.altezzaBanner = null;
      setState(() {
        _togli();
        _riservata = null;
      });
      return;
    }
    final larghezza = _larghezza;
    if (_annuncio != null || larghezza == null || larghezza == 0) return;
    final numero = ++_richiesta;
    // Quello "Large" è alto il doppio e ruba troppo spazio alla mappa.
    final misura =
        // ignore: deprecated_member_use
        await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
          larghezza,
        );
    if (!mounted || numero != _richiesta || misura == null) return;
    final annuncio = BannerAd(
      adUnitId: Configurazione.banner,
      size: misura,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted && numero == _richiesta) {
            setState(() => _caricato = true);
          }
        },
        onAdFailedToLoad: (_, errore) {
          debugPrint('Banner non caricato: ${errore.message}');
          if (!mounted || numero != _richiesta) return;
          setState(_togli);
          _attesa = Timer(_nuovoTentativo, _carica);
        },
      ),
    );
    // Lo spazio si riserva subito: la mappa non si sposta sotto le dita
    // quando arriva l'annuncio.
    widget.preferenze.altezzaBanner = misura.height.toDouble();
    setState(() {
      _annuncio = annuncio;
      _riservata = null;
    });
    unawaited(annuncio.load());
  }

  @override
  void dispose() {
    widget.servizio.removeListener(_carica);
    _togli();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final annuncio = _annuncio;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: annuncio == null
            ? SizedBox(width: double.infinity, height: _riservata ?? 0)
            : SizedBox(
                width: double.infinity,
                height: annuncio.size.height.toDouble(),
                child: Center(
                  child: _caricato
                      ? SizedBox(
                          width: annuncio.size.width.toDouble(),
                          child: AdWidget(ad: annuncio),
                        )
                      : null,
                ),
              ),
      ),
    );
  }
}
