import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../configurazione.dart';
import '../../data/preferenze.dart';
import '../../data/servizio_pubblicita.dart';
import '../../domain/confronto.dart';
import '../../domain/formati.dart';
import '../../domain/veicolo.dart';
import '../tema.dart';
import 'impostazioni_view_model.dart';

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
            const _Titolo('Il mio veicolo'),
            _ModuloVeicolo(viewModel),
            const _Titolo('Navigazione'),
            _Scelta<Navigatore>(
              valore: viewModel.navigatore,
              voci: const {
                Navigatore.googleMaps: 'Google Maps',
                Navigatore.waze: 'Waze',
                Navigatore.altra: 'Altra app',
              },
              onScelta: (v) => viewModel.navigatore = v,
            ),
            const _Titolo('Aspetto'),
            _Scelta<Tema>(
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
                pubblicita.mostraSceltePrivacy,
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

class _Scelta<T extends Object> extends StatelessWidget {
  const _Scelta({
    required this.valore,
    required this.voci,
    required this.onScelta,
  });

  final T valore;
  final Map<T, String> voci;
  final ValueChanged<T> onScelta;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry(key: v, value: testo) in voci.entries)
        ChoiceChip(
          label: Text(testo, style: const TextStyle(fontSize: 16)),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          selected: v == valore,
          onSelected: (_) => onScelta(v),
        ),
    ],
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

class _ModuloVeicolo extends StatefulWidget {
  const _ModuloVeicolo(this.viewModel);
  final ImpostazioniViewModel viewModel;

  @override
  State<_ModuloVeicolo> createState() => _ModuloVeicoloState();
}

class _ModuloVeicoloState extends State<_ModuloVeicolo> {
  final _modulo = GlobalKey<FormState>();
  late final TextEditingController _nome;
  late final TextEditingController _capacita;
  late bool _aChili;

  @override
  void initState() {
    super.initState();
    final v = widget.viewModel.veicolo;
    _nome = TextEditingController(text: v?.nome);
    _capacita = TextEditingController(
      text: v == null ? '' : testoNumero(v.capacita),
    );
    _aChili = v?.aChili ?? false;
  }

  @override
  void dispose() {
    _nome.dispose();
    _capacita.dispose();
    super.dispose();
  }

  void _salva() {
    if (!_modulo.currentState!.validate()) return;
    widget.viewModel.veicolo = Veicolo(
      nome: _nome.text.trim(),
      capacita: Veicolo.leggiCapacita(_capacita.text)!,
      aChili: _aChili,
    );
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Veicolo salvato.')));
  }

  void _rimuovi() {
    widget.viewModel.veicolo = null;
    _nome.clear();
    _capacita.clear();
    setState(() => _aChili = false);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _modulo,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        TextFormField(
          controller: _nome,
          maxLength: 30,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Nome (facoltativo)',
            hintText: 'Panda',
            counterText: '',
          ),
        ),
        _Scelta<bool>(
          valore: _aChili,
          voci: const {false: 'Serbatoio in litri', true: 'Metano in kg'},
          onScelta: (v) => setState(() => _aChili = v),
        ),
        TextFormField(
          controller: _capacita,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Capacità',
            suffixText: _aChili ? 'kg' : 'litri',
          ),
          validator: (t) => Veicolo.leggiCapacita(t ?? '') == null
              ? 'Scrivi un numero, ad esempio ${_aChili ? 12 : 45}'
              : null,
          onFieldSubmitted: (_) => _salva(),
        ),
        FilledButton(onPressed: _salva, child: const Text('Salva veicolo')),
        if (widget.viewModel.veicolo != null)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _rimuovi,
            child: const Text('Rimuovi veicolo'),
          ),
      ],
    ),
  );
}
