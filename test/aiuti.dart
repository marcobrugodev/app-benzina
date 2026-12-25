import 'package:app_benzina/domain/modelli.dart';

final adesso = DateTime(2026, 12, 25, 12);

Prezzo prezzo(
  int millesimi, {
  String gruppo = Gruppi.benzina,
  String? nome,
  bool self = true,
  bool anomalo = false,
  DateTime? quando,
}) => Prezzo(
  carburante: Carburante(nome: nome ?? gruppo, gruppo: gruppo),
  self: self,
  millesimi: millesimi,
  anomalo: anomalo,
  comunicato: quando ?? adesso.subtract(const Duration(days: 1)),
);

/// Distributore a [km] chilometri a nord del centro di Roma.
Distributore impianto(
  int id,
  List<Prezzo> prezzi, {
  double km = 0,
  double lat = 41.9,
  double lon = 12.5,
  String comune = 'ROMA',
  String provincia = 'RM',
}) => Distributore(
  id: id,
  bandiera: 'Q8',
  nome: 'IMPIANTO $id',
  indirizzo: 'VIA ROMA $id',
  comune: comune,
  provincia: provincia,
  lat: lat + km / 111.195,
  lon: lon,
  autostrada: false,
  prezzi: prezzi,
);
