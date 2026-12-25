import 'package:material_ui/material_ui.dart';

/// Elenco di scelte dal basso; null se si chiude senza scegliere.
Future<T?> scegliDaElenco<T>(
  BuildContext context,
  String titolo,
  Map<String, T> scelte,
  T attuale,
) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  constraints: BoxConstraints(
    maxHeight: MediaQuery.sizeOf(context).height * 0.7,
  ),
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            titolo,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        for (final MapEntry(:key, :value) in scelte.entries)
          ListTile(
            minTileHeight: 56,
            title: Text(key, style: const TextStyle(fontSize: 18)),
            trailing: value == attuale ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, value),
          ),
      ],
    ),
  ),
);

/// Tasti affiancati, uno solo attivo.
class SceltaTasti<T extends Object> extends StatelessWidget {
  const SceltaTasti({
    super.key,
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
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          showCheckmark: false,
          selected: v == valore,
          onSelected: (_) => onScelta(v),
        ),
    ],
  );
}
