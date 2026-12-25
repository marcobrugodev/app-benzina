import 'dart:async';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/strade.dart';
import 'vista_mappa.dart';

/// La mappa vera: MapLibre con le strade di OpenFreeMap.
class MappaLibre extends StatefulWidget {
  const MappaLibre(this.richiesta, {super.key});

  final RichiestaMappa richiesta;

  @override
  State<MappaLibre> createState() => _MappaLibreState();
}

class _MappaLibreState extends State<MappaLibre> implements ComandiMappa {
  static const _sorgente = 'distributori', _strada = 'percorso';

  /// MapLibre conta lo zoom su un mondo largo 512 pixel, l'app su 256.
  static const _scarto = 1.0;

  MapLibreMapController? _mappa;
  bool _stilePronto = false;

  /// Icone già consegnate allo stile corrente.
  final _icone = <String>{};
  List<Coordinate> _percorsoDisegnato = const [];
  bool _disegno = false;
  bool _daRidisegnare = false;

  RichiestaMappa get _r => widget.richiesta;

  static CameraPosition _camera(Inquadratura i) =>
      CameraPosition(target: LatLng(i.lat, i.lon), zoom: i.zoom - _scarto);

  @override
  void didUpdateWidget(MappaLibre vecchio) {
    super.didUpdateWidget(vecchio);
    final prima = vecchio.richiesta;
    if (prima.scura != _r.scura) _stilePronto = false;
    if (prima.margini != _r.margini) {
      unawaited(_mappa?.updateContentInsets(_r.margini));
    }
    if (!identical(prima.segnaposto, _r.segnaposto) ||
        !identical(prima.percorso, _r.percorso)) {
      unawaited(_ridisegna());
    }
  }

  @override
  void dispose() {
    _mappa = null;
    super.dispose();
  }

  @override
  Future<void> vai(Inquadratura dove, {bool animata = true}) async {
    final u = CameraUpdate.newCameraPosition(_camera(dove));
    if (animata) {
      await _mappa?.animateCamera(
        u,
        duration: const Duration(milliseconds: 450),
      );
    } else {
      await _mappa?.moveCamera(u);
    }
  }

  Future<void> _creata(MapLibreMapController mappa) async {
    _mappa = mappa;
    mappa.onFeatureTapped.add((_, _, id, _, _) {
      for (final s in _r.segnaposto) {
        if (s.chiave == id) return s.onTocco();
      }
    });
    await mappa.updateContentInsets(_r.margini);
    if (mounted) _r.onPronta(this);
  }

  /// Lo stile nuovo parte vuoto: icone e segnaposto vanno rimessi.
  Future<void> _stileCaricato() async {
    _icone.clear();
    final mappa = _mappa;
    if (mappa == null) return;
    _percorsoDisegnato = const [];
    await mappa.addGeoJsonSource(_strada, _geoJson(const []));
    // Gialla con il bordo nero: si segue bene su entrambe le mappe.
    for (final (nome, colore, spessore) in [
      ('bordo', '#14130F', 9.0),
      ('strada', '#FFD60A', 5.0),
    ]) {
      await mappa.addLineLayer(
        _strada,
        'percorso-$nome',
        LineLayerProperties(
          lineColor: colore,
          lineWidth: spessore,
          lineCap: 'round',
          lineJoin: 'round',
        ),
        enableInteraction: false,
      );
    }
    await mappa.addGeoJsonSource(_sorgente, _geoJson(const []));
    await mappa.addSymbolLayer(
      _sorgente,
      'segnaposto',
      const SymbolLayerProperties(
        iconImage: ['get', 'icona'],
        iconAnchor: ['get', 'ancora'],
        symbolSortKey: ['get', 'ordine'],
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
    );
    _stilePronto = true;
    await _ridisegna();
  }

  static Map<String, dynamic> _geoJson(List<Segnaposto> elenco) => {
    'type': 'FeatureCollection',
    'features': [
      for (final s in elenco)
        {
          'type': 'Feature',
          'id': s.chiave,
          'geometry': {
            'type': 'Point',
            'coordinates': [s.lon, s.lat],
          },
          'properties': {
            'icona': s.icona.nome,
            'ancora': s.centrato ? 'center' : 'bottom',
            'ordine': s.ordine,
          },
        },
    ],
  };

  static Map<String, dynamic> _linea(List<Coordinate> punti) => {
    'type': 'FeatureCollection',
    'features': [
      if (punti.length > 1)
        {
          'type': 'Feature',
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final p in punti) [p.lon, p.lat],
            ],
          },
          'properties': <String, dynamic>{},
        },
    ],
  };

  /// Un disegno alla volta; se intanto cambia qualcosa si rifà alla fine.
  Future<void> _ridisegna() async {
    if (_disegno) {
      _daRidisegnare = true;
      return;
    }
    _disegno = true;
    try {
      do {
        _daRidisegnare = false;
        final mappa = _mappa;
        if (mappa == null || !_stilePronto) return;
        final percorso = _r.percorso;
        if (!identical(percorso, _percorsoDisegnato)) {
          await mappa.setGeoJsonSource(_strada, _linea(percorso));
          _percorsoDisegnato = percorso;
        }
        final elenco = _r.segnaposto;
        for (final s in elenco) {
          final i = s.icona;
          if (_icone.contains(i.nome)) continue;
          await mappa.addImage(i.nome, i.png, false, i.pixelRatio);
          _icone.add(i.nome);
        }
        await mappa.setGeoJsonSource(_sorgente, _geoJson(elenco));
      } while (_daRidisegnare);
    } on PlatformException catch (e) {
      // Stile in cambio: _stileCaricato ridisegna tutto.
      debugPrint('Segnaposto rimandati: ${e.code}');
    } finally {
      _disegno = false;
    }
    if (_daRidisegnare) await _ridisegna();
  }

  @override
  Widget build(BuildContext context) => MapLibreMap(
    styleString: _r.scura
        ? 'assets/mappa_scura.json'
        : 'assets/mappa_chiara.json',
    initialCameraPosition: _camera(_r.iniziale),
    minMaxZoomPreference: const MinMaxZoomPreference(4, 18),
    myLocationEnabled: _r.miaPosizione,
    trackCameraPosition: true,
    compassEnabled: false,
    tiltGesturesEnabled: false,
    rotateGesturesEnabled: false,
    symbolPlacementTransitionsEnabled: false,
    // La fonte è scritta per esteso nella schermata.
    attributionEnabled: false,
    annotationOrder: const [],
    foregroundLoadColor: _r.scura
        ? const Color(0xFF24231F)
        : const Color(0xFFF2F0EA),
    onMapCreated: _creata,
    onStyleLoadedCallback: _stileCaricato,
    onCameraMove: (c) => _r.onMovimento((
      lat: c.target.latitude,
      lon: c.target.longitude,
      zoom: c.zoom + _scarto,
    )),
    onCameraIdle: _r.onFerma,
    onMapClick: (_, _) => _r.onTocco(),
  );
}
