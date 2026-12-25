import 'package:flutter/foundation.dart';

import '../../data/archivio_dati.dart';
import '../../data/archivio_storico.dart';
import '../../data/preferenze.dart';
import '../../data/ricerca_indirizzi.dart';
import '../../data/servizio_posizione.dart';
import '../../data/servizio_widget.dart';
import '../../domain/comuni.dart';
import '../../domain/confronto.dart';
import '../../domain/elenco.dart';
import '../../domain/modelli.dart';

enum StatoDati { caricamento, pronti, errore }

class MappaViewModel extends ChangeNotifier {
  MappaViewModel({
    required this.archivio,
    required this.preferenze,
    required this.servizioPosizione,
    this.indirizzi,
    this.storico,
    this.widget,
    this.adesso = DateTime.now,
  }) : _gruppo = preferenze.gruppo,
       _preferiti = preferenze.preferiti,
       _ordine = preferenze.ordineElenco,
       _raggio = preferenze.raggioElenco;

  final ArchivioDati archivio;
  final Preferenze preferenze;
  final ServizioPosizione servizioPosizione;

  /// Null: si cercano solo le città.
  final RicercaIndirizzi? indirizzi;

  /// Prezzi passati e riquadro sulla schermata del telefono; null se spenti.
  final ArchivioStorico? storico;
  final ServizioWidget? widget;
  final DateTime Function() adesso;

  static const intervalloAggiornamento = Duration(hours: 1);

  StatoDati _stato = StatoDati.caricamento;
  StatoDati get stato => _stato;

  DatiCarburanti? _dati;
  DatiCarburanti? get dati => _dati;

  Confronto? _confronto;
  Confronto? get confronto => _confronto;

  ElencoComuni? _comuni;
  ElencoComuni? get comuni => _comuni;

  List<String> _altri = const [];
  List<String> get altriGruppi => _altri;

  String _gruppo;
  String get gruppo => _gruppo;

  Distributore? _selezionato;
  Distributore? get selezionato => _selezionato;

  Punto? _posizione;
  Punto? get posizione => _posizione;

  EsitoPosizione? _esitoPosizione;
  EsitoPosizione? get esitoPosizione => _esitoPosizione;

  Luogo? _luogo;

  /// Città o indirizzo cercato; null se ci si riferisce alla propria posizione.
  Luogo? get luogo => _luogo;

  /// Punto da cui si misurano le distanze nell'elenco.
  Punto? get riferimento => switch (_luogo) {
    final c? => (lat: c.lat, lon: c.lon),
    null => _posizione,
  };

  Set<int> _preferiti;

  /// Un insieme nuovo a ogni modifica, mai cambiato sul posto.
  Set<int> get preferiti => _preferiti;

  bool _soloPreferiti = false;

  /// Vale sia per la mappa sia per l'elenco. Non si salva: riaprendo l'app
  /// senza ricordarselo sembrerebbe che manchino i distributori.
  bool get soloPreferiti => _soloPreferiti;

  OrdineElenco _ordine;
  OrdineElenco get ordine => _ordine;

  static const raggi = [5, 10, 20, 50];
  int _raggio;
  int get raggio => _raggio;

  bool _soloSelf = false;
  bool get soloSelf => _soloSelf;

  bool _soloRecenti = false;
  bool get soloRecenti => _soloRecenti;

  String? _marca;
  String? get marca => _marca;

  bool _aggiornamentoFallito = false;

  /// I dati mostrati sono gli ultimi salvati perché la rete non risponde.
  bool get aggiornamentoFallito => _aggiornamentoFallito;

  DateTime? _ultimoControllo;
  bool _controlloInCorso = false;

  Future<void> avvia() async {
    _stato = StatoDati.caricamento;
    notifyListeners();
    try {
      _imposta(await archivio.caricaLocali());
    } catch (_) {
      _stato = StatoDati.errore;
      notifyListeners();
    }
    await aggiorna();
  }

  /// Da chiamare anche quando l'app torna in primo piano.
  Future<void> aggiorna() async {
    final ultimo = _ultimoControllo;
    if (_controlloInCorso ||
        (ultimo != null &&
            adesso().difference(ultimo) < intervalloAggiornamento)) {
      return;
    }
    _controlloInCorso = true;
    try {
      final nuovi = await archivio.aggiorna();
      _ultimoControllo = adesso();
      _aggiornamentoFallito = false;
      if (nuovi != null) {
        _imposta(nuovi);
      } else {
        notifyListeners();
      }
    } catch (_) {
      _aggiornamentoFallito = true;
      notifyListeners();
    } finally {
      _controlloInCorso = false;
    }
  }

  void _imposta(DatiCarburanti dati) {
    _dati = dati;
    _comuni = ElencoComuni(dati.distributori);
    _altri = dati.altriGruppi;
    if (!Gruppi.principali.contains(_gruppo) && !_altri.contains(_gruppo)) {
      _gruppo = Gruppi.benzina;
    }
    final id = _selezionato?.id;
    _selezionato = id == null
        ? null
        : dati.distributori.where((d) => d.id == id).firstOrNull;
    _stato = StatoDati.pronti;
    _ricalcola();
  }

  void _ricalcola() {
    final dati = _dati;
    if (dati != null) {
      _confronto = Confronto(
        distributori: dati.distributori,
        gruppo: _gruppo,
        adesso: adesso(),
      );
    }
    _aggiornaWidget();
    notifyListeners();
  }

  void _aggiornaWidget() {
    final dati = _dati, confronto = _confronto;
    if (widget == null || dati == null || confronto == null) return;
    widget!.mostra(
      gruppo: _gruppo,
      data: dati.data,
      voci: creaElenco(
        dati: dati,
        confronto: confronto,
        centro: null,
        raggioKm: 0,
        ordine: OrdineElenco.prezzo,
        preferiti: _preferiti,
      ),
    );
  }

  void scegliGruppo(String gruppo) {
    if (gruppo == _gruppo) return;
    preferenze.gruppo = _gruppo = gruppo;
    _ricalcola();
  }

  void seleziona(Distributore? d) {
    if (d?.id == _selezionato?.id) return;
    _selezionato = d;
    notifyListeners();
  }

  void cambiaPreferito(Distributore d) {
    _preferiti = _preferiti.contains(d.id)
        ? ({..._preferiti}..remove(d.id))
        : {..._preferiti, d.id};
    preferenze.preferiti = _preferiti;
    _aggiornaWidget();
    notifyListeners();
  }

  void mostraSoloPreferiti(bool v) {
    _soloPreferiti = v;
    notifyListeners();
  }

  void scegliOrdine(OrdineElenco v) {
    preferenze.ordineElenco = _ordine = v;
    notifyListeners();
  }

  void scegliRaggio(int v) {
    preferenze.raggioElenco = _raggio = v;
    notifyListeners();
  }

  void mostraSoloSelf(bool v) {
    _soloSelf = v;
    notifyListeners();
  }

  void mostraSoloRecenti(bool v) {
    _soloRecenti = v;
    notifyListeners();
  }

  void scegliMarca(String? v) {
    _marca = v;
    notifyListeners();
  }

  void scegliLuogo(Luogo? v) {
    _luogo = v;
    notifyListeners();
  }

  /// Le righe dell'elenco; [marca] si può ignorare per sapere quali proporre.
  List<VoceElenco> elenco({bool ogniMarca = false}) {
    final dati = _dati, confronto = _confronto;
    if (dati == null || confronto == null) return const [];
    return creaElenco(
      dati: dati,
      confronto: confronto,
      centro: riferimento,
      raggioKm: _raggio.toDouble(),
      ordine: _ordine,
      preferiti: _soloPreferiti ? _preferiti : null,
      soloSelf: _soloSelf,
      soloRecenti: _soloRecenti,
      marca: ogniMarca ? null : _marca,
    );
  }

  Future<Punto?> trovaPosizione() async {
    final (esito, punto) = await servizioPosizione.trova();
    _esitoPosizione = esito;
    _posizione = punto ?? _posizione;
    notifyListeners();
    return punto;
  }

  /// Se non si trova, la mappa resta com'è.
  Future<Punto?> trovaPosizionePrecisa() async {
    final (_, punto) = await servizioPosizione.trova(precisa: true);
    if (punto != null) {
      _posizione = punto;
      notifyListeners();
    }
    return punto;
  }
}
