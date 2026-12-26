import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../configurazione.dart';
import '../../data/preferenze.dart';
import '../../data/servizio_pubblicita.dart';
import '../../data/servizio_recensione.dart';
import '../../domain/confronto.dart';
import '../../domain/formati.dart';
import '../scelte.dart';
import '../tema.dart';
import 'impostazioni_view_model.dart';
import 'veicolo_page.dart';

class ImpostazioniPage extends StatelessWidget {
  const ImpostazioniPage({
    super.key,
    required this.viewModel,
    required this.pubblicita,
    required this.dataDati,
  });

  final ImpostazioniViewModel viewModel;
  final ServizioPubblicita pubblicita;
  final DateTime? dataDati;

  static final _paginaDati = Uri.parse(
    'https://www.mimit.gov.it/it/open-data/elenco-dataset/carburanti-prezzi-praticati-e-anagrafica-degli-impianti',
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Impostazioni')),
      body: ListenableBuilder(
        listenable: Listenable.merge([viewModel, pubblicita]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const _Titolo('I miei veicoli'),
            _Veicoli(viewModel),
            const _Titolo('Navigazione'),
            SceltaTasti<Navigatore>(
              valore: viewModel.navigatore,
              voci: const {
                Navigatore.googleMaps: 'Google Maps',
                Navigatore.waze: 'Waze',
                Navigatore.altra: 'Altra app',
              },
              onScelta: (v) => viewModel.navigatore = v,
            ),
            const _Titolo('Aspetto'),
            SceltaTasti<Tema>(
              valore: viewModel.tema,
              voci: const {
                Tema.sistema: 'Come il telefono',
                Tema.chiaro: 'Chiaro',
                Tema.scuro: 'Scuro',
              },
              onScelta: (v) => viewModel.tema = v,
            ),
            const _Titolo('Cosa significano i colori'),
            const Text(
              'Ogni prezzo è confrontato con la media dei distributori entro 5 km, a parità di carburante e di modalità (self o servito).',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 12),
            for (final (esito, testo) in _legenda) _VoceLegenda(esito, testo),
            if (Configurazione.pubblicata) ...[
              const _Titolo('Ti piace l\'app?'),
              const _Collegamento(
                'Lascia una recensione',
                ServizioRecensione.apriStore,
              ),
            ],
            const _Titolo('Dati e privacy'),
            Text(
              [
                'Fonte: MIMIT - Osservaprezzi Carburanti.',
                if (dataDati case final d?) 'Dati del ${testoData(d)}.',
                'I prezzi sono pubblicati una volta al giorno e quello alla pompa può essere diverso.',
              ].join(' '),
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            _Collegamento(
              'Dati aperti del ministero (licenza IODL 2.0)',
              () => _apri(context, _paginaDati),
            ),
            _Collegamento(
              'Mappa: © OpenStreetMap e collaboratori',
              () => _apri(
                context,
                Uri.https('www.openstreetmap.org', '/copyright'),
              ),
            ),
            if (Configurazione.urlPrivacy.isNotEmpty)
              _Collegamento(
                'Informativa sulla privacy',
                () => _apri(context, Uri.parse(Configurazione.urlPrivacy)),
              ),
            if (pubblicita.sceltePrivacyDisponibili)
              _Collegamento(
                'Scelte sulla pubblicità',
                () => _scelte(context),
              ),
            _Collegamento(
              'Licenze software',
              () => showLicensePage(context: context),
            ),
          ],
        ),
      ),
    );
  }

  static const _legenda = [
    (Esito.conveniente, 'Almeno 2 centesimi sotto la media'),
    (Esito.medio, 'Nella media'),
    (Esito.caro, 'Almeno 2 centesimi sopra la media'),
    (Esito.senzaConfronto, 'Meno di 3 prezzi vicini: nessun confronto'),
    (Esito.vecchio, 'Prezzo comunicato da oltre 8 giorni'),
    (Esito.anomalo, 'Prezzo probabilmente sbagliato, da verificare'),
  ];

  Future<void> _scelte(BuildContext context) async {
    final messaggi = ScaffoldMessenger.of(context);
    if (await pubblicita.mostraSceltePrivacy()) return;
    messaggi
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'La finestra non è ancora pronta. Riprova tra qualche secondo.',
          ),
        ),
      );
  }

  static Future<void> _apri(BuildContext context, Uri uri) async {
    final messaggi = ScaffoldMessenger.of(context);
    var aperto = false;
    try {
      aperto = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!aperto) {
      messaggi.showSnackBar(
        const SnackBar(content: Text('Impossibile aprire la pagina.')),
      );
    }
  }
}

class _Titolo extends StatelessWidget {
  const _Titolo(this.testo);
  final String testo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 32, bottom: 12),
    child: Semantics(
      header: true,
      child: Text(
        testo,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
    ),
  );
}

class _VoceLegenda extends StatelessWidget {
  const _VoceLegenda(this.esito, this.testo);
  final Esito esito;
  final String testo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 32,
          decoration: BoxDecoration(
            color: esito.colore,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            esito.icona,
            color: Colors.white,
            size: esito == Esito.medio ? 12 : 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(testo, style: const TextStyle(fontSize: 16))),
      ],
    ),
  );
}

class _Collegamento extends StatelessWidget {
  const _Collegamento(this.testo, this.onTap);
  final String testo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 56,
    title: Text(testo, style: const TextStyle(fontSize: 16)),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class _Veicoli extends StatelessWidget {
  const _Veicoli(this.viewModel);
  final ImpostazioniViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (viewModel.veicoli.isEmpty)
          const Text(
            'Aggiungi il tuo veicolo per vedere quanto costa il pieno.',
            style: TextStyle(fontSize: 16),
          ),
        for (final (i, v) in viewModel.veicoli.indexed)
          Material(
            color: i == viewModel.inUso ? giallo : colori.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: i == viewModel.inUso ? giallo : colori.outline,
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              selected: i == viewModel.inUso,
              textColor: colori.onSurface,
              iconColor: colori.onSurface,
              selectedColor: inchiostro,
              minTileHeight: 64,
              contentPadding: const EdgeInsets.only(left: 16, right: 4),
              leading: Icon(
                i == viewModel.inUso
                    ? Icons.check_circle
                    : Icons.circle_outlined,
              ),
              title: Text(
                v.titolo,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                descrizioneVeicolo(v),
                style: const TextStyle(fontSize: 14),
              ),
              trailing: IconButton(
                tooltip: 'Modifica ${v.titolo}',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => apriVeicolo(context, viewModel, posizione: i),
                icon: const Icon(Icons.edit),
              ),
              onTap: () => viewModel.usa(i),
            ),
          ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: () => apriVeicolo(context, viewModel),
          icon: const Icon(Icons.add),
          label: const Text('Aggiungi veicolo'),
        ),
      ],
    );
  }
}
