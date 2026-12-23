import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/protocol/player_style.dart';
import 'cards/playing_card.dart';

/// Meilleure main formée par mes cartes et le tableau (fonction pure,
/// testée), ou `null` sans cartes.
String? bestHandLabel(List<Card>? hole, List<Card> board) {
  if (hole == null || hole.isEmpty) return null;
  return HandEvaluator.evaluate([...hole, ...board]).labelFr;
}

/// Mes cartes, cachées par défaut : un appui long les montre (on ne les
/// expose pas aux voisins de table).
class MyHand extends StatefulWidget {
  /// Crée la vue.
  const MyHand({
    required this.cards,
    required this.board,
    this.folded = false,
    this.cardWidth = 64,
    this.haptics = true,
    this.onLook,
    this.style,
    super.key,
  });

  /// Appelé quand je lève ou repose mes cartes.
  final void Function({required bool looking})? onLook;

  /// Mon apparence, pour le dos des cartes.
  final PlayerStyle? style;

  /// Mes cartes.
  final List<Card> cards;

  /// Cartes communes.
  final List<Card> board;

  /// Je me suis couché.
  final bool folded;

  /// Largeur d'une carte.
  final double cardWidth;

  /// Vibration courte quand les cartes s'affichent.
  final bool haptics;

  @override
  State<MyHand> createState() => _MyHandState();
}

class _MyHandState extends State<MyHand> {
  bool _visible = false;

  void _show(bool visible) {
    if (_visible == visible) return;
    if (visible && widget.haptics) HapticFeedback.selectionClick();
    setState(() => _visible = visible);
    widget.onLook?.call(looking: visible);
  }

  @override
  void dispose() {
    if (_visible) widget.onLook?.call(looking: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = bestHandLabel(widget.cards, widget.board);
    final theme = Theme.of(context);
    return Semantics(
      label: _visible
          ? 'Vos cartes : ${widget.cards.map((c) => c.labelFr).join(', ')}. '
                '${label ?? ''}'
          : 'Vos cartes, cachées',
      hint: Textes.holdToSee,
      onLongPress: () => _show(!_visible),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (_) => _show(true),
        onLongPressEnd: (_) => _show(false),
        onLongPressCancel: () => _show(false),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, card) in widget.cards.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Transform.rotate(
                    angle: i == 0 ? -0.05 : 0.05,
                    child: PlayingCardView(
                      card: _visible ? card : null,
                      width: widget.cardWidth,
                      dimmed: widget.folded && !_visible,
                      style: widget.style,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _visible ? (label ?? '') : Textes.holdToSee,
              style: theme.textTheme.labelMedium?.copyWith(
                color: _visible ? AppColors.gold : AppColors.textMuted,
                fontWeight: _visible ? FontWeight.bold : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
