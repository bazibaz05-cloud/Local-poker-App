import 'package:material_ui/material_ui.dart';

/// Pif, la boule d'intuition au gros nez : tranquille, aux aguets ou sur les
/// nerfs.
class PifPainter extends CustomPainter {
  /// Crée le dessin.
  const PifPainter({required this.mood, required this.color});

  /// Humeur, de 0 à 2.
  final int mood;

  /// Couleur du corps.
  final Color color;

  static const _nose = [
    Color(0xFFFF9A7A),
    Color(0xFFFF6F4F),
    Color(0xFFE8361F),
  ];

  /// Contours du corps, sur une grille de 100.
  static const _spikes = [
    50, 2, 60, 14, 75, 7, 78, 23, 95, 27, 88, 42, 99, 54, 87, 64, 90, 81, //
    74, 82, 66, 97, 51, 88, 36, 98, 28, 83, 11, 82, 14, 65, 1, 55, 13, 43, //
    6, 27, 23, 24, 27, 8, 41, 14,
  ];

  Path get _body => switch (mood) {
    0 =>
      Path()
        ..moveTo(50, 8)
        ..cubicTo(78, 8, 92, 28, 92, 54)
        ..cubicTo(92, 80, 76, 94, 50, 94)
        ..cubicTo(24, 94, 8, 80, 8, 54)
        ..cubicTo(8, 28, 22, 8, 50, 8)
        ..close(),
    1 =>
      Path()
        ..moveTo(50, 6)
        ..cubicTo(64, 6, 70, 14, 80, 18)
        ..cubicTo(90, 22, 95, 38, 92, 52)
        ..cubicTo(89, 66, 90, 78, 76, 86)
        ..cubicTo(62, 94, 60, 95, 48, 94)
        ..cubicTo(36, 93, 22, 92, 14, 80)
        ..cubicTo(6, 68, 6, 62, 9, 46)
        ..cubicTo(12, 30, 14, 24, 26, 16)
        ..cubicTo(38, 8, 40, 6, 50, 6)
        ..close(),
    _ =>
      Path()..addPolygon([
        for (var i = 0; i < _spikes.length; i += 2)
          Offset(_spikes[i].toDouble(), _spikes[i + 1].toDouble()),
      ], true),
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100);
    final fill = Paint()..color = color;
    final white = Paint()..color = Colors.white;
    final dark = Paint()..color = const Color(0xFF1D1A10);
    final body = _body;
    canvas
      ..drawPath(body, fill)
      ..drawPath(
        body,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round,
      );
    void oval(double x, double y, double rx, double ry, Paint paint) =>
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 2 * rx, height: 2 * ry),
          paint,
        );
    final eye = const [8.0, 11.0, 13.0][mood];
    final pupilY = const [40.0, 38.0, 39.0][mood];
    final pupil = const [5.0, 5.0, 4.0][mood];
    oval(34, 38, 10, eye, white);
    oval(66, 38, 10, eye, white);
    oval(const [36.0, 38.0, 34.0][mood], pupilY, pupil, pupil, dark);
    oval(const [64.0, 70.0, 66.0][mood], pupilY, pupil, pupil, dark);
    oval(50, 57, 16, 13, Paint()..color = _nose[mood]);
    oval(45, 52, 5, 3.5, Paint()..color = const Color(0x8CFFFFFF));
    final mouth = switch (mood) {
      0 =>
        Path()
          ..moveTo(36, 76)
          ..quadraticBezierTo(50, 86, 64, 76),
      1 =>
        Path()
          ..moveTo(40, 79)
          ..lineTo(60, 79),
      _ =>
        Path()
          ..moveTo(38, 82)
          ..quadraticBezierTo(50, 72, 62, 82),
    };
    canvas
      ..drawPath(
        mouth,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(PifPainter old) => old.mood != mood || old.color != color;
}
