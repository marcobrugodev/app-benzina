import 'package:material_ui/material_ui.dart';

import '../../domain/formati.dart';
import '../../domain/veicolo.dart';
import '../scelte.dart';
import 'impostazioni_view_model.dart';

/// "Diesel · 50 litri · 18 km/l"
String descrizioneVeicolo(Veicolo v) => [
  v.gruppo,
  '${testoNumero(v.capacita)} ${v.aChili ? 'kg' : 'litri'}',
  if (v.consumo case final c?) '${testoNumero(c)} km/${v.aChili ? 'kg' : 'l'}',
].join(' · ');

/// Senza [posizione] aggiunge un veicolo nuovo.
Future<void> apriVeicolo(
  BuildContext context,
  ImpostazioniViewModel viewModel, {
  int? posizione,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => VeicoloPage(viewModel: viewModel, posizione: posizione),
  ),
);

/// Fa scegliere il veicolo in uso; se non ce ne sono, ne aggiunge uno.
Future<void> scegliVeicolo(
  BuildContext context,
  ImpostazioniViewModel viewModel,
) async {
  if (viewModel.veicoli.isEmpty) return apriVeicolo(context, viewModel);
  const aggiungi = -1, modifica = -2;
  final scelta = await scegliDaElenco(context, 'Quale veicolo?', {
    for (final (i, v) in viewModel.veicoli.indexed)
      '${v.titolo} · ${descrizioneVeicolo(v)}': i,
    'Modifica ${viewModel.veicolo!.titolo}': modifica,
    'Aggiungi un veicolo': aggiungi,
  }, viewModel.inUso);
  if (scelta == null || !context.mounted) return;
  switch (scelta) {
    case aggiungi:
      await apriVeicolo(context, viewModel);
    case modifica:
      await apriVeicolo(context, viewModel, posizione: viewModel.inUso);
    default:
      viewModel.usa(scelta);
  }
}

/// Aggiunta o modifica di un veicolo.
class VeicoloPage extends StatefulWidget {
  const VeicoloPage({super.key, required this.viewModel, this.posizione});

  final ImpostazioniViewModel viewModel;
  final int? posizione;

  @override
  State<VeicoloPage> createState() => _VeicoloPageState();
}

class _VeicoloPageState extends State<VeicoloPage> {
  final _modulo = GlobalKey<FormState>();
  late final TextEditingController _nome, _capacita, _consumo;
  late String _gruppo;

  @override
  void initState() {
    super.initState();
    final i = widget.posizione;
    final v = i == null ? null : widget.viewModel.veicoli[i];
    _nome = TextEditingController(text: v?.nome);
    _capacita = TextEditingController(
      text: v == null ? '' : testoNumero(v.capacita),
    );
    _consumo = TextEditingController(
      text: v?.consumo == null ? '' : testoNumero(v!.consumo!),
    );
    _gruppo = v?.gruppo ?? Veicolo.carburanti.first;
  }

  @override
  void dispose() {
    _nome.dispose();
    _capacita.dispose();
    _consumo.dispose();
    super.dispose();
  }

  void _salva() {
    if (!_modulo.currentState!.validate()) return;
    widget.viewModel.salvaVeicolo(
      Veicolo(
        nome: _nome.text.trim(),
        capacita: Veicolo.leggiCapacita(_capacita.text)!,
        gruppo: _gruppo,
        consumo: Veicolo.leggiConsumo(_consumo.text),
      ),
      posizione: widget.posizione,
    );
    Navigator.pop(context);
  }

  void _togli() {
    widget.viewModel.togliVeicolo(widget.posizione!);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final chili = Veicolo(nome: '', capacita: 1, gruppo: _gruppo).aChili;
    const numeri = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.posizione == null ? 'Nuovo veicolo' : 'Modifica veicolo',
        ),
      ),
      body: Form(
        key: _modulo,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Column(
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
                SceltaTasti<String>(
                  valore: _gruppo,
                  voci: {for (final g in Veicolo.carburanti) g: g},
                  onScelta: (v) => setState(() => _gruppo = v),
                ),
                TextFormField(
                  controller: _capacita,
                  keyboardType: numeri,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: chili
                        ? 'Capacità della bombola'
                        : 'Capacità del serbatoio',
                    suffixText: chili ? 'kg' : 'litri',
                  ),
                  validator: (t) => Veicolo.leggiCapacita(t ?? '') == null
                      ? 'Scrivi un numero, ad esempio ${chili ? 12 : 45}'
                      : null,
                ),
                TextFormField(
                  controller: _consumo,
                  keyboardType: numeri,
                  decoration: InputDecoration(
                    labelText: 'Consumo (facoltativo)',
                    helperText:
                        'Quanti km fai con un ${chili ? 'chilo' : 'litro'}',
                    suffixText: chili ? 'km/kg' : 'km/l',
                  ),
                  validator: (t) =>
                      (t ?? '').trim().isEmpty ||
                          Veicolo.leggiConsumo(t!) != null
                      ? null
                      : 'Scrivi un numero da 1 a 100, ad esempio 16',
                  onFieldSubmitted: (_) => _salva(),
                ),
                FilledButton(onPressed: _salva, child: const Text('Salva')),
                if (widget.posizione != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _togli,
                    child: const Text('Elimina veicolo'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
