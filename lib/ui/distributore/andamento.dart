import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/formati.dart';
import '../../domain/storico.dart';

/// Il prezzo negli ultimi mesi. Si apre sotto un carburante del pannello.
class AndamentoPrezzo extends StatefulWidget {
  const AndamentoPrezzo({
    super.key,
    required this.id,
    required this.carburante,
    required this.self,
    required this.leggi,
  });

  final int id;
  final String carburante;
  final bool self;
  final LeggiStorico leggi;

  @override
  State<AndamentoPrezzo> createState() => _AndamentoPrezzoState();
}

class _AndamentoPrezzoState extends State<AndamentoPrezzo> {
  late Future<Storico> _storico = widget.leggi(widget.id);
  PuntoPrezzo? _toccato;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: FutureBuilder(
      future: _storico,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (s.hasError) {
          return Row(
            children: [
              const Expanded(
                child: Text('Per vedere l\'andamento serve internet.'),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => setState(() {
                  _storico = widget.leggi(widget.id);
                }),
                child: const Text('Riprova'),
              ),
            ],
          );
        }
        final serie = s.data?.di(widget.carburante, self: widget.self);
        // Con un solo giorno non c'è niente da disegnare.
        if (serie == null ||
            {for (final p in serie.punti) p.giorno}.length < 2) {
          return const Text(
            'Per questo prezzo non c\'è ancora uno storico: si riempie '
            'giorno per giorno.',
          );
        }
        return _grafico(context, serie);
      },
    ),
  );

  Widget _grafico(BuildContext context, SerieStorica serie) {
    final colori = Theme.of(context).colorScheme;
    final prezzi = [for (final p in serie.punti) p.millesimi];
    final minimo = prezzi.reduce(math.min), massimo = prezzi.reduce(math.max);
    final primo = serie.tratti.first.first.giorno;
    final ultimo = serie.tratti.last.last.giorno;
    final piccolo = TextStyle(fontSize: 13, color: colori.onSurfaceVariant);
    final toccato = _toccato;
    final modo = widget.self ? 'Self' : 'Servito';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          toccato == null
              ? '$modo · tocca il grafico per i dettagli'
              : '$modo · ${testoGiornoMese(toccato.giorno)}: '
                    '${testoPrezzo(toccato.millesimi)}',
          style: toccato == null
              ? piccolo
              : piccolo.copyWith(
                  color: colori.onSurface,
                  fontWeight: FontWeight.w700,
                ),
        ),
        const SizedBox(height: 8),
        Semantics(
          image: true,
          label:
              'Dal ${testoGiornoMese(primo)} al ${testoGiornoMese(ultimo)}: '
              'minimo ${testoPrezzo(minimo)}, massimo ${testoPrezzo(massimo)}, '
              'ultimo ${testoPrezzo(prezzi.last)}',
          child: LayoutBuilder(
            builder: (context, spazio) {
              void tocca(Offset o) {
                final p = _Pittore.vicino(serie, o.dx, spazio.maxWidth);
                if (p != _toccato) setState(() => _toccato = p);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => tocca(d.localPosition),
                onHorizontalDragUpdate: (d) => tocca(d.localPosition),
                child: CustomPaint(
                  size: Size(spazio.maxWidth, 120),
                  painter: _Pittore(
                    serie: serie,
                    minimo: minimo,
                    massimo: massimo,
                    toccato: toccato,
                    linea: colori.primary,
                    sfondo: colori.surface,
                    griglia: colori.onSurfaceVariant.withValues(alpha: 0.25),
                    testo: piccolo.copyWith(
                      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                    ),
                    scala: MediaQuery.textScalerOf(context),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(testoGiornoMese(primo), style: piccolo),
            Text(testoGiornoMese(ultimo), style: piccolo),
          ],
        ),
        if ([for (var i = 1; i < serie.tratti.length; i++) i]
            .any((i) => _Pittore.buco(serie, i)))
          Text('Tratteggio: giorni senza dati', style: piccolo),
      ],
    );
  }
}

class _Pittore extends CustomPainter {
  _Pittore({
    required this.serie,
    required this.minimo,
    required this.massimo,
    required this.toccato,
    required this.linea,
    required this.sfondo,
    required this.griglia,
    required this.testo,
    required this.scala,
  });

  final SerieStorica serie;
  final int minimo, massimo;
  final PuntoPrezzo? toccato;
  final Color linea, sfondo, griglia;
  final TextStyle testo;
  final TextScaler scala;

  /// Spazio ai lati per il pallino dell'ultimo prezzo.
  static const _bordo = 6.0;

  static int _giorni(SerieStorica s) =>
      s.tratti.last.last.giorno.difference(s.tratti.first.first.giorno).inDays;

  static double _x(SerieStorica s, DateTime g, double larghezza) =>
      _bordo +
      g.difference(s.tratti.first.first.giorno).inDays /
          _giorni(s) *
          (larghezza - 2 * _bordo);

  /// Tra il tratto [i] e il precedente mancano più di tre giorni: per meno
  /// basta la linea normale, il ministero a volte salta un file.
  static bool buco(SerieStorica s, int i) =>
      s.tratti[i].first.giorno.difference(s.tratti[i - 1].last.giorno).inDays >
      4;

  /// Il giorno con un prezzo più vicino al dito.
  static PuntoPrezzo vicino(SerieStorica s, double x, double larghezza) {
    final quota = ((x - _bordo) / (larghezza - 2 * _bordo)).clamp(0.0, 1.0);
    final g = s.tratti.first.first.giorno.add(
      Duration(days: (quota * _giorni(s)).round()),
    );
    final p = s.prezzo(g);
    if (p != null) return (giorno: g, millesimi: p);
    return s.punti.reduce(
      (a, b) =>
          a.giorno.difference(g).abs() <= b.giorno.difference(g).abs() ? a : b,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    TextPainter scritta(int v) => TextPainter(
      text: TextSpan(text: testoPrezzo(v), style: testo),
      textDirection: TextDirection.ltr,
      textScaler: scala,
    )..layout();
    final alto = scritta(massimo), basso = scritta(minimo);
    // Le scritte stanno fuori dalla fascia della linea: non si toccano mai.
    final cima = alto.height + 4, fondo = size.height - basso.height - 4;
    final piatto = massimo == minimo;
    double y(int v) => piatto
        ? (cima + fondo) / 2
        : fondo - (v - minimo) / (massimo - minimo) * (fondo - cima);
    Offset punto(PuntoPrezzo p) =>
        Offset(_x(serie, p.giorno, size.width), y(p.millesimi));

    final riga = Paint()
      ..color = griglia
      ..strokeWidth = 1;
    for (final v in {minimo, massimo}) {
      canvas.drawLine(Offset(0, y(v)), Offset(size.width, y(v)), riga);
    }
    alto.paint(canvas, Offset(0, y(massimo) - alto.height - 3));
    if (!piatto) basso.paint(canvas, Offset(0, y(minimo) + 3));

    final tratto = Paint()
      ..color = linea
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    for (final (i, t) in serie.tratti.indexed) {
      final prima = i > 0 ? punto(serie.tratti[i - 1].last) : null;
      final inizio = punto(t.first);
      final via = Path();
      if (prima != null && !buco(serie, i)) {
        via
          ..moveTo(prima.dx, prima.dy)
          ..lineTo(inizio.dx, prima.dy)
          ..lineTo(inizio.dx, inizio.dy);
      } else {
        via.moveTo(inizio.dx, inizio.dy);
        if (prima != null) _tratteggio(canvas, prima, inizio);
      }
      for (var k = 1; k < t.length; k++) {
        // Il prezzo resta uguale fino al giorno del cambio: a gradini.
        via
          ..lineTo(punto(t[k]).dx, punto(t[k - 1]).dy)
          ..lineTo(punto(t[k]).dx, punto(t[k]).dy);
      }
      canvas.drawPath(via, tratto);
    }
    final scelto = toccato;
    if (scelto != null) {
      final x = punto(scelto).dx;
      canvas.drawLine(Offset(x, cima), Offset(x, fondo), riga);
    }
    for (final p in {serie.tratti.last.last, ?scelto}) {
      canvas
        ..drawCircle(punto(p), 6, Paint()..color = sfondo)
        ..drawCircle(punto(p), 4.5, Paint()..color = linea);
    }
  }

  void _tratteggio(Canvas canvas, Offset a, Offset b) {
    final penna = Paint()
      ..color = linea.withValues(alpha: 0.45)
      ..strokeWidth = 1.5;
    final lungo = (b - a).distance;
    for (var d = 5.0; d + 3 < lungo; d += 7) {
      canvas.drawLine(
        Offset.lerp(a, b, d / lungo)!,
        Offset.lerp(a, b, (d + 3) / lungo)!,
        penna,
      );
    }
  }

  @override
  bool shouldRepaint(_Pittore v) =>
      v.serie != serie ||
      v.toccato != toccato ||
      v.linea != linea ||
      v.scala != scala;
}
