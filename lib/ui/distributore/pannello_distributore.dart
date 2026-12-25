import 'package:material_ui/material_ui.dart';

import '../../domain/confronto.dart';
import '../../domain/formati.dart';
import '../../domain/modelli.dart';
import '../../domain/veicolo.dart';
import '../tema.dart';
import 'tasto_preferito.dart';

/// Tutto su un distributore, in un solo pannello.
class PannelloDistributore extends StatelessWidget {
  const PannelloDistributore({
    super.key,
    required this.distributore,
    required this.gruppo,
    required this.risultato,
    required this.adesso,
    required this.veicolo,
    required this.distanza,
    required this.preferito,
    required this.onPreferito,
    required this.onNaviga,
    required this.onChiudi,
    required this.onVeicolo,
    this.onMappa,
  });

  final Distributore distributore;
  final String gruppo;

  /// Null se il distributore non vende il carburante scelto.
  final Risultato? risultato;
  final DateTime adesso;
  final Veicolo? veicolo;

  /// Chilometri in linea d'aria; null se la posizione non è nota.
  final double? distanza;
  final bool preferito;
  final VoidCallback onPreferito;
  final VoidCallback onNaviga;
  final VoidCallback onChiudi;

  /// Aggiunge il primo veicolo o ne sceglie un altro.
  final VoidCallback onVeicolo;

  /// Porta al distributore sulla mappa; null se la si sta già guardando.
  final VoidCallback? onMappa;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    return Material(
      color: colori.surface,
      elevation: 12,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _testata(context),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (risultato case final r?) _Evidenza(r, gruppo),
                  if (risultato case final r?) _pieno(context, r.prezzo),
                  const SizedBox(height: 8),
                  _Tabella(distributore, gruppo, adesso),
                ],
              ),
            ),
          ),
          Padding(
            // Distanza dal banner, per evitare tocchi involontari.
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Row(
              spacing: 12,
              children: [
                if (onMappa != null)
                  IconButton.outlined(
                    tooltip: 'Vedi sulla mappa',
                    constraints: const BoxConstraints(
                      minWidth: 56,
                      minHeight: 56,
                    ),
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onMappa,
                    icon: const Icon(Icons.map),
                  ),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onNaviga,
                    icon: const Icon(Icons.navigation),
                    label: const Text('Indicazioni'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _testata(BuildContext context) {
    final d = distributore;
    final tenue = Theme.of(context).colorScheme.onSurfaceVariant;
    final luogo = [
      if (d.indirizzo.isNotEmpty) nomeProprio(d.indirizzo),
      '${nomeProprio(d.comune)} (${d.provincia})',
    ].join(', ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragEnd: (t) {
        if ((t.primaryVelocity ?? 0) > 200) onChiudi();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(right: 12, bottom: 4),
              decoration: BoxDecoration(
                color: tenue.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.bandiera.isEmpty ? 'Distributore' : d.bandiera,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (d.autostrada)
                          Text(
                            'In autostrada',
                            style: TextStyle(fontSize: 14, color: tenue),
                          ),
                        Text(
                          luogo,
                          style: TextStyle(fontSize: 14, color: tenue),
                        ),
                        if (distanza case final km?)
                          Text(
                            '${testoDistanza(km)} in linea d\'aria',
                            style: TextStyle(fontSize: 14, color: tenue),
                          ),
                      ],
                    ),
                  ),
                ),
                TastoPreferito(attivo: preferito, onTap: onPreferito),
                IconButton(
                  tooltip: 'Chiudi',
                  iconSize: 28,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: onChiudi,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pieno(BuildContext context, Prezzo prezzo) {
    if (prezzo.anomalo) return const SizedBox.shrink();
    final v = veicolo;
    if (v == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: onVeicolo,
          icon: const Icon(Icons.directions_car),
          label: const Text('Scopri quanto ti costa il pieno'),
        ),
      );
    }
    final costo = v.costoPieno(prezzo);
    if (costo == null) return const SizedBox.shrink();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onVeicolo,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.directions_car),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Il pieno ti costa ${testoEuro(costo)}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${v.titolo} · ${testoNumero(v.capacita)} '
                    '${v.aChili ? 'kg' : 'litri'}',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.expand_more),
          ],
        ),
      ),
    );
  }
}

/// Il prezzo del carburante scelto e il confronto con i vicini.
class _Evidenza extends StatelessWidget {
  const _Evidenza(this.r, this.gruppo);

  final Risultato r;
  final String gruppo;

  String get _spiegazione {
    final media = r.mediaMillesimi;
    if (media == null) return r.esito.descrizione;
    final scarto = (r.prezzo.millesimi - media).round();
    final confronto = 'media entro 5 km: ${testoPrezzo(media.round())}';
    if (scarto == 0) return '${r.esito.descrizione} · $confronto';
    final centesimi = testoNumero(scarto.abs() / 10);
    return '${r.esito.descrizione}: $centesimi cent ${scarto < 0 ? 'in meno' : 'in più'} · $confronto';
  }

  @override
  Widget build(BuildContext context) {
    const bianco = Colors.white;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: r.esito.colore,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            r.esito.icona,
            color: bianco,
            size: r.esito == Esito.medio ? 20 : 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$gruppo ${r.prezzo.self ? 'self' : 'servito'}',
                  style: const TextStyle(
                    color: bianco,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${testoPrezzo(r.prezzo.millesimi)} ${Gruppi.unita(gruppo)}',
                  style: const TextStyle(
                    color: bianco,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  _spiegazione,
                  style: const TextStyle(color: bianco, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tutti i carburanti, con self, servito e data.
class _Tabella extends StatelessWidget {
  const _Tabella(this.distributore, this.gruppo, this.adesso);

  final Distributore distributore;
  final String gruppo;
  final DateTime adesso;

  @override
  Widget build(BuildContext context) {
    final perNome = <String, List<Prezzo>>{};
    for (final p in distributore.prezzi) {
      perNome.putIfAbsent(p.carburante.nome, () => []).add(p);
    }
    final tenue = Theme.of(context).colorScheme.onSurfaceVariant;
    final intestazione = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: tenue,
    );
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: FlexColumnWidth(),
        1: IntrinsicColumnWidth(),
        2: IntrinsicColumnWidth(),
      },
      children: [
        TableRow(
          children: [
            const SizedBox(height: 28),
            _cella(Text('Self', style: intestazione)),
            _cella(Text('Servito', style: intestazione)),
          ],
        ),
        for (final MapEntry(key: nome, value: prezzi) in perNome.entries)
          TableRow(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: tenue.withValues(alpha: 0.2)),
              ),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Gruppi.alChilo(prezzi.first.carburante.gruppo)
                          ? '$nome (al kg)'
                          : nome,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: prezzi.first.carburante.gruppo == gruppo
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                    Text(
                      _data(prezzi),
                      style: TextStyle(fontSize: 13, color: tenue),
                    ),
                  ],
                ),
              ),
              for (final self in [true, false])
                _cella(
                  _prezzo(
                    prezzi.where((p) => p.self == self).firstOrNull,
                    tenue,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  String _data(List<Prezzo> prezzi) {
    final ultimo = prezzi
        .map((p) => p.comunicato)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final vecchio = prezzi.every((p) => p.vecchio(adesso));
    return '${vecchio ? 'Vecchio: aggiornato il' : 'Aggiornato il'} ${testoDataOra(ultimo)}';
  }

  static Widget _cella(Widget figlio) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Align(alignment: Alignment.centerRight, child: figlio),
  );

  Widget _prezzo(Prezzo? p, Color tenue) {
    if (p == null) return Text('–', style: TextStyle(color: tenue));
    final spento = !p.valido(adesso);
    return Text(
      '${testoPrezzo(p.millesimi)}${p.anomalo ? ' ?' : ''}',
      semanticsLabel:
          '${testoPrezzo(p.millesimi)}${p.anomalo ? ', da verificare' : ''}',
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: spento ? tenue : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
