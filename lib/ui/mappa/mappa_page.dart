import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../data/servizio_navigazione.dart';
import '../../data/servizio_posizione.dart';
import '../../data/servizio_pubblicita.dart';
import '../../domain/comuni.dart';
import '../../domain/confronto.dart';
import '../../domain/formati.dart';
import '../../domain/modelli.dart';
import '../../domain/raggruppamento.dart';
import '../comuni/ricerca_comune.dart';
import '../distributore/pannello_distributore.dart';
import '../impostazioni/impostazioni_page.dart';
import '../impostazioni/impostazioni_view_model.dart';
import '../tema.dart';
import 'banner_pubblicita.dart';
import 'mappa_libre.dart';
import 'mappa_view_model.dart';
import 'segnaposto.dart';
import 'selettore_carburante.dart';
import 'vista_mappa.dart';

/// L'unica schermata principale: mappa, comandi sopra, banner sotto.
class MappaPage extends StatefulWidget {
  const MappaPage({
    super.key,
    required this.viewModel,
    required this.impostazioni,
    required this.pubblicita,
    this.costruisciMappa = MappaLibre.new,
  });

  final MappaViewModel viewModel;
  final ImpostazioniViewModel impostazioni;
  final ServizioPubblicita pubblicita;

  /// Sostituibile nei test, dove la mappa vera non può esistere.
  final CostruttoreMappa costruisciMappa;

  @override
  State<MappaPage> createState() => _MappaPageState();
}

class _MappaPageState extends State<MappaPage> with WidgetsBindingObserver {
  static const Inquadratura _italia = (lat: 42.4, lon: 12.6, zoom: 5.6);
  static const _zoomVicino = 13.5;

  /// Altezza massima del pannello: sopra deve vedersi il distributore scelto.
  static const _quotaPannello = 0.6;

  MappaViewModel get _vm => widget.viewModel;

  late Inquadratura _camera;
  ComandiMappa? _mappa;
  Size _spazio = Size.zero;
  PittoreSegnaposto? _pittore;
  List<Segnaposto> _segnaposto = const [];
  int _disegno = 0;
  List<Gruppo> _gruppi = const [];
  Confronto? _confrontoGruppi;
  double? _livelloGruppi;
  Confronto? _confrontoDisegnato;
  int? _selezionatoDisegnato;
  bool _avvisoPosizioneChiuso = false;
  bool _mappaToccata = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _camera = _vm.preferenze.zona ?? _italia;
    _vm.addListener(_alCambiamento);
    unawaited(_vm.avvia());
    unawaited(_avvio());
  }

  /// Prima la posizione, poi il consenso: mai due richieste insieme.
  Future<void> _avvio() async {
    final punto = await _vm.trovaPosizione();
    if (!mounted) return;
    if (punto != null && !_mappaToccata) await _vaiA(punto.lat, punto.lon);
    await widget.pubblicita.avvia();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rapporto = MediaQuery.devicePixelRatioOf(context);
    if (_pittore?.pixelRatio != rapporto) {
      _pittore = PittoreSegnaposto(rapporto);
      unawaited(_aggiornaSegnaposto());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_vm.aggiorna());
    } else if (state == AppLifecycleState.paused) {
      _vm.preferenze.zona = _camera;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_alCambiamento);
    super.dispose();
  }

  void _alCambiamento() {
    if (_vm.confronto != _confrontoDisegnato ||
        _vm.selezionato?.id != _selezionatoDisegnato) {
      unawaited(_aggiornaSegnaposto());
    }
  }

  Future<void> _vaiA(
    double lat,
    double lon, [
    double zoom = _zoomVicino,
  ]) async {
    final dove = (lat: lat, lon: lon, zoom: zoom);
    final mappa = _mappa;
    if (mappa == null) {
      // La mappa non è ancora pronta: ci andrà appena creata.
      _camera = dove;
      return;
    }
    await mappa.vai(dove);
  }

  Future<void> _mappaPronta(ComandiMappa mappa) async {
    _mappa = mappa;
    await mappa.vai(_camera, animata: false);
    await _aggiornaSegnaposto();
  }

  Future<void> _aggiornaSegnaposto() async {
    final mappa = _mappa, pittore = _pittore, confronto = _vm.confronto;
    if (mappa == null || pittore == null || confronto == null) return;
    final numero = ++_disegno;
    final selezionato = _vm.selezionato;
    // Largo il doppio dello schermo: spostandosi i prezzi sono già pronti.
    final riquadro = Riquadro.intorno(
      _camera.lat,
      _camera.lon,
      _camera.zoom,
      _spazio.width * 2,
      _spazio.height * 2,
    );
    final livello = livelloGruppi(_camera.zoom);
    if (confronto != _confrontoGruppi || livello != _livelloGruppi) {
      _gruppi = raggruppa(confronto.distributori, livello);
      _confrontoGruppi = confronto;
      _livelloGruppi = livello;
    }
    final gruppi = [
      for (final g in _gruppi)
        if (riquadro.contiene(g.lat, g.lon) &&
            !(g.singolo && g.distributori.single.id == selezionato?.id))
          g,
      // Il selezionato si vede sempre da solo, anche se fa parte di un gruppo.
      if (selezionato != null && confronto.risultato(selezionato) != null)
        Gruppo(selezionato.lat, selezionato.lon, [selezionato]),
    ];
    final segnaposto = await Future.wait([
      for (final g in gruppi)
        g.singolo
            ? _segnapostoPrezzo(
                g.distributori.single,
                confronto,
                g.distributori.single.id == selezionato?.id,
                pittore,
              )
            : _segnapostoGruppo(g, confronto, pittore),
    ]);
    // Nel frattempo la mappa si è mossa: vale il disegno più recente.
    if (!mounted || numero != _disegno) return;
    setState(() {
      _segnaposto = segnaposto;
      _confrontoDisegnato = confronto;
      _selezionatoDisegnato = selezionato?.id;
    });
  }

  Future<Segnaposto> _segnapostoPrezzo(
    Distributore d,
    Confronto confronto,
    bool selezionato,
    PittoreSegnaposto pittore,
  ) async {
    final r = confronto.risultato(d)!;
    return Segnaposto(
      chiave: 'd${d.id}',
      lat: d.lat,
      lon: d.lon,
      icona: await pittore.prezzo(
        testoPrezzo(r.prezzo.millesimi),
        r.esito,
        self: r.prezzo.self,
        selezionato: selezionato,
      ),
      // I convenienti sopra gli altri, il selezionato sopra tutti.
      ordine: selezionato
          ? 3
          : r.esito == Esito.conveniente
          ? 2
          : 1,
      onTocco: () => _seleziona(d),
    );
  }

  Future<Segnaposto> _segnapostoGruppo(
    Gruppo g,
    Confronto confronto,
    PittoreSegnaposto pittore,
  ) async => Segnaposto(
    chiave: 'g${g.distributori.first.id}',
    lat: g.lat,
    lon: g.lon,
    centrato: true,
    icona: await pittore.gruppo(
      g.distributori.length,
      minimo: _livelloGruppi! >= zoomPrezziNeiGruppi
          ? confronto.minimo(g.distributori)
          : null,
    ),
    onTocco: () =>
        _vaiA(g.lat, g.lon, (_camera.zoom + 2).clamp(0, zoomSenzaGruppi + 1)),
  );

  void _seleziona(Distributore d) {
    _mappaToccata = true;
    _vm.seleziona(d);
    // Dopo il fotogramma che apre il pannello, così la mappa ne tiene conto.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _mappa?.vai((lat: d.lat, lon: d.lon, zoom: _camera.zoom)),
    );
  }

  Future<void> _cerca() async {
    final comuni = _vm.comuni;
    if (comuni == null) return;
    final c = await Navigator.of(context).push<Comune>(
      MaterialPageRoute(builder: (_) => RicercaComune(comuni: comuni)),
    );
    if (c == null || !mounted) return;
    _mappaToccata = true;
    _vm.seleziona(null);
    setState(() => _avvisoPosizioneChiuso = true);
    await _vaiA(c.lat, c.lon);
  }

  Future<void> _centraPosizione() async {
    final punto = await _vm.trovaPosizione();
    if (!mounted) return;
    if (punto == null) {
      setState(() => _avvisoPosizioneChiuso = false);
    } else {
      await _vaiA(punto.lat, punto.lon);
    }
  }

  Future<void> _apriImpostazioni() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ImpostazioniPage(
        viewModel: widget.impostazioni,
        pubblicita: widget.pubblicita,
        dataDati: _vm.dati?.data,
      ),
    ),
  );

  Future<void> _naviga(Distributore d) async {
    final messaggi = ScaffoldMessenger.of(context);
    if (!await naviga(widget.impostazioni.navigatore, d)) {
      messaggi.showSnackBar(
        const SnackBar(
          content: Text('Nessuna app di navigazione disponibile.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_vm, widget.impostazioni]),
    builder: (context, _) => PopScope(
      // Il tasto indietro chiude prima il pannello.
      canPop: _vm.selezionato == null,
      onPopInvokedWithResult: (uscito, _) {
        if (!uscito) _vm.seleziona(null);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Icone della barra di stato leggibili sopra la mappa.
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Column(
            children: [
              Expanded(child: LayoutBuilder(builder: _areaMappa)),
              BannerPubblicita(servizio: widget.pubblicita),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _areaMappa(BuildContext context, BoxConstraints spazio) {
    final alto = MediaQuery.paddingOf(context).top;
    final selezionato = _vm.selezionato;
    _spazio = spazio.biggest;
    return Stack(
      children: [
        Listener(
          // Se l'utente sta già guardando altrove, non lo si riporta indietro.
          onPointerDown: (_) => _mappaToccata = true,
          child: widget.costruisciMappa(
            RichiestaMappa(
              iniziale: _camera,
              segnaposto: _segnaposto,
              scura: Theme.of(context).brightness == Brightness.dark,
              miaPosizione: _vm.posizione != null,
              margini: EdgeInsets.only(
                top: alto + 128,
                bottom: selezionato == null
                    ? 44
                    : spazio.maxHeight * _quotaPannello,
              ),
              onPronta: _mappaPronta,
              onMovimento: (i) => _camera = i,
              onFerma: _aggiornaSegnaposto,
              onTocco: () => _vm.seleziona(null),
            ),
          ),
        ),
        Positioned(
          top: alto + 8,
          left: 0,
          right: 0,
          child: Column(
            spacing: 12,
            children: [
              _barraRicerca(),
              SelettoreCarburante(
                gruppo: _vm.gruppo,
                altri: _vm.altriGruppi,
                onScelta: _vm.scegliGruppo,
              ),
              _avviso(),
            ],
          ),
        ),
        Positioned(right: 16, bottom: 56, child: _tastoPosizione()),
        Positioned(left: 0, right: 0, bottom: 0, child: _fonte()),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedSwitcher(
            duration: durata(context, 260),
            reverseDuration: durata(context, 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (figlio, a) => SlideTransition(
              position: Tween(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(a),
              child: figlio,
            ),
            child: selezionato == null
                ? const SizedBox(
                    key: ValueKey('chiuso'),
                    width: double.infinity,
                  )
                : ConstrainedBox(
                    // Stessa chiave: cambiando distributore non si riapre.
                    key: const ValueKey('aperto'),
                    constraints: BoxConstraints(
                      maxHeight: spazio.maxHeight * _quotaPannello,
                    ),
                    child: _pannello(selezionato),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _pannello(Distributore d) {
    final p = _vm.posizione;
    return PannelloDistributore(
      distributore: d,
      gruppo: _vm.gruppo,
      risultato: _vm.confronto?.risultato(d),
      adesso: _vm.adesso(),
      veicolo: widget.impostazioni.veicolo,
      distanza: p == null ? null : distanzaKm(p.lat, p.lon, d.lat, d.lon),
      onNaviga: () => _naviga(d),
      onChiudi: () => _vm.seleziona(null),
      onVeicolo: _apriImpostazioni,
    );
  }

  Widget _barraRicerca() {
    final colori = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: colori.surface,
        elevation: 3,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _cerca,
                child: const Padding(
                  padding: EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.search),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Cerca una città',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Impostazioni',
              constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
              onPressed: _apriImpostazioni,
              icon: const Icon(Icons.settings),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avviso() {
    switch (_vm.stato) {
      case StatoDati.caricamento:
        return const _Avviso(testo: 'Carico i prezzi…', attesa: true);
      case StatoDati.errore:
        return _Avviso(
          testo: 'Prezzi non disponibili. Controlla la connessione.',
          azioni: {'Riprova': _vm.avvia},
        );
      case StatoDati.pronti:
        break;
    }
    final esito = _vm.esitoPosizione;
    if (esito == null ||
        esito == EsitoPosizione.trovata ||
        _avvisoPosizioneChiuso) {
      return const SizedBox.shrink();
    }
    return _Avviso(
      testo: switch (esito) {
        EsitoPosizione.spenta => 'La posizione del telefono è spenta.',
        EsitoPosizione.nonDisponibile =>
          'Non riesco a trovare la tua posizione.',
        _ => 'Senza la posizione puoi cercare una città.',
      },
      azioni: {
        'Cerca città': _cerca,
        if (esito == EsitoPosizione.spenta ||
            esito == EsitoPosizione.negataSempre)
          'Attiva': () => _vm.servizioPosizione.apriImpostazioni(esito),
      },
      onChiudi: () => setState(() => _avvisoPosizioneChiuso = true),
    );
  }

  Widget _tastoPosizione() {
    final colori = Theme.of(context).colorScheme;
    return FloatingActionButton(
      tooltip: 'La mia posizione',
      backgroundColor: colori.surface,
      foregroundColor: colori.primary,
      onPressed: _centraPosizione,
      child: const Icon(Icons.my_location, size: 28),
    );
  }

  /// Le licenze dei prezzi e della mappa chiedono di indicare la fonte.
  Widget _fonte() {
    final data = _vm.dati?.data;
    final colori = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colori.surface.withValues(alpha: 0.9),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          [
            'Fonte: MIMIT - Osservaprezzi Carburanti',
            if (data != null) ' · ${testoData(data)}',
            if (_vm.aggiornamentoFallito) ' · non in linea',
            '\nMappa: OpenFreeMap © OpenMapTiles, dati OpenStreetMap',
          ].join(),
          textAlign: TextAlign.center,
          maxLines: 3,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}

class _Avviso extends StatelessWidget {
  const _Avviso({
    required this.testo,
    this.azioni = const {},
    this.attesa = false,
    this.onChiudi,
  });

  final String testo;
  final Map<String, VoidCallback> azioni;
  final bool attesa;
  final VoidCallback? onChiudi;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        child: Row(
          children: [
            if (attesa)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(testo, style: const TextStyle(fontSize: 16)),
                    if (azioni.isNotEmpty)
                      Wrap(
                        children: [
                          for (final MapEntry(:key, :value) in azioni.entries)
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: value,
                              child: Text(
                                key,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (onChiudi != null)
              IconButton(
                tooltip: 'Chiudi',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: onChiudi,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
      ),
    ),
  );
}
