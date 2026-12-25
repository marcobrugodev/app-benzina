import 'package:material_ui/material_ui.dart';

import '../../domain/comuni.dart';
import '../../domain/formati.dart';
import '../../domain/modelli.dart';
import '../../domain/veicolo.dart';
import '../comuni/ricerca_luogo.dart';
import '../impostazioni/impostazioni_view_model.dart';
import '../impostazioni/veicolo_page.dart';
import '../mappa/mappa_view_model.dart';
import '../scelte.dart';
import '../tema.dart';
import 'viaggio_view_model.dart';

/// Quello che si è deciso di fare uscendo dalla pagina.
sealed class UscitaViaggio {}

class MostraViaggio extends UscitaViaggio {
  MostraViaggio(this.viaggio, [this.distributore]);

  final Viaggio viaggio;
  final Distributore? distributore;
}

/// Partenza, arrivo e le soste che fanno spendere meno.
class ViaggioPage extends StatelessWidget {
  const ViaggioPage({
    super.key,
    required this.viewModel,
    required this.mappa,
    required this.impostazioni,
    required this.onIndicazioni,
  });

  final ViaggioViewModel viewModel;
  final MappaViewModel mappa;
  final ImpostazioniViewModel impostazioni;
  final Future<void> Function(BuildContext context, Viaggio v) onIndicazioni;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Viaggio')),
    body: ListenableBuilder(
      listenable: Listenable.merge([viewModel, mappa, impostazioni]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const Text(
            'Dimmi dove vai: ti dico dove conviene fare rifornimento lungo '
            'la strada.',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 16),
          _Campo(
            icona: Icons.trip_origin,
            etichetta: 'Partenza',
            testo:
                viewModel.partenza?.nome ??
                (mappa.posizione == null ? null : 'La mia posizione'),
            onTap: () => _scegliPartenza(context),
          ),
          const SizedBox(height: 8),
          _Campo(
            icona: Icons.flag,
            etichetta: 'Arrivo',
            testo: viewModel.arrivo?.nome,
            onTap: () async {
              final c = await _cerca(context);
              if (c != null) viewModel.arrivo = c;
            },
          ),
          const SizedBox(height: 8),
          _Campo(
            icona: Icons.directions_car,
            etichetta: 'Veicolo',
            testo: _testoVeicolo,
            vuoto: 'Aggiungi il tuo veicolo',
            onTap: () async {
              final prima = impostazioni.veicolo;
              await scegliVeicolo(context, impostazioni);
              if (impostazioni.veicolo != prima) viewModel.azzera();
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Quanto carburante hai adesso?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          SceltaTasti<double>(
            valore: viewModel.livello,
            voci: {
              0.1: 'Riserva',
              0.25: '1/4',
              0.5: 'Metà',
              0.75: '3/4',
              1: 'Pieno',
            },
            onScelta: (v) => viewModel.livello = v,
          ),
          const SizedBox(height: 16),
          if (viewModel.inCorso)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (viewModel.viaggio case final v?)
            _Risultato(
              v,
              veicolo: impostazioni.veicolo!,
              onMappa: ([d]) => Navigator.pop(context, MostraViaggio(v, d)),
              onIndicazioni: () => onIndicazioni(context, v),
            )
          else ...[
            if (viewModel.errore case final e?)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(switch (e) {
                  ErroreViaggio.nessunaStrada =>
                    'Non trovo una strada tra questi due posti. I viaggi '
                        'con il traghetto, tranne lo Stretto di Messina, '
                        'non sono calcolabili.',
                  ErroreViaggio.guasto =>
                    'Non riesco a calcolare il viaggio. Riprova.',
                }, style: const TextStyle(fontSize: 16)),
              ),
            FilledButton.icon(
              onPressed: _pronto ? _calcola : null,
              icon: const Icon(Icons.route),
              label: const Text('Trova le soste'),
            ),
          ],
        ],
      ),
    ),
  );

  String? get _testoVeicolo {
    final v = impostazioni.veicolo;
    if (v == null) return null;
    if (v.consumo != null) return '${v.titolo} · ${descrizioneVeicolo(v)}';
    final stima = testoNumero(ViaggioViewModel.consumoStimato(v.gruppo));
    return '${v.titolo} · ${descrizioneVeicolo(v)} · consumo stimato '
        '$stima km/${v.aChili ? 'kg' : 'l'}';
  }

  bool get _pronto =>
      viewModel.arrivo != null &&
      (viewModel.partenza != null || mappa.posizione != null) &&
      impostazioni.veicolo != null &&
      mappa.dati != null;

  void _calcola() => viewModel.calcola(
    dati: mappa.dati!,
    veicolo: impostazioni.veicolo!,
    posizione: mappa.posizione,
  );

  Future<void> _scegliPartenza(BuildContext context) async {
    if (mappa.posizione != null) {
      final qui = await scegliDaElenco(context, 'Da dove parti?', const {
        'La mia posizione': true,
        'Cerca un altro posto': false,
      }, viewModel.partenza == null);
      if (qui == null || !context.mounted) return;
      if (qui) {
        viewModel.partenza = null;
        return;
      }
    }
    final c = await _cerca(context);
    if (c != null) viewModel.partenza = c;
  }

  Future<Luogo?> _cerca(BuildContext context) async {
    final comuni = mappa.comuni;
    if (comuni == null) return null;
    return Navigator.of(context).push<Luogo>(
      MaterialPageRoute(
        builder: (_) =>
            RicercaLuogo(comuni: comuni, indirizzi: mappa.indirizzi),
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo({
    required this.icona,
    required this.etichetta,
    required this.testo,
    required this.onTap,
    this.vuoto = 'Scegli una città',
  });

  final IconData icona;
  final String etichetta;
  final String? testo;
  final String vuoto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    return ListTile(
      minTileHeight: 64,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colori.outline, width: 1.5),
      ),
      leading: Icon(icona),
      title: Text(
        etichetta,
        style: TextStyle(fontSize: 14, color: colori.onSurfaceVariant),
      ),
      subtitle: Text(
        testo ?? vuoto,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: testo == null ? colori.onSurfaceVariant : colori.onSurface,
        ),
      ),
      trailing: const Icon(Icons.expand_more),
      onTap: onTap,
    );
  }
}

class _Risultato extends StatelessWidget {
  const _Risultato(
    this.v, {
    required this.veicolo,
    required this.onMappa,
    required this.onIndicazioni,
  });

  final Viaggio v;
  final Veicolo veicolo;
  final void Function([Distributore? d]) onMappa;
  final VoidCallback onIndicazioni;

  @override
  Widget build(BuildContext context) {
    final tenue = TextStyle(
      fontSize: 14,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final piano = v.piano;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: inchiostro,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: giallo, width: 2),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white, fontSize: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _titolo,
                  style: const TextStyle(
                    color: giallo,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${v.percorso.km.round()} km · circa '
                  '${testoDurata(v.percorso.minuti)} di guida senza traffico',
                ),
                if (piano != null && piano.soste.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Spendi ${testoEuro(piano.centesimi)}',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (v.risparmio >= 50)
                    Text(
                      '${testoEuro(v.risparmio)} in meno della media lungo '
                      'il percorso',
                    ),
                ],
              ],
            ),
          ),
        ),
        for (final (i, s) in v.soste.indexed)
          _RigaTappa(s, numero: i + 1, onTap: () => onMappa(s.distributore)),
        if (piano == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Non trovo abbastanza distributori con questo carburante per '
              'arrivare tranquillo. Controlla serbatoio e consumo del '
              'veicolo.',
              style: TextStyle(fontSize: 16),
            ),
          ),
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: onIndicazioni,
          icon: const Icon(Icons.navigation),
          label: Text(
            v.soste.isEmpty ? 'Indicazioni' : 'Indicazioni con le soste',
          ),
        ),
        OutlinedButton.icon(
          onPressed: onMappa,
          icon: const Icon(Icons.map),
          label: const Text('Vedi sulla mappa'),
        ),
        if (v.convenienti.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              v.soste.isEmpty
                  ? 'A buon prezzo lungo la strada'
                  : 'Altri a buon prezzo lungo la strada',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          for (final t in v.convenienti)
            _RigaTappa(t, onTap: () => onMappa(t.distributore)),
        ],
        const SizedBox(height: 8),
        Text(
          'Percorso e tempi sono stimati sulle strade principali '
          '(© OpenStreetMap), senza traffico e pedaggi. Le soste tengono '
          'sempre un po\' di carburante di scorta. Controlla gli orari dei '
          'distributori: non sono tra i dati pubblici.',
          style: tenue,
        ),
      ],
    );
  }

  String get _titolo => switch ((v.piano, v.soste.length)) {
    (null, _) => 'Soste da controllare',
    (_, 0) => 'Ci arrivi senza fermarti',
    (_, 1) => 'Ti basta 1 sosta',
    (_, final n) => 'Ti bastano $n soste',
  };
}

class _RigaTappa extends StatelessWidget {
  const _RigaTappa(this.t, {required this.onTap, this.numero});

  final Tappa t;
  final VoidCallback onTap;
  final int? numero;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    final tenue = TextStyle(fontSize: 14, color: colori.onSurfaceVariant);
    final d = t.distributore, minuti = t.dove.minutiInPiu.round();
    final chili = Gruppi.alChilo(t.prezzo.carburante.gruppo);
    return Material(
      color: colori.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            spacing: 12,
            children: [
              if (numero != null)
                CircleAvatar(
                  radius: 18,
                  backgroundColor: giallo,
                  foregroundColor: inchiostro,
                  child: Text(
                    '$numero',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.bandiera.isEmpty ? 'Distributore' : d.bandiera,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (t.sosta case final s?)
                      Text(
                        'Metti ${s.quantita.round()} ${chili ? 'kg' : 'litri'}'
                        ' · ${testoEuro(s.centesimi)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Text(
                      [
                        t.dove.km < 1.5
                            ? 'vicino alla partenza'
                            : 'dopo ${t.dove.km.round()} km',
                        if (d.autostrada)
                          'in autostrada'
                        else if (minuti >= 1)
                          '$minuti min di deviazione'
                        else
                          'sulla strada',
                      ].join(' · '),
                      style: tenue,
                    ),
                    Text(
                      [
                        if (d.indirizzo.isNotEmpty) testoIndirizzo(d.indirizzo),
                        nomeProprio(d.comune),
                      ].join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tenue,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    testoPrezzo(t.prezzo.millesimi),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(t.prezzo.self ? 'self' : 'servito', style: tenue),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
