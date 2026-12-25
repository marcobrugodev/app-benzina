import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../configurazione.dart';
import '../../data/servizio_pubblicita.dart';

/// Banner sotto la mappa: occupa spazio proprio, quindi non copre nulla.
class BannerPubblicita extends StatefulWidget {
  const BannerPubblicita({super.key, required this.servizio});

  final ServizioPubblicita servizio;

  @override
  State<BannerPubblicita> createState() => _BannerPubblicitaState();
}

class _BannerPubblicitaState extends State<BannerPubblicita> {
  static const _nuovoTentativo = Duration(minutes: 1);

  BannerAd? _annuncio;
  bool _caricato = false;
  int? _larghezza;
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
      if (_annuncio != null) setState(_togli);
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
    setState(() => _annuncio = annuncio);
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
            ? const SizedBox(width: double.infinity)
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
