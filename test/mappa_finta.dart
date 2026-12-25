import 'dart:math' as math;

import 'package:app_benzina/ui/mappa/vista_mappa.dart';
import 'package:material_ui/material_ui.dart';

/// Mappa senza strade: muove l'inquadratura, disegna i veri segnaposto e
/// risponde ai tocchi. Serve a provare la schermata nei test.
class MappaFinta implements ComandiMappa {
  late RichiestaMappa richiesta;
  final camera = ValueNotifier<Inquadratura>((lat: 0, lon: 0, zoom: 5));

  List<Segnaposto> get segnaposto => richiesta.segnaposto;

  @override
  Future<void> vai(Inquadratura dove, {bool animata = true}) async {
    camera.value = dove;
    richiesta.onMovimento(dove);
    richiesta.onFerma();
  }

  Offset _proietta(double lat, double lon) {
    final s = math.sin(lat * math.pi / 180);
    return Offset(
          (lon + 180) / 360,
          0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi),
        ) *
        (256 * math.pow(2, camera.value.zoom).toDouble());
  }

  Widget costruisci(RichiestaMappa r) {
    richiesta = r;
    return _Vista(this, r);
  }
}

class _Vista extends StatefulWidget {
  const _Vista(this.mappa, this.richiesta);

  final MappaFinta mappa;
  final RichiestaMappa richiesta;

  @override
  State<_Vista> createState() => _VistaState();
}

class _VistaState extends State<_Vista> {
  @override
  void initState() {
    super.initState();
    widget.mappa.camera.value = widget.richiesta.iniziale;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.richiesta.onPronta(widget.mappa),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, spazio) {
      final m = widget.mappa;
      final ordinati = [...widget.richiesta.segnaposto]
        ..sort((a, b) => a.ordine.compareTo(b.ordine));
      final libero = widget.richiesta.margini.deflateRect(
        Offset.zero & spazio.biggest,
      );
      return ValueListenableBuilder(
        valueListenable: m.camera,
        builder: (context, camera, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.richiesta.onTocco,
          child: ColoredBox(
            color: const Color(0xFFE8EAED),
            child: Stack(
              children: [
                for (final s in ordinati)
                  if (m._proietta(s.lat, s.lon) -
                          m._proietta(camera.lat, camera.lon) +
                          libero.center
                      case final p)
                    Positioned(
                      left: p.dx,
                      top: p.dy,
                      child: FractionalTranslation(
                        translation: Offset(-0.5, s.centrato ? -0.5 : -1),
                        child: GestureDetector(
                          key: ValueKey(s.chiave),
                          onTap: s.onTocco,
                          child: Image.memory(
                            s.icona.png,
                            scale: s.icona.pixelRatio,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
