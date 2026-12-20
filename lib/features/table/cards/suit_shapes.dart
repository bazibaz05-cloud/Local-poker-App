import 'dart:ui';

import 'package:poker_engine/poker_engine.dart';

/// Dessine le symbole de [suit] dans [box] avec [paint].
///
/// Les symboles sont des tracés vectoriels plutôt que des caractères
/// (♠ ♥ ♦ ♣) : leur rendu ne dépend d'aucune police de secours et reste
/// identique sur tous les téléphones.
void paintSuit(Canvas canvas, Suit suit, Rect box, Paint paint) {
  Offset p(double x, double y) =>
      Offset(box.left + x * box.width, box.top + y * box.height);
  Path path(void Function(Path path) build) => Path()..also(build);

  switch (suit) {
    case Suit.hearts:
      canvas.drawPath(
        path((h) {
          final a = p(0.5, 0.28);
          h
            ..moveTo(a.dx, a.dy)
            ..cubicTo3(p(0.5, 0.0), p(0.0, 0.0), p(0.0, 0.32))
            ..cubicTo3(p(0.0, 0.6), p(0.35, 0.75), p(0.5, 0.97))
            ..cubicTo3(p(0.65, 0.75), p(1.0, 0.6), p(1.0, 0.32))
            ..cubicTo3(p(1.0, 0.0), p(0.5, 0.0), a)
            ..close();
        }),
        paint,
      );
    case Suit.diamonds:
      canvas.drawPath(
        path((d) {
          final top = p(0.5, 0.0);
          d
            ..moveTo(top.dx, top.dy)
            ..quadTo2(p(0.68, 0.28), p(0.9, 0.5))
            ..quadTo2(p(0.68, 0.72), p(0.5, 1.0))
            ..quadTo2(p(0.32, 0.72), p(0.1, 0.5))
            ..quadTo2(p(0.32, 0.28), top)
            ..close();
        }),
        paint,
      );
    case Suit.spades:
      canvas
        ..drawPath(
          path((s) {
            final top = p(0.5, 0.0);
            s
              ..moveTo(top.dx, top.dy)
              ..cubicTo3(p(0.35, 0.22), p(0.0, 0.35), p(0.0, 0.58))
              ..cubicTo3(p(0.0, 0.85), p(0.42, 0.88), p(0.5, 0.66))
              ..cubicTo3(p(0.58, 0.88), p(1.0, 0.85), p(1.0, 0.58))
              ..cubicTo3(p(1.0, 0.35), p(0.65, 0.22), top)
              ..close();
          }),
          paint,
        )
        ..drawPath(_stem(p), paint);
    case Suit.clubs:
      final r = box.width * 0.23;
      canvas
        ..drawCircle(p(0.5, 0.26), r, paint)
        ..drawCircle(p(0.25, 0.57), r, paint)
        ..drawCircle(p(0.75, 0.57), r, paint)
        ..drawCircle(p(0.5, 0.5), r * 0.6, paint)
        ..drawPath(_stem(p), paint);
  }
}

Path _stem(Offset Function(double x, double y) p) {
  final a = p(0.5, 0.6);
  final b = p(0.64, 1.0);
  final c = p(0.36, 1.0);
  return Path()
    ..moveTo(a.dx, a.dy)
    ..lineTo(b.dx, b.dy)
    ..lineTo(c.dx, c.dy)
    ..close();
}

extension on Path {
  void also(void Function(Path path) build) => build(this);

  void cubicTo3(Offset c1, Offset c2, Offset end) =>
      cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);

  void quadTo2(Offset control, Offset end) =>
      quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
}
