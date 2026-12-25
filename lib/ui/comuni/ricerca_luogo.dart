import 'package:material_ui/material_ui.dart';

import '../../data/ricerca_indirizzi.dart';
import '../../domain/comuni.dart';

/// Ricerca a tutto schermo; restituisce il [Luogo] scelto. Le città si
/// trovano mentre si scrive e senza rete, gli indirizzi a richiesta.
class RicercaLuogo extends StatefulWidget {
  const RicercaLuogo({super.key, required this.comuni, this.indirizzi});

  final ElencoComuni comuni;

  /// Null: si cercano solo le città.
  final RicercaIndirizzi? indirizzi;

  @override
  State<RicercaLuogo> createState() => _RicercaLuogoState();
}

class _RicercaLuogoState extends State<RicercaLuogo> {
  final _testo = TextEditingController();
  List<Comune> _comuni = const [];

  /// Null finché non si cercano.
  List<Luogo>? _indirizzi;
  bool _attesa = false, _errore = false;
  int _richiesta = 0;

  @override
  void dispose() {
    _testo.dispose();
    super.dispose();
  }

  bool get _cercabile =>
      widget.indirizzi != null && _testo.text.trim().length >= 4;

  @override
  Widget build(BuildContext context) {
    final vuoto = _testo.text.trim().isEmpty;
    final indirizzi = _indirizzi;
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
              hintText: widget.indirizzi == null
                  ? 'Cerca una città'
                  : 'Città o indirizzo',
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
            onSubmitted: (_) => _invio(),
          ),
        ),
      ),
      body: ListView(
        children: [
          if (vuoto)
            _messaggio(
              widget.indirizzi == null
                  ? 'Scrivi il nome del comune, ad esempio Bologna.'
                  : 'Scrivi una città, oppure una via con la sua città: '
                        'ad esempio Via Emilia 10, Modena.',
            ),
          if (indirizzi != null)
            for (final l in indirizzi) _riga(Icons.place, l.nome, null, l)
          else
            for (final c in _comuni)
              _riga(
                Icons.location_city,
                '${c.nome} (${c.provincia})',
                c.impianti == 1
                    ? '1 distributore'
                    : '${c.impianti} distributori',
                c,
              ),
          if (_attesa)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_errore)
            _messaggio('Per cercare un indirizzo serve internet. Riprova.')
          else if (indirizzi != null && indirizzi.isEmpty)
            _messaggio('Indirizzo non trovato. Scrivi anche la città.')
          else if (!vuoto && _comuni.isEmpty && !_cercabile)
            _messaggio(
              'Nessun comune trovato. Controlla il nome o prova con uno vicino.',
            ),
          if (_cercabile && !_attesa && indirizzi == null)
            ListTile(
              minTileHeight: 64,
              leading: const Icon(Icons.search),
              title: Text(
                'Cerca l\'indirizzo «${_testo.text.trim()}»',
                style: const TextStyle(fontSize: 18),
              ),
              onTap: _cercaIndirizzo,
            ),
        ],
      ),
    );
  }

  Widget _messaggio(String testo) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(testo, style: const TextStyle(fontSize: 16)),
  );

  Widget _riga(IconData icona, String titolo, String? sotto, Luogo luogo) =>
      ListTile(
        minTileHeight: 64,
        leading: Icon(icona),
        title: Text(titolo, style: const TextStyle(fontSize: 18)),
        subtitle: sotto == null ? null : Text(sotto),
        onTap: () => Navigator.pop(context, luogo),
      );

  void _aggiorna(String testo) => setState(() {
    _richiesta++;
    _comuni = widget.comuni.cerca(testo);
    _indirizzi = null;
    _attesa = _errore = false;
  });

  void _invio() {
    final trovati = _indirizzi ?? _comuni;
    if (trovati.isNotEmpty) {
      Navigator.pop(context, trovati.first);
    } else if (_cercabile && !_attesa) {
      _cercaIndirizzo();
    }
  }

  Future<void> _cercaIndirizzo() async {
    final numero = ++_richiesta;
    FocusScope.of(context).unfocus();
    setState(() {
      _attesa = true;
      _errore = false;
    });
    List<Luogo>? trovati;
    try {
      trovati = await widget.indirizzi!.cerca(_testo.text.trim());
    } catch (e) {
      debugPrint('Indirizzo non cercato: $e');
    }
    // Nel frattempo si è scritto altro o si è usciti.
    if (!mounted || numero != _richiesta) return;
    if (trovati?.length == 1) {
      Navigator.pop(context, trovati!.single);
      return;
    }
    setState(() {
      _attesa = false;
      _errore = trovati == null;
      _indirizzi = trovati;
    });
  }
}
