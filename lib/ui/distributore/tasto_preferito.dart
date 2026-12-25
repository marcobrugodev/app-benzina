import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Stella per aggiungere o togliere un distributore dai preferiti.
class TastoPreferito extends StatelessWidget {
  const TastoPreferito({super.key, required this.attivo, required this.onTap});

  final bool attivo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: attivo ? 'Togli dai preferiti' : 'Aggiungi ai preferiti',
    isSelected: attivo,
    iconSize: 28,
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    // Il giallo su bianco non si vede: da attiva la stella è nera su giallo.
    style: IconButton.styleFrom(
      backgroundColor: attivo ? giallo : null,
      foregroundColor: attivo ? inchiostro : null,
    ),
    onPressed: onTap,
    icon: Icon(attivo ? Icons.star : Icons.star_border),
  );
}
