import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Couleur de l'anneau selon la fraction de temps restante (fonction pure,
/// testée) : vert, puis orange sous la moitié, rouge sous 20 % ; bleu pour
/// la banque de temps.
Color timerColor(double fraction, {required bool bank}) {
  if (bank) return AppColors.timerBank;
  final f = fraction.clamp(0.0, 1.0);
  if (f > 0.5) {
    return Color.lerp(AppColors.timerMid, AppColors.timerStart, (f - 0.5) * 2)!;
  }
  if (f > 0.2) {
    return Color.lerp(AppColors.timerEnd, AppColors.timerMid, (f - 0.2) / 0.3)!;
  }
  return AppColors.timerEnd;
}

/// Anneau de compte à rebours autour de l'avatar du joueur qui doit parler.
class TimerRing extends StatefulWidget {
  /// Crée l'anneau.
  const TimerRing({
    required this.remainingMs,
    required this.totalMs,
    required this.bank,
    required this.child,
    this.strokeWidth = 4,
    this.onTick,
    super.key,
  });

  /// Temps restant, recalculé à chaque image.
  final int Function() remainingMs;

  /// Durée totale de l'anneau plein.
  final int totalMs;

  /// Banque de temps en cours.
  final bool bank;

  /// Contenu (avatar).
  final Widget child;

  /// Épaisseur de l'anneau.
  final double strokeWidth;

  /// Appelé à chaque seconde entière restante (sons des dernières secondes).
  final void Function(int secondsLeft)? onTick;

  @override
  State<TimerRing> createState() => _TimerRingState();
}

class _TimerRingState extends State<TimerRing>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _fraction = ValueNotifier<double>(1);
  int? _lastSecond;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _update())..start();
    _update();
  }

  void _update() {
    final remaining = widget.remainingMs();
    final total = widget.totalMs <= 0 ? 1 : widget.totalMs;
    _fraction.value = (remaining / total).clamp(0.0, 1.0);
    final second = (remaining / 1000).ceil();
    if (second != _lastSecond) {
      _lastSecond = second;
      widget.onTick?.call(second);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fraction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _RingPainter(
        fraction: _fraction,
        bank: widget.bank,
        strokeWidth: widget.strokeWidth,
      ),
      child: Padding(
        padding: EdgeInsets.all(widget.strokeWidth + 1),
        child: widget.child,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.bank,
    required this.strokeWidth,
  }) : super(repaint: fraction);

  final ValueNotifier<double> fraction;
  final bool bank;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final f = fraction.value;
    canvas
      ..drawArc(
        rect,
        0,
        2 * math.pi,
        false,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      )
      ..drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * f,
        false,
        Paint()
          ..color = timerColor(f, bank: bank)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = strokeWidth,
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.bank != bank || old.strokeWidth != strokeWidth;
}
