import 'package:material_ui/material_ui.dart';

import '../../domain/confronto.dart';
import '../../domain/elenco.dart';
import '../../domain/formati.dart';
import '../../domain/veicolo.dart';
import '../mappa/mappa_view_model.dart';
import '../mappa/selettore_carburante.dart';
import '../scelte.dart';
import '../tema.dart';

/// I distributori come elenco, invece che sulla mappa.
class ElencoDistributori extends StatelessWidget {
  const ElencoDistributori({
    super.key,
    required this.viewModel,
    required this.veicolo,
    required this.barra,
    required this.onCerca,
    required this.onPosizione,
    required this.onMappa,
  });

  final MappaViewModel viewModel;
  final Veicolo? veicolo;

  /// La stessa barra di ricerca della mappa.
  final Widget barra;
  final VoidCallback onCerca;
  final VoidCallback onPosizione;
  final VoidCallback onMappa;

  MappaViewModel get _vm => viewModel;

  @override
  Widget build(BuildContext context) {
    final voci = _vm.elenco();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top + 8),
              barra,
              const SizedBox(height: 12),
              SelettoreCarburante(
                gruppo: _vm.gruppo,
                altri: _vm.altriGruppi,
                onScelta: _vm.scegliGruppo,
              ),
              const SizedBox(height: 4),
              _filtri(context),
              Expanded(
                child: voci.isEmpty
                    ? _vuoto()
                    : ListView.builder(
                        // Cambiando ordine o zona si riparte dall'alto.
                        key: ValueKey((
                          _vm.ordine,
                          _vm.gruppo,
                          _vm.luogo,
                          _vm.raggio,
                          _vm.soloPreferiti,
                        )),
                        // In fondo resta lo spazio per il tasto Mappa.
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                        itemCount: voci.length + 1,
                        itemBuilder: (context, i) => i == 0
                            ? _titolo(context, voci.length)
                            : _Riga(
                                voce: voci[i - 1],
                                gruppo: _vm.gruppo,
                                veicolo: veicolo,
                                preferito: _vm.preferiti.contains(
                                  voci[i - 1].distributore.id,
                                ),
                                onTap: () =>
                                    _vm.seleziona(voci[i - 1].distributore),
                              ),
                      ),
              ),
            ],
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 16,
            child: Center(
              child: TastoGalleggiante(
                icona: Icons.map,
                testo: 'Mappa',
                inRisalto: true,
                onTap: onMappa,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filtri(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      spacing: 8,
      children: [
        _Filtro(
          testo: 'Più vicini',
          attivo: _vm.ordine == OrdineElenco.distanza,
          onTap: () => _vm.scegliOrdine(OrdineElenco.distanza),
        ),
        _Filtro(
          testo: 'Meno cari',
          attivo: _vm.ordine == OrdineElenco.prezzo,
          onTap: () => _vm.scegliOrdine(OrdineElenco.prezzo),
        ),
        const SizedBox(height: 28, child: VerticalDivider(width: 8)),
        _Filtro(
          testo: 'Preferiti',
          icona: _vm.soloPreferiti ? Icons.star : Icons.star_border,
          attivo: _vm.soloPreferiti,
          onTap: () => _vm.mostraSoloPreferiti(!_vm.soloPreferiti),
        ),
        // I preferiti si vedono a qualunque distanza.
        if (!_vm.soloPreferiti)
          _Filtro(
            testo: 'Entro ${_vm.raggio} km',
            menu: true,
            onTap: () async {
              final v = await scegliDaElenco(context, 'Quanto lontano?', {
                for (final r in MappaViewModel.raggi) 'Entro $r km': r,
              }, _vm.raggio);
              if (v != null) _vm.scegliRaggio(v);
            },
          ),
        _Filtro(
          testo: 'Solo self',
          attivo: _vm.soloSelf,
          onTap: () => _vm.mostraSoloSelf(!_vm.soloSelf),
        ),
        _Filtro(
          testo: 'Prezzi recenti',
          attivo: _vm.soloRecenti,
          onTap: () => _vm.mostraSoloRecenti(!_vm.soloRecenti),
        ),
        _Filtro(
          testo: _vm.marca ?? 'Marca',
          attivo: _vm.marca != null,
          menu: true,
          onTap: () => _scegliMarca(context),
        ),
      ],
    ),
  );

  Future<void> _scegliMarca(BuildContext context) async {
    final quanti = <String, int>{};
    for (final v in _vm.elenco(ogniMarca: true)) {
      final m = v.distributore.bandiera;
      if (m.isNotEmpty) quanti[m] = (quanti[m] ?? 0) + 1;
    }
    final marche = quanti.keys.toList()
      ..sort((a, b) => quanti[b]!.compareTo(quanti[a]!));
    // La stringa vuota sta per "tutte": null vuol dire scelta annullata.
    final v = await scegliDaElenco(context, 'Quale marca?', {
      'Tutte le marche': '',
      for (final m in marche) '$m (${quanti[m]})': m,
    }, _vm.marca ?? '');
    if (v != null) _vm.scegliMarca(v.isEmpty ? null : v);
  }

  Widget _titolo(BuildContext context, int quanti) {
    final data = _vm.dati?.data;
    final dove = _vm.soloPreferiti
        ? 'tra i preferiti'
        : _vm.luogo == null
        ? 'vicino a te'
        : 'vicino a ${_vm.luogo!.nome}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Text(
        [
          '${quanti == 1 ? '1 distributore' : '$quanti distributori'} $dove'
              '${_vm.soloRecenti ? ', prezzi degli ultimi 3 giorni' : ''}',
          'Fonte: MIMIT - Osservaprezzi Carburanti'
              '${data == null ? '' : ' · ${testoData(data)}'}'
              '${_vm.aggiornamentoFallito ? ' · non in linea' : ''}',
        ].join('\n'),
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _vuoto() {
    if (_vm.stato == StatoDati.caricamento) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_vm.dati == null) {
      return _Vuoto(
        icona: Icons.cloud_off,
        testo: 'Prezzi non disponibili. Controlla la connessione.',
        azioni: {'Riprova': _vm.avvia},
      );
    }
    if (_vm.soloPreferiti && _vm.preferiti.isEmpty) {
      return _Vuoto(
        icona: Icons.star_border,
        testo:
            'Non hai ancora preferiti. Apri un distributore e tocca la '
            'stella per ritrovarlo qui.',
        azioni: {'Mostra tutti': () => _vm.mostraSoloPreferiti(false)},
      );
    }
    if (_vm.riferimento == null && !_vm.soloPreferiti) {
      return _Vuoto(
        icona: Icons.location_searching,
        testo: 'Per vedere i distributori vicini serve sapere dove cercare.',
        azioni: {'Usa la mia posizione': onPosizione, 'Cerca città': onCerca},
      );
    }
    final piuLontano = MappaViewModel.raggi
        .where((r) => r > _vm.raggio)
        .firstOrNull;
    return _Vuoto(
      icona: Icons.search_off,
      testo: 'Nessun distributore con queste scelte.',
      azioni: {
        if (_vm.soloSelf ||
            _vm.soloRecenti ||
            _vm.marca != null ||
            _vm.soloPreferiti)
          'Togli i filtri': () {
            _vm.mostraSoloSelf(false);
            _vm.mostraSoloRecenti(false);
            _vm.scegliMarca(null);
            _vm.mostraSoloPreferiti(false);
          },
        if (!_vm.soloPreferiti && piuLontano != null)
          'Cerca entro $piuLontano km': () => _vm.scegliRaggio(piuLontano),
      },
    );
  }
}

class _Riga extends StatelessWidget {
  const _Riga({
    required this.voce,
    required this.gruppo,
    required this.veicolo,
    required this.preferito,
    required this.onTap,
  });

  final VoceElenco voce;
  final String gruppo;
  final Veicolo? veicolo;
  final bool preferito;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    final tenue = TextStyle(fontSize: 14, color: colori.onSurfaceVariant);
    final d = voce.distributore;
    final prezzo = voce.risultato?.prezzo;
    final pieno = prezzo == null || prezzo.anomalo
        ? null
        : veicolo?.costoPieno(prezzo);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colori.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (preferito) ...[
                            const _Stellina(),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              d.bandiera.isEmpty ? 'Distributore' : d.bandiera,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        [
                          if (d.indirizzo.isNotEmpty)
                            testoIndirizzo(d.indirizzo),
                          nomeProprio(d.comune),
                        ].join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: tenue,
                      ),
                      Text(
                        [
                          if (voce.distanza case final km?) testoDistanza(km),
                          if (d.autostrada) 'in autostrada',
                          // Il self è la norma: si segnala solo l'eccezione.
                          if (prezzo != null && !prezzo.self) 'servito',
                          if (pieno != null) 'pieno ${testoEuro(pieno)}',
                        ].join(' · '),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (voce.risultato case final r?)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Semantics(
                        label: r.esito.descrizione,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 5, 10, 5),
                          decoration: BoxDecoration(
                            color: r.esito.colore,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 24,
                                child: Icon(
                                  r.esito.icona,
                                  color: Colors.white,
                                  size: switch (r.esito) {
                                    Esito.medio => 11,
                                    Esito.vecchio || Esito.anomalo => 17,
                                    _ => 24,
                                  },
                                ),
                              ),
                              Text(
                                testoPrezzo(r.prezzo.millesimi),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  SizedBox(
                    width: 90,
                    child: Text(
                      'Non vende $gruppo',
                      textAlign: TextAlign.end,
                      style: tenue,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Segna i preferiti: nera su giallo, perché il giallo su bianco non si vede.
class _Stellina extends StatelessWidget {
  const _Stellina();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2),
    decoration: const BoxDecoration(color: giallo, shape: BoxShape.circle),
    child: const Icon(
      Icons.star,
      size: 15,
      color: inchiostro,
      semanticLabel: 'Preferito',
    ),
  );
}

class _Filtro extends StatelessWidget {
  const _Filtro({
    required this.testo,
    required this.onTap,
    this.attivo = false,
    this.menu = false,
    this.icona,
  });

  final String testo;
  final VoidCallback onTap;
  final bool attivo;
  final bool menu;
  final IconData? icona;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    final davanti = attivo ? inchiostro : colori.onSurface;
    return Semantics(
      button: true,
      selected: attivo,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          // Si vede alto 40, ma si tocca su 48.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Ink(
              decoration: BoxDecoration(
                color: attivo ? giallo : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: attivo ? giallo : colori.outline,
                  width: 1.5,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (icona != null) ...[
                    Icon(icona, size: 20, color: davanti),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    testo,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: davanti,
                    ),
                  ),
                  if (menu) Icon(Icons.expand_more, size: 20, color: davanti),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Vuoto extends StatelessWidget {
  const _Vuoto({
    required this.icona,
    required this.testo,
    required this.azioni,
  });

  final IconData icona;
  final String testo;
  final Map<String, VoidCallback> azioni;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 88),
      child: Column(
        spacing: 12,
        children: [
          Icon(icona, size: 48),
          Text(
            testo,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
          for (final MapEntry(:key, :value) in azioni.entries)
            FilledButton(onPressed: value, child: Text(key)),
        ],
      ),
    ),
  );
}

/// Ombra sfumata dei tasti sospesi: li stacca da mappa ed elenco senza un
/// contorno netto.
class OmbraMorbida extends StatelessWidget {
  const OmbraMorbida({super.key, required this.child});

  static final raggio = BorderRadius.circular(16);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scuro = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: raggio,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: scuro ? 0.5 : 0.22),
            blurRadius: 5,
            offset: const Offset(0, 1),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: scuro ? 0.6 : 0.28),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      // Al buio le ombre non si vedono: aiuta un filo di luce sul bordo.
      position: DecorationPosition.background,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: raggio,
          border: scuro
              ? Border.all(color: Colors.white.withValues(alpha: 0.16))
              : null,
        ),
        child: child,
      ),
    );
  }
}

/// Tasto con scritta sospeso sopra la mappa o l'elenco.
class TastoGalleggiante extends StatelessWidget {
  const TastoGalleggiante({
    super.key,
    required this.icona,
    required this.testo,
    required this.onTap,
    this.attivo,
    this.inRisalto = false,
  });

  final IconData icona;
  final String testo;
  final VoidCallback onTap;

  /// Null se non è un interruttore.
  final bool? attivo;

  /// Giallo pieno, per il tasto più importante della schermata.
  final bool inRisalto;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    final acceso = inRisalto || (attivo ?? false);
    final davanti = acceso ? inchiostro : colori.onSurface;
    return Semantics(
      button: true,
      toggled: attivo,
      child: OmbraMorbida(
        child: Material(
          color: acceso ? giallo : colori.surface,
          borderRadius: OmbraMorbida.raggio,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: inRisalto ? 24 : 14,
                vertical: 15,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(icona, color: davanti),
                  Flexible(
                    child: Text(
                      testo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: davanti,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
