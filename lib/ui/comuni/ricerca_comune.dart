import 'package:material_ui/material_ui.dart';

import '../../domain/comuni.dart';

/// Ricerca a tutto schermo; restituisce il [Comune] scelto.
class RicercaComune extends StatefulWidget {
  const RicercaComune({super.key, required this.comuni});

  final ElencoComuni comuni;

  @override
  State<RicercaComune> createState() => _RicercaComuneState();
}

class _RicercaComuneState extends State<RicercaComune> {
  final _testo = TextEditingController();
  List<Comune> _trovati = const [];

  @override
  void dispose() {
    _testo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vuoto = _testo.text.trim().isEmpty;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            controller: _testo,
            autofocus: true,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(
              hintText: 'Cerca una città',
              suffixIcon: vuoto
                  ? null
                  : IconButton(
                      tooltip: 'Cancella',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _testo.clear();
                        _aggiorna('');
                      },
                    ),
            ),
            onChanged: _aggiorna,
            onSubmitted: (_) {
              if (_trovati.isNotEmpty) Navigator.pop(context, _trovati.first);
            },
          ),
        ),
      ),
      body: _trovati.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                vuoto ? 'Scrivi il nome del comune, ad esempio Bologna.' : 'Nessun comune trovato. Controlla il nome o prova con uno vicino.',
                style: const TextStyle(fontSize: 16),
              ),
            )
          : ListView(
              children: [
                for (final c in _trovati)
                  ListTile(
                    minTileHeight: 64,
                    leading: const Icon(Icons.location_city),
                    title: Text(
                      '${c.nome} (${c.provincia})',
                      style: const TextStyle(fontSize: 18),
                    ),
                    subtitle: Text(
                      c.impianti == 1
                          ? '1 distributore'
                          : '${c.impianti} distributori',
                    ),
                    onTap: () => Navigator.pop(context, c),
                  ),
              ],
            ),
    );
  }

  void _aggiorna(String testo) =>
      setState(() => _trovati = widget.comuni.cerca(testo));
}
