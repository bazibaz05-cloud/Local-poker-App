import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../app/format.dart';
import '../../../app/theme.dart';
import '../../../network/protocol/player_style.dart';
import '../../style/style_view.dart';

/// Piles à dessiner pour un montant (fonction pure, testée) : une pile par
/// valeur de jeton, de la plus forte à la plus faible, chacune limitée à
/// [maxPerStack] jetons visibles, et au plus [maxStacks] piles.
List<ChipCount> chipStacksFor(
  int amount,
  ChipSet chipSet, {
  int maxPerStack = 10,
  int maxStacks = 4,
}) {
  if (amount <= 0) return const [];
  final breakdown = chipSet.breakdown(amount);
  return [
    for (final c in breakdown.take(maxStacks))
      ChipCount(c.denomination, c.count > maxPerStack ? maxPerStack : c.count),
  ];
}

/// Dessine des piles de jetons vues de trois quarts.
class ChipStackPainter extends CustomPainter {
  /// Crée le peintre.
  ChipStackPainter({required this.stacks, required this.chipWidth, this.style});

  /// Piles (voir [chipStacksFor]).
  final List<ChipCount> stacks;

  /// Largeur d'un jeton.
  final double chipWidth;

  /// Apparence du joueur à qui sont les jetons, dessinés alors en pixels.
  final PlayerStyle? style;

  /// Hauteur d'un jeton à plat (ellipse).
  double get chipHeight => chipWidth * 0.42;

  /// Épaisseur d'un jeton dans la pile.
  double get thickness => chipWidth * 0.14;

  /// Taille nécessaire pour [stacks].
  static Size sizeFor(List<ChipCount> stacks, double chipWidth) {
    if (stacks.isEmpty) return Size.zero;
    final tallest = stacks.fold(0, (m, s) => s.count > m ? s.count : m);
    return Size(
      stacks.length * chipWidth + (stacks.length - 1) * chipWidth * 0.12,
      chipWidth * 0.42 + (tallest - 1) * chipWidth * 0.14,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < stacks.length; i++) {
      final left = i * chipWidth * 1.12;
      final color = Color(stacks[i].denomination.color);
      for (var j = 0; j < stacks[i].count; j++) {
        final top = size.height - chipHeight - j * thickness;
        final rect = Rect.fromLTWH(left, top, chipWidth, chipHeight);
        final style = this.style;
        style == null
            ? _chip(canvas, rect, color)
            : _pixelChip(canvas, rect, color, style);
      }
    }
  }

  void _pixelChip(Canvas canvas, Rect rect, Color color, PlayerStyle style) {
    final argb = color.toARGB32() & 0xFFFFFF;
    final chip = PixelSprite.chip(
      style,
      color: argb,
      // Des marques claires se perdraient sur un jeton blanc ou jaune.
      mark: color.computeLuminance() > 0.5 ? 0xC4533F : 0xFDF3DC,
    );
    final height = rect.width * chip.height / chip.width;
    chip.paint(
      canvas,
      Rect.fromLTWH(
        rect.left,
        rect.bottom + thickness * 0.6 - height,
        rect.width,
        height,
      ),
    );
  }

  void _chip(Canvas canvas, Rect rect, Color color) {
    final side = Rect.fromLTWH(
      rect.left,
      rect.top + thickness * 0.6,
      rect.width,
      rect.height,
    );
    final dark = Color.lerp(color, Colors.black, 0.45)!;
    canvas
      ..drawOval(side, Paint()..color = dark)
      ..drawOval(rect, Paint()..color = color);
    // Liseré clair et marques de bord.
    final edge = Paint()
      ..color = Color.lerp(color, Colors.white, 0.75)!
      ..style = PaintingStyle.stroke
      ..strokeWidth = rect.height * 0.14;
    final inner = rect.deflate(rect.height * 0.2);
    canvas.drawOval(inner, edge);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (final dx in [-0.42, 0.0, 0.42]) {
      final c = Offset(
        rect.center.dx + dx * rect.width,
        dx == 0 ? rect.top + rect.height * 0.07 : rect.center.dy,
      );
      canvas.drawCircle(c, rect.height * 0.09, stripe);
    }
    canvas.drawOval(
      rect,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(ChipStackPainter old) =>
      old.chipWidth != chipWidth ||
      old.style != style ||
      !_same(old.stacks, stacks);

  static bool _same(List<ChipCount> a, List<ChipCount> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].count != b[i].count ||
          a[i].denomination.value != b[i].denomination.value) {
        return false;
      }
    }
    return true;
  }
}

/// Montant en jetons : piles dessinées et montant écrit.
class ChipStackView extends StatelessWidget {
  /// Crée la vue.
  const ChipStackView({
    required this.amount,
    required this.chipSet,
    this.chipWidth = 16,
    this.showLabel = true,
    this.maxStacks = 3,
    this.style,
    super.key,
  });

  /// Montant.
  final int amount;

  /// Valeurs des jetons de la table.
  final ChipSet chipSet;

  /// Largeur d'un jeton.
  final double chipWidth;

  /// Affiche le montant à côté des piles.
  final bool showLabel;

  /// Nombre maximal de piles.
  final int maxStacks;

  /// Apparence du joueur à qui sont les jetons.
  final PlayerStyle? style;

  @override
  Widget build(BuildContext context) {
    if (amount <= 0) return const SizedBox.shrink();
    final stacks = chipStacksFor(amount, chipSet, maxStacks: maxStacks);
    final painter = ChipStackPainter(
      stacks: stacks,
      chipWidth: chipWidth,
      style: style,
    );
    return Semantics(
      label: '${formatChips(amount)} jetons',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CustomPaint(
            size: ChipStackPainter.sizeFor(stacks, chipWidth),
            painter: painter,
          ),
          if (showLabel) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                formatChips(amount),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
