import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Pannello dal basso che segue il dito: trascinato giù si chiude, lasciato
/// a metà torna al suo posto.
class Trascinabile extends StatefulWidget {
  const Trascinabile({
    super.key,
    required this.onChiudi,
    required this.costruisci,
  });

  final VoidCallback onChiudi;

  /// Riceve la funzione che rende afferrabile una parte del pannello.
  final Widget Function(BuildContext, Widget Function(Widget) maniglia)
  costruisci;

  @override
  State<Trascinabile> createState() => _TrascinabileState();
}

class _TrascinabileState extends State<Trascinabile>
    with SingleTickerProviderStateMixin {
  /// Quanto è sceso il pannello, in pixel.
  late final _sceso = AnimationController.unbounded(vsync: this);

  static const _velocitaChiusura = 300.0;

  void _muovi(DragUpdateDetails t) =>
      _sceso.value = math.max(0, _sceso.value + t.delta.dy);

  void _lascia(double velocita) {
    final altezza = context.size?.height ?? 400;
    final basta = _sceso.value > math.min(altezza * 0.25, 110);
    // Uno scatto verso l'alto vuol dire che ci si è ripensati.
    if (velocita > _velocitaChiusura ||
        (basta && velocita > -_velocitaChiusura)) {
      widget.onChiudi();
    } else {
      _sceso.animateTo(
        0,
        duration: durata(context, 200),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _sceso.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _sceso,
    builder: (context, figlio) =>
        Transform.translate(offset: Offset(0, _sceso.value), child: figlio),
    child: widget.costruisci(
      context,
      (figlio) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => _sceso.stop(),
        onVerticalDragUpdate: _muovi,
        onVerticalDragEnd: (t) => _lascia(t.primaryVelocity ?? 0),
        onVerticalDragCancel: () => _lascia(0),
        child: figlio,
      ),
    ),
  );
}
