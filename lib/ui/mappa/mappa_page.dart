import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../data/servizio_navigazione.dart';
import '../../data/servizio_posizione.dart';
import '../../data/servizio_pubblicita.dart';
import '../../data/servizio_recensione.dart';
import '../../data/archivio_segnalazioni.dart';
import '../distributore/segnalazioni.dart';
import '../distributore/segnalazioni_view_model.dart';
import '../../domain/comuni.dart';
import '../../domain/confronto.dart';
import '../../domain/formati.dart';
import '../../domain/modelli.dart';
import '../../domain/raggruppamento.dart';
import '../comuni/ricerca_luogo.dart';
import '../distributore/pannello_distributore.dart';
import '../elenco/elenco_distributori.dart';
import '../impostazioni/impostazioni_page.dart';
import '../../domain/veicolo.dart';
import '../impostazioni/impostazioni_view_model.dart';
import '../impostazioni/veicolo_page.dart';
import '../tema.dart';
import '../viaggio/viaggio_page.dart';
import '../viaggio/viaggio_view_model.dart';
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
    this.recensione,
    this.segnalazioni,
    this.costruisciMappa = MappaLibre.new,
  });

  final MappaViewModel viewModel;
  final ImpostazioniViewModel impostazioni;
  final ServizioPubblicita pubblicita;

  /// Null finché l'app non è sullo store.
  final ServizioRecensione? recensione;

  /// Null: segnalazioni spente.
  final ArchivioSegnalazioni? segnalazioni;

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
  Set<int>? _preferitiDisegnati, _preferitiGruppi;
  bool? _filtroDisegnato, _filtroGruppi;
  Luogo? _luogoDisegnato;
  bool _elenco = false;

  late final _viaggi = ViaggioViewModel(
    adesso: widget.viewModel.adesso,
    caricaStrade: () async {
      final d = await rootBundle.load('assets/strade.bin');
      return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    },
  );

  late final SegnalazioniViewModel? _segnalazioni =
      switch (widget.segnalazioni) {
        final a? => SegnalazioniViewModel(
          archivio: a,
          trovaPosizione: _vm.trovaPosizionePrecisa,
          adesso: _vm.adesso,
        ),
        null => null,
      };

  /// Il viaggio mostrato sulla mappa.
  Viaggio? _viaggio;
  Veicolo? _veicolo;
  bool _avvisoPosizioneChiuso = false;
  bool _mappaToccata = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _camera = _vm.preferenze.zona ?? _italia;
    _vm.addListener(_alCambiamento);
    _veicolo = widget.impostazioni.veicolo;
    widget.impostazioni.addListener(_alCambioVeicolo);
    widget.recensione?.apertura();
    unawaited(_vm.avvia());
    unawaited(_avvio());
  }

  /// Prima la posizione, poi il consenso: mai due richieste insieme.
  Future<void> _avvio() async {
    // Il GPS può metterci diversi secondi: intanto si parte dall'ultima nota.
    final nota = await _vm.servizioPosizione.ultima();
    if (!mounted) return;
    if (nota != null && !_mappaToccata) await _vaiA(nota.lat, nota.lon);
    final punto = await _vm.trovaPosizione();
    if (!mounted) return;
    final spostati =
        punto != null &&
        (nota == null ||
            distanzaKm(nota.lat, nota.lon, punto.lat, punto.lon) > 0.2);
    if (spostati && !_mappaToccata) await _vaiA(punto.lat, punto.lon);
    await widget.pubblicita.avvia();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rapporto = MediaQuery.devicePixelRatioOf(context);
    final scuro = Theme.of(context).brightness == Brightness.dark;
    if (_pittore?.pixelRatio != rapporto || _pittore?.scuro != scuro) {
      _pittore = PittoreSegnaposto(rapporto, scuro: scuro);
      unawaited(_aggiornaSegnaposto());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.recensione?.ritorno();
      unawaited(_vm.aggiorna());
    } else if (state == AppLifecycleState.paused) {
      widget.recensione?.uscita();
      _vm.preferenze.zona = _camera;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_alCambiamento);
    widget.impostazioni.removeListener(_alCambioVeicolo);
    _viaggi.dispose();
    _segnalazioni?.dispose();
    super.dispose();
  }

  void _alCambiamento() {
    unawaited(_segnalazioni?.apri(_vm.selezionato));
    if (_vm.confronto != _confrontoDisegnato ||
        _vm.selezionato?.id != _selezionatoDisegnato ||
        _vm.preferiti != _preferitiDisegnati ||
        _vm.soloPreferiti != _filtroDisegnato ||
        _vm.luogo != _luogoDisegnato) {
      unawaited(_aggiornaSegnaposto());
    }
  }

  /// Scelto un altro veicolo, si guardano i prezzi del suo carburante.
  void _alCambioVeicolo() {
    final v = widget.impostazioni.veicolo;
    if (v == _veicolo) return;
    _veicolo = v;
    if (v != null) _vm.scegliGruppo(v.gruppo);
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
    final preferiti = _vm.preferiti, filtro = _vm.soloPreferiti;
    final luogo = _vm.luogo;
    // Largo il doppio dello schermo: spostandosi i prezzi sono già pronti.
    final riquadro = Riquadro.intorno(
      _camera.lat,
      _camera.lon,
      _camera.zoom,
      _spazio.width * 2,
      _spazio.height * 2,
    );
    final livello = livelloGruppi(_camera.zoom);
    if (confronto != _confrontoGruppi ||
        livello != _livelloGruppi ||
        preferiti != _preferitiGruppi ||
        filtro != _filtroGruppi) {
      bool preferito(Distributore d) => preferiti.contains(d.id);
      // Da vicino i preferiti restano fuori dai gruppi, che nasconderebbero
      // la stellina.
      final separati = !filtro && livello >= zoomPrezziNeiGruppi;
      _gruppi = [
        ...raggruppa(
          confronto.distributori.where(
            (d) => filtro ? preferito(d) : !separati || !preferito(d),
          ),
          livello,
        ),
        if (separati)
          for (final d in confronto.distributori.where(preferito))
            Gruppo(d.lat, d.lon, [d]),
      ];
      _preferitiGruppi = preferiti;
      _filtroGruppi = filtro;
      _confrontoGruppi = confronto;
      _livelloGruppi = livello;
    }
    final viaggio = _viaggio;
    final soste = {...?viaggio?.soste.map((t) => t.distributore.id)};
    final gruppi = [
      if (viaggio != null)
        for (final t in [...viaggio.convenienti, ...viaggio.soste])
          if (t.distributore.id != selezionato?.id)
            Gruppo(t.distributore.lat, t.distributore.lon, [t.distributore]),
      if (viaggio == null)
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
                g.distributori.single.id == selezionato?.id ||
                    soste.contains(g.distributori.single.id),
                preferiti.contains(g.distributori.single.id),
                pittore,
              )
            : _segnapostoGruppo(g, confronto, pittore),
      // Di una città non serve segnare il centro.
      if (luogo != null && luogo is! Comune && viaggio == null)
        _segnapostoLuogo(luogo, pittore),
    ]);
    // Nel frattempo la mappa si è mossa: vale il disegno più recente.
    if (!mounted || numero != _disegno) return;
    setState(() {
      _segnaposto = segnaposto;
      _confrontoDisegnato = confronto;
      _selezionatoDisegnato = selezionato?.id;
      _preferitiDisegnati = preferiti;
      _filtroDisegnato = filtro;
      _luogoDisegnato = luogo;
    });
  }

  /// L'indirizzo cercato. Sta dietro ai prezzi, che sono da toccare.
  Future<Segnaposto> _segnapostoLuogo(
    Luogo l,
    PittoreSegnaposto pittore,
  ) async => Segnaposto(
    chiave: 'luogo',
    lat: l.lat,
    lon: l.lon,
    icona: await pittore.luogo(),
    onTocco: () => _vaiA(l.lat, l.lon, _zoomIndirizzo(l)),
  );

  Future<Segnaposto> _segnapostoPrezzo(
    Distributore d,
    Confronto confronto,
    bool selezionato,
    bool preferito,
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
        preferito: preferito,
      ),
      // Convenienti, poi preferiti, poi il selezionato sopra tutti.
      ordine: selezionato
          ? 4
          : preferito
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

  /// Chiuso un distributore la ricerca è finita: se è il caso, è il momento
  /// meno fastidioso per chiedere una recensione.
  Future<void> _chiudiPannello() async {
    _vm.seleziona(null);
    final recensione = widget.recensione;
    if (recensione == null || !recensione.eMomento) return;
    await Future<void>.delayed(const Duration(seconds: 1));
    if (!mounted ||
        _vm.selezionato != null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await recensione.forseChiedi();
  }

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
    final c = await Navigator.of(context).push<Luogo>(
      MaterialPageRoute(
        builder: (_) => RicercaLuogo(comuni: comuni, indirizzi: _vm.indirizzi),
      ),
    );
    if (c == null || !mounted) return;
    _mappaToccata = true;
    _vm.seleziona(null);
    _vm.scegliLuogo(c);
    setState(() => _avvisoPosizioneChiuso = true);
    await _vaiA(c.lat, c.lon, c is Comune ? _zoomVicino : _zoomIndirizzo(c));
  }

  /// Il più vicino possibile, ma con qualche distributore già in vista.
  double _zoomIndirizzo(Luogo l) {
    final distributori = _vm.confronto?.distributori ?? const <Distributore>[];
    var zoom = 16.0;
    for (; zoom > 11; zoom -= 0.5) {
      final r = Riquadro.intorno(
        l.lat,
        l.lon,
        zoom,
        _spazio.width - 60,
        _spazio.height - _margini.vertical - 60,
      );
      if (distributori.where((d) => r.contiene(d.lat, d.lon)).length >= 3) {
        break;
      }
    }
    return zoom;
  }

  Future<void> _centraPosizione() async {
    final punto = await _vm.trovaPosizione();
    if (!mounted) return;
    if (punto == null) {
      setState(() => _avvisoPosizioneChiuso = false);
    } else {
      _vm.scegliLuogo(null);
      await _vaiA(punto.lat, punto.lon);
    }
  }

  void _filtraPreferiti() {
    final attivo = !_vm.soloPreferiti;
    _vm.mostraSoloPreferiti(attivo);
    final confronto = _vm.confronto;
    if (!attivo || confronto == null) return;
    final visibile = Riquadro.intorno(
      _camera.lat,
      _camera.lon,
      _camera.zoom,
      _spazio.width,
      _spazio.height,
    );
    double lontananza(Distributore d) =>
        distanzaKm(_camera.lat, _camera.lon, d.lat, d.lon);
    final preferiti = confronto.distributori
        .where((d) => _vm.preferiti.contains(d.id))
        .toList();
    // Se qui non ce ne sono, meglio andare al più vicino che lasciare la
    // mappa vuota.
    if (preferiti.isEmpty ||
        preferiti.any((d) => visibile.contiene(d.lat, d.lon))) {
      return;
    }
    final vicino = preferiti.reduce(
      (a, b) => lontananza(a) <= lontananza(b) ? a : b,
    );
    unawaited(_vaiA(vicino.lat, vicino.lon));
  }

  void _apriElenco() {
    _vm.seleziona(null);
    setState(() => _elenco = true);
    // Le distanze partono da dove si è adesso; senza permesso non si chiede.
    if (_vm.posizione != null) unawaited(_vm.trovaPosizione());
  }

  void _tornaAllaMappa() => setState(() => _elenco = false);

  void _vediSullaMappa(Distributore d) {
    _tornaAllaMappa();
    _mappaToccata = true;
    unawaited(_vaiA(d.lat, d.lon, 15));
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

  Future<void> _apriViaggio() async {
    final esito = await Navigator.of(context).push<UscitaViaggio>(
      MaterialPageRoute(
        builder: (_) => ViaggioPage(
          viewModel: _viaggi,
          mappa: _vm,
          impostazioni: widget.impostazioni,
          onIndicazioni: _indicazioniViaggio,
        ),
      ),
    );
    if (!mounted || esito is! MostraViaggio) return;
    _mappaToccata = true;
    _vm
      ..seleziona(null)
      ..scegliGruppo(esito.viaggio.gruppo);
    setState(() {
      _elenco = false;
      _viaggio = esito.viaggio;
    });
    // La mappa deve prima ricevere i nuovi margini, o lo spostamento si ferma.
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    final d = esito.distributore;
    if (d != null) {
      await _vaiA(d.lat, d.lon, 14);
      if (mounted) _seleziona(d);
    } else {
      final i = inquadra(
        esito.viaggio.percorso.linea,
        // Spazio per i segnaposto delle soste ai bordi.
        _spazio.width - 110,
        _spazio.height - _margini.vertical - 70,
      );
      await _vaiA(i.lat, i.lon, i.zoom);
    }
    await _aggiornaSegnaposto();
  }

  void _chiudiViaggio() {
    _vm.seleziona(null);
    setState(() => _viaggio = null);
    unawaited(_aggiornaSegnaposto());
  }

  Future<void> _indicazioniViaggio(BuildContext context, Viaggio v) async {
    final messaggi = ScaffoldMessenger.of(context);
    final uri = indirizzoViaggio(
      partenza: v.daQui ? null : v.percorso.linea.first,
      arrivo: v.percorso.linea.last,
      soste: [
        for (final t in v.soste)
          (lat: t.distributore.lat, lon: t.distributore.lon),
      ],
    );
    if (!await apriViaggio(uri)) {
      messaggi.showSnackBar(
        const SnackBar(content: Text('Impossibile aprire Google Maps.')),
      );
    }
  }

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
      canPop: _vm.selezionato == null && !_elenco && _viaggio == null,
      onPopInvokedWithResult: (uscito, _) {
        if (uscito) return;
        if (_vm.selezionato != null) {
          _vm.seleziona(null);
        } else if (_elenco) {
          _tornaAllaMappa();
        } else {
          _chiudiViaggio();
        }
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
              BannerPubblicita(
                servizio: widget.pubblicita,
                preferenze: _vm.preferenze,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Spazio coperto in alto dai comandi, o dal riquadro del viaggio.
  double get _alto =>
      MediaQuery.paddingOf(context).top + (_viaggio == null ? 128 : 200);

  EdgeInsets get _margini => EdgeInsets.only(top: _alto, bottom: 44);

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
              percorso: _viaggio?.percorso.linea ?? const [],
              scura: Theme.of(context).brightness == Brightness.dark,
              miaPosizione: _vm.posizione != null,
              margini: EdgeInsets.only(
                top: _alto,
                bottom: selezionato == null
                    ? 44
                    : spazio.maxHeight * _quotaPannello,
              ),
              onPronta: _mappaPronta,
              // Mentre si crea la mappa comunica il punto di partenza: non
              // deve cancellare la posizione trovata nel frattempo.
              onMovimento: (i) {
                if (_mappa != null) _camera = i;
              },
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
              if (_viaggio case final v?)
                _Avviso(
                  testo:
                      '${v.daQui ? 'Verso' : 'Da ${v.da} a'} ${v.a}: '
                      '${v.percorso.km.round()} km, '
                      '${switch (v.soste.length) {
                        0 => 'nessuna sosta',
                        1 => '1 sosta',
                        final n => '$n soste',
                      }}',
                  azioni: {'Vedi le soste': _apriViaggio},
                  onChiudi: _chiudiViaggio,
                )
              else ...[
                SelettoreCarburante(
                  gruppo: _vm.gruppo,
                  altri: _vm.altriGruppi,
                  onScelta: _vm.scegliGruppo,
                ),
                _avviso(),
              ],
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
                child: _tastiMappa(),
              ),
              _fonte(),
            ],
          ),
        ),
        if (_elenco)
          Positioned.fill(
            // Copre la mappa, che resta viva sotto: tornando è già pronta.
            child: BlockSemantics(
              child: ElencoDistributori(
                viewModel: _vm,
                veicolo: widget.impostazioni.veicolo,
                barra: _barraRicerca(),
                onCerca: _cerca,
                onPosizione: _centraPosizione,
                onMappa: _tornaAllaMappa,
              ),
            ),
          ),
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
      preferito: _vm.preferiti.contains(d.id),
      onPreferito: () => _vm.cambiaPreferito(d),
      onMappa: _elenco ? () => _vediSullaMappa(d) : null,
      onNaviga: () => _naviga(d),
      onChiudi: _chiudiPannello,
      onVeicolo: () => scegliVeicolo(context, widget.impostazioni),
      storico: _vm.storico?.leggi,
      avvisi: switch (_segnalazioni) {
        final s? => AvvisiSegnalazioni(s),
        null => null,
      },
      segnala: switch (_segnalazioni) {
        final s? => TastoSegnala(s),
        null => null,
      },
    );
  }

  Widget _barraRicerca() {
    final luogo = _vm.luogo;
    final colori = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: colori.surface,
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _cerca,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.search),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _elenco && luogo != null
                              ? luogo.nome
                              : 'Città o indirizzo',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Con lo schermo stretto o il testo grande resta solo il simbolo.
            if (MediaQuery.sizeOf(context).width <
                220 + MediaQuery.textScalerOf(context).scale(130))
              IconButton(
                tooltip: 'Viaggio',
                constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
                onPressed: _apriViaggio,
                icon: const Icon(Icons.route),
              )
            else
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(56, 56)),
                onPressed: _apriViaggio,
                icon: const Icon(Icons.route),
                label: const Text('Viaggio'),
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
    if (_vm.soloPreferiti &&
        !(_vm.confronto?.distributori.any(
              (d) => _vm.preferiti.contains(d.id),
            ) ??
            false)) {
      return _Avviso(
        testo: _vm.preferiti.isEmpty
            ? 'Non hai ancora preferiti. Apri un distributore e tocca la '
                  'stella.'
            : 'Nessuno dei tuoi preferiti vende ${_vm.gruppo}.',
        azioni: {'Mostra tutti': () => _vm.mostraSoloPreferiti(false)},
      );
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
        _ => 'Senza la posizione puoi cercare una città o una via.',
      },
      azioni: {
        'Cerca': _cerca,
        if (esito == EsitoPosizione.spenta ||
            esito == EsitoPosizione.negataSempre)
          'Attiva': () => _vm.servizioPosizione.apriImpostazioni(esito),
      },
      onChiudi: () => setState(() => _avvisoPosizioneChiuso = true),
    );
  }

  Widget _tastiMappa() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        // Con i caratteri grandi i tasti vanno uno sopra l'altro.
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _viaggio != null
              ? const []
              : [
                  TastoGalleggiante(
                    icona: Icons.format_list_bulleted,
                    testo: 'Elenco',
                    onTap: _apriElenco,
                  ),
                  TastoGalleggiante(
                    icona: _vm.soloPreferiti ? Icons.star : Icons.star_border,
                    testo: 'Preferiti',
                    attivo: _vm.soloPreferiti,
                    onTap: _filtraPreferiti,
                  ),
                ],
        ),
      ),
      _tastoPosizione(),
    ],
  );

  Widget _tastoPosizione() {
    final colori = Theme.of(context).colorScheme;
    return OmbraMorbida(
      child: FloatingActionButton(
        tooltip: 'La mia posizione',
        backgroundColor: colori.surface,
        foregroundColor: colori.primary,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: OmbraMorbida.raggio),
        onPressed: _centraPosizione,
        child: const Icon(Icons.my_location, size: 28),
      ),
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
          // Sempre intera: i crediti sono obbligatori.
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.5),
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
      borderRadius: BorderRadius.circular(12),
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
