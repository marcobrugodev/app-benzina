import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../domain/confronto.dart';
import '../../domain/formati.dart';
import '../tema.dart';
import 'vista_mappa.dart';

/// Disegna i segnaposto e li conserva: lo stesso prezzo con lo stesso colore
/// si disegna una volta sola.
class PittoreSegnaposto {
  PittoreSegnaposto(this.pixelRatio, {required this.scuro});

  final double pixelRatio;

  /// Tema scuro: i gruppi sono neri; in quello chiaro giallo tenue.
  final bool scuro;

  Color get _fondoGruppo => scuro ? inchiostro : gialloTenue;
  Color get _bordoGruppo => scuro ? Colors.white : gialloBordo;
  Color get _numeroGruppo => scuro ? giallo : inchiostro;
  final _memoria = <String, Future<Icona>>{};

  static const _massimo = 1500;

  Future<Icona> prezzo(
    String testo,
    Esito esito, {
    required bool self,
    required bool selezionato,
    bool preferito = false,
  }) => _ricorda(
    'p $testo ${esito.name} $self $selezionato $preferito',
    (nome) => _disegnaPrezzo(nome, testo, esito, self, selezionato, preferito),
  );

  /// [minimo] è il prezzo più basso del gruppo; null da lontano.
  Future<Icona> gruppo(int quanti, {int? minimo}) {
    // Da lontano i numeri esatti non servono: "1200+" si riusa di più.
    final testo = quanti < 100 ? '$quanti' : '${quanti ~/ 100 * 100}+';
    final tema = scuro ? 's' : 'c';
    return minimo == null
        ? _ricorda('g $tema $testo', (nome) => _disegnaGruppo(nome, testo))
        : _ricorda(
            'g $tema $testo $minimo',
            (nome) => _disegnaGruppoPrezzo(nome, testo, minimo),
          );
  }

  /// Il posto cercato: uno spillo, diverso dai prezzi.
  Future<Icona> luogo() => _ricorda('luogo', (nome) {
    const lato = 38.0, altezza = 48.0, raggio = lato / 2 - 2;
    return _immagine(nome, const Size(lato, altezza), (tela) {
      const centro = Offset(lato / 2, lato / 2);
      final forma = Path.combine(
        PathOperation.union,
        Path()..addOval(Rect.fromCircle(center: centro, radius: raggio)),
        Path()
          ..moveTo(centro.dx - raggio * 0.75, centro.dy + raggio * 0.6)
          ..lineTo(centro.dx + raggio * 0.75, centro.dy + raggio * 0.6)
          ..lineTo(centro.dx, altezza - 2)
          ..close(),
      );
      tela
        ..drawPath(
          forma,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 4,
        )
        ..drawPath(forma, Paint()..color = inchiostro)
        ..drawCircle(centro, raggio * 0.45, Paint()..color = giallo);
    });
  });

  Future<Icona> _ricorda(
    String nome,
    Future<Icona> Function(String nome) disegna,
  ) {
    if (_memoria.length > _massimo) _memoria.clear();
    return _memoria[nome] ??= disegna(nome);
  }

  Future<Icona> _disegnaPrezzo(
    String nome,
    String testo,
    Esito esito,
    bool self,
    bool selezionato,
    bool preferito,
  ) {
    final scala = selezionato ? 1.25 : 1.0;
    final scritta = _testo(testo, 18 * scala, FontWeight.w800);
    final servito = self ? null : _testo('serv.', 10 * scala, FontWeight.w600);
    final icona = _icona(
      esito.icona,
      (esito == Esito.medio ? 11.0 : 18.0) * scala,
    );
    final stella = preferito ? _icona(Icons.star, 17 * scala, giallo) : null;
    final margine = 8 * scala, spazio = 3 * scala;
    final corpo = Size(
      margine * 2 +
          icona.width +
          spazio +
          scritta.width +
          (servito == null ? 0 : spazio + servito.width) +
          (stella == null ? 0 : spazio + stella.width),
      32 * scala,
    );
    final punta = 7 * scala;
    const bordo = 2.0;
    final dimensione = Size(
      corpo.width + bordo * 2,
      corpo.height + punta + bordo * 2,
    );

    return _immagine(nome, dimensione, (tela) {
      tela.translate(bordo, bordo);
      final centro = corpo.width / 2;
      final forma = Path.combine(
        PathOperation.union,
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Offset.zero & corpo,
            Radius.circular(8 * scala),
          ),
        ),
        Path()
          ..moveTo(centro - punta, corpo.height - 1)
          ..lineTo(centro + punta, corpo.height - 1)
          ..lineTo(centro, corpo.height + punta)
          ..close(),
      );
      tela.drawPath(
        forma,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = bordo * 2,
      );
      tela.drawPath(forma, Paint()..color = esito.colore);
      var x = margine;
      for (final t in [icona, scritta, ?servito, ?stella]) {
        t.paint(tela, Offset(x, (corpo.height - t.height) / 2));
        x += t.width + spazio;
      }
    });
  }

  Future<Icona> _disegnaGruppo(String nome, String testo) {
    final scritta = _testo(testo, 15, FontWeight.w800, _numeroGruppo);
    final lato = (scritta.width + 16).clamp(40.0, 66.0);
    return _immagine(nome, Size.square(lato), (tela) {
      final centro = Offset(lato / 2, lato / 2);
      tela.drawCircle(centro, lato / 2, Paint()..color = _bordoGruppo);
      tela.drawCircle(centro, lato / 2 - 2, Paint()..color = _fondoGruppo);
      scritta.paint(
        tela,
        centro - Offset(scritta.width / 2, scritta.height / 2),
      );
    });
  }

  /// Due righe: quanti distributori e da che prezzo si parte.
  Future<Icona> _disegnaGruppoPrezzo(String nome, String quanti, int minimo) {
    final sopra = _testo(
      '$quanti impianti',
      12,
      FontWeight.w700,
      scuro ? Colors.white : const Color(0xFF55524A),
    );
    final sotto = _testo(
      'da ${testoPrezzo(minimo)}',
      16,
      FontWeight.w800,
      _numeroGruppo,
    );
    final dimensione = Size(math.max(sopra.width, sotto.width) + 16, 44);
    return _immagine(nome, dimensione, (tela) {
      RRect forma(double rientro) => RRect.fromRectAndRadius(
        (Offset.zero & dimensione).deflate(rientro),
        Radius.circular(9 - rientro),
      );
      tela.drawRRect(forma(0), Paint()..color = _bordoGruppo);
      tela.drawRRect(forma(2), Paint()..color = _fondoGruppo);
      sopra.paint(tela, Offset((dimensione.width - sopra.width) / 2, 8));
      sotto.paint(tela, Offset((dimensione.width - sotto.width) / 2, 22));
    });
  }

  Future<Icona> _immagine(
    String nome,
    Size dimensione,
    void Function(Canvas) disegna,
  ) async {
    final registratore = ui.PictureRecorder();
    final tela = Canvas(registratore)..scale(pixelRatio);
    disegna(tela);
    final figura = registratore.endRecording();
    final immagine = await figura.toImage(
      (dimensione.width * pixelRatio).ceil(),
      (dimensione.height * pixelRatio).ceil(),
    );
    final byte = await immagine.toByteData(format: ui.ImageByteFormat.png);
    figura.dispose();
    immagine.dispose();
    return (
      nome: nome,
      png: byte!.buffer.asUint8List(),
      pixelRatio: pixelRatio,
    );
  }

  static TextPainter _testo(
    String testo,
    double corpo,
    FontWeight peso, [
    Color colore = Colors.white,
  ]) => TextPainter(
    text: TextSpan(
      text: testo,
      style: TextStyle(
        color: colore,
        fontSize: corpo,
        fontFamily: carattere,
        fontWeight: peso,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  static TextPainter _icona(
    IconData icona,
    double lato, [
    Color colore = Colors.white,
  ]) => TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icona.codePoint),
      style: TextStyle(
        color: colore,
        fontSize: lato,
        height: 1,
        fontFamily: icona.fontFamily,
        package: icona.fontPackage,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}
