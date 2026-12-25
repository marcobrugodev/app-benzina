import 'package:material_ui/material_ui.dart';

import '../../domain/modelli.dart';
import '../tema.dart';

/// Tasti del carburante sopra la mappa, scorrevoli in orizzontale.
class SelettoreCarburante extends StatelessWidget {
  const SelettoreCarburante({
    super.key,
    required this.gruppo,
    required this.altri,
    required this.onScelta,
  });

  final String gruppo;
  final List<String> altri;
  final ValueChanged<String> onScelta;

  @override
  Widget build(BuildContext context) {
    final principale = Gruppi.principali.contains(gruppo);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Altrimenti le ombre dei tasti vengono tagliate.
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        spacing: 8,
        children: [
          for (final g in Gruppi.principali)
            _Tasto(testo: g, scelto: g == gruppo, onTap: () => onScelta(g)),
          if (altri.isNotEmpty)
            _Tasto(
              testo: principale ? 'Altri' : gruppo,
              scelto: !principale,
              menu: true,
              onTap: () => _apriAltri(context),
            ),
        ],
      ),
    );
  }

  Future<void> _apriAltri(BuildContext context) async {
    final scelta = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final g in altri)
                ListTile(
                  minTileHeight: 56,
                  title: Text(g, style: const TextStyle(fontSize: 18)),
                  subtitle: _spiegazioni[g] == null
                      ? null
                      : Text(_spiegazioni[g]!),
                  trailing: g == gruppo ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, g),
                ),
            ],
          ),
        ),
      ),
    );
    if (scelta != null) onScelta(scelta);
  }

  static const _spiegazioni = {
    'HVO': 'Diesel da fonti rinnovabili',
    'Diesel speciale': 'Blue Diesel, Hi-Q Diesel, Supreme Diesel e simili',
    'Benzina speciale': '98 ottani, V-Power, F101 e simili',
    'Gasolio invernale': 'Artico e alpino, per le basse temperature',
    'GNL': 'Gas naturale liquefatto, soprattutto per camion',
  };
}

class _Tasto extends StatelessWidget {
  const _Tasto({
    required this.testo,
    required this.scelto,
    required this.onTap,
    this.menu = false,
  });

  final String testo;
  final bool scelto;
  final bool menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    final davanti = scelto ? colori.onPrimaryContainer : colori.onSurface;
    return Semantics(
      button: true,
      selected: scelto,
      child: AnimatedContainer(
        duration: durata(context, 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: scelto ? colori.primaryContainer : colori.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3314130F),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      testo,
                      style: TextStyle(
                        color: davanti,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (menu) Icon(Icons.expand_more, color: davanti),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
