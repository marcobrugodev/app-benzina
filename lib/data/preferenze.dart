import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/elenco.dart';
import '../domain/modelli.dart';
import '../domain/veicolo.dart';

enum Tema { sistema, chiaro, scuro }

enum Navigatore { googleMaps, waze, altra }

/// Ultima zona guardata, per riaprire la mappa lì.
typedef Zona = ({double lat, double lon, double zoom});

/// Scelte dell'utente salvate sul telefono.
class Preferenze {
  Preferenze(this._p);

  static Future<Preferenze> apri() async =>
      Preferenze(await SharedPreferences.getInstance());

  final SharedPreferences _p;

  String get gruppo => _p.getString('gruppo') ?? Gruppi.benzina;
  set gruppo(String v) => _p.setString('gruppo', v);

  Tema get tema => _scelta(Tema.values, 'tema', Tema.sistema);
  set tema(Tema v) => _p.setString('tema', v.name);

  Navigatore get navigatore =>
      _scelta(Navigatore.values, 'navigatore', Navigatore.googleMaps);
  set navigatore(Navigatore v) => _p.setString('navigatore', v.name);

  /// Identificativi dei distributori preferiti.
  Set<int> get preferiti => {
    for (final id in _p.getStringList('preferiti') ?? const <String>[])
      ?int.tryParse(id),
  };
  set preferiti(Set<int> v) =>
      _p.setStringList('preferiti', [for (final id in v) '$id']);

  OrdineElenco get ordineElenco =>
      _scelta(OrdineElenco.values, 'elenco_ordine', OrdineElenco.distanza);
  set ordineElenco(OrdineElenco v) => _p.setString('elenco_ordine', v.name);

  int get raggioElenco => _p.getInt('elenco_raggio') ?? 10;
  set raggioElenco(int v) => _p.setInt('elenco_raggio', v);

  List<Veicolo> get veicoli {
    final testo = _p.getString('veicoli');
    if (testo == null) return [?_veicoloUnico];
    try {
      return [for (final v in jsonDecode(testo) as List) ?Veicolo.daJson(v)];
    } on FormatException {
      return [];
    }
  }

  set veicoli(List<Veicolo> v) =>
      _p.setString('veicoli', jsonEncode([for (final x in v) x.json]));

  /// Posizione nell'elenco del veicolo in uso.
  int get veicoloInUso => _p.getInt('veicolo_in_uso') ?? 0;
  set veicoloInUso(int v) => _p.setInt('veicolo_in_uso', v);

  /// Come si salvava quando il veicolo era uno solo.
  Veicolo? get _veicoloUnico {
    final capacita = _p.getDouble('veicolo_capacita');
    if (capacita == null) return null;
    return Veicolo(
      nome: _p.getString('veicolo_nome') ?? '',
      capacita: capacita,
      gruppo: _p.getBool('veicolo_chili') ?? false
          ? Gruppi.metano
          : Veicolo.carburanti.contains(gruppo) && !Gruppi.alChilo(gruppo)
          ? gruppo
          : Gruppi.benzina,
    );
  }

  Zona? get zona {
    final lat = _p.getDouble('zona_lat');
    final lon = _p.getDouble('zona_lon');
    final zoom = _p.getDouble('zona_zoom');
    if (lat == null || lon == null || zoom == null) return null;
    return (lat: lat, lon: lon, zoom: zoom);
  }

  set zona(Zona? v) {
    if (v == null) return;
    _p.setDouble('zona_lat', v.lat);
    _p.setDouble('zona_lon', v.lon);
    _p.setDouble('zona_zoom', v.zoom);
  }

  T _scelta<T extends Enum>(List<T> valori, String chiave, T predefinita) {
    final nome = _p.getString(chiave);
    return valori.where((v) => v.name == nome).firstOrNull ?? predefinita;
  }
}
