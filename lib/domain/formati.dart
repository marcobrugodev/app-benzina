/// Testi all'italiana, senza dipendenze esterne.
library;

/// 1799 -> "1,799"
String testoPrezzo(int millesimi) =>
    '${millesimi ~/ 1000},${(millesimi % 1000).toString().padLeft(3, '0')}';

/// 8995 -> "89,95 €"
String testoEuro(int centesimi) =>
    '${centesimi ~/ 100},${(centesimi % 100).toString().padLeft(2, '0')} €';

/// 45.0 -> "45", 45.5 -> "45,5"
String testoNumero(double v) =>
    (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString()).replaceAll(
      '.',
      ',',
    );

String testoData(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String testoDataOra(DateTime d) =>
    '${testoData(d)} alle ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String testoDistanza(double km) => km < 1
    ? '${(km * 100).round() * 10} m'
    : '${km.toStringAsFixed(km < 10 ? 1 : 0).replaceAll('.', ',')} km';

/// 460 -> "7 h 40 min"
String testoDurata(double minuti) {
  final m = minuti.round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

/// "adesso", "20 min fa", "1 ora fa", "3 giorni fa"
String testoTempoFa(Duration d) {
  if (d.inMinutes < 1) return 'adesso';
  if (d.inHours < 1) return '${d.inMinutes} min fa';
  if (d.inDays < 1) return d.inHours == 1 ? '1 ora fa' : '${d.inHours} ore fa';
  return d.inDays == 1 ? '1 giorno fa' : '${d.inDays} giorni fa';
}

/// Indirizzo da mostrare: senza il CAP che spesso segue il numero civico.
String testoIndirizzo(String testo) =>
    nomeProprio(testo.replaceFirst(RegExp(r'[\s,-]+\d{5}\s*$'), ''));

/// "REGGIO NELL'EMILIA" -> "Reggio nell'Emilia"
String nomeProprio(String testo) {
  const minuscole = {
    'di',
    'del',
    'della',
    'dei',
    'delle',
    'da',
    'de',
    'in',
    'a',
    'al',
    'e',
    'con',
    'la',
    'le',
    'sul',
    'sulla',
    'nel',
    'nell',
    'dell',
    'd',
    'su',
  };
  var prima = true;
  return testo.toLowerCase().replaceAllMapped(RegExp(r"[^\s'\-/.(]+"), (m) {
    final p = m[0]!;
    if (!prima && minuscole.contains(p)) return p;
    prima = false;
    return p[0].toUpperCase() + p.substring(1);
  });
}
