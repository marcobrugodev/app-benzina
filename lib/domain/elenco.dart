import 'confronto.dart';
import 'modelli.dart';

enum OrdineElenco { distanza, prezzo }

/// Una riga dell'elenco.
class VoceElenco {
  const VoceElenco(this.distributore, this.risultato, this.distanza);

  final Distributore distributore;

  /// Null se il distributore non comunica il carburante scelto: succede solo
  /// tra i preferiti, che si mostrano comunque.
  final Risultato? risultato;

  /// Chilometri in linea d'aria; null se non c'è un punto di riferimento.
  final double? distanza;

  bool get _affidabile => switch (risultato?.esito) {
    null || Esito.vecchio || Esito.anomalo => false,
    _ => true,
  };
}

/// Comunicato negli ultimi tre giorni, contati dal giorno dei dati: quelli
/// del ministero escono il giorno dopo.
bool recente(Prezzo p, DateTime data) =>
    !p.comunicato.isBefore(DateTime(data.year, data.month, data.day - 2));

/// Distributori attorno a un punto, filtrati e ordinati.
///
/// Con [preferiti] si vedono solo quelli, a qualunque distanza: chi li ha
/// scelti vuole ritrovarli anche da lontano.
List<VoceElenco> creaElenco({
  required DatiCarburanti dati,
  required Confronto confronto,
  required ({double lat, double lon})? centro,
  required double raggioKm,
  required OrdineElenco ordine,
  Set<int>? preferiti,
  bool soloSelf = false,
  bool soloRecenti = false,
  String? marca,
}) {
  if (centro == null && preferiti == null) return const [];
  final voci = <VoceElenco>[];
  for (final d
      in preferiti == null ? confronto.distributori : dati.distributori) {
    if (preferiti != null && !preferiti.contains(d.id)) continue;
    if (marca != null && d.bandiera != marca) continue;
    final km = centro == null
        ? null
        : distanzaKm(centro.lat, centro.lon, d.lat, d.lon);
    if (preferiti == null && km! > raggioKm) continue;
    final r = confronto.risultato(d);
    if (soloSelf && !(r?.prezzo.self ?? false)) continue;
    if (soloRecenti && !(r != null && recente(r.prezzo, dati.data))) continue;
    voci.add(VoceElenco(d, r, km));
  }
  int perDistanza(VoceElenco a, VoceElenco b) =>
      (a.distanza ?? 0).compareTo(b.distanza ?? 0);
  // I prezzi vecchi o errati in fondo: non devono sembrare i più convenienti.
  int perPrezzo(VoceElenco a, VoceElenco b) {
    if (a._affidabile != b._affidabile) return a._affidabile ? -1 : 1;
    final c = (a.risultato?.prezzo.millesimi ?? 1 << 30).compareTo(
      b.risultato?.prezzo.millesimi ?? 1 << 30,
    );
    return c != 0 ? c : perDistanza(a, b);
  }

  return voci..sort(ordine == OrdineElenco.prezzo ? perPrezzo : perDistanza);
}
