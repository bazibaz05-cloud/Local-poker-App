import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/protocol/player_style.dart';
import 'cards/playing_card.dart';
import 'chips/chip_painter.dart';

/// Centre de la table : pots et cartes communes.
class BoardView extends StatelessWidget {
  /// Crée la vue.
  const BoardView({
    required this.board,
    required this.pots,
    required this.potTotal,
    required this.chipSet,
    this.highlight = const {},
    this.cardWidth = 44,
    this.caption,
    this.flips = const {},
    this.style,
    super.key,
  });

  /// Cartes en cours de retournement : indice → avancement (négatif avant
  /// le début : dos visible).
  final Map<int, double> flips;

  /// Mon apparence, pour le dos des cartes du paquet.
  final PlayerStyle? style;

  /// Texte affiché au-dessus des cartes à la place du pot (résultat de la
  /// main).
  final Widget? caption;

  /// Cartes communes retournées.
  final List<Card> board;

  /// Pots constitués (sans les mises du tour).
  final List<Pot> pots;

  /// Total en jeu (mises du tour comprises).
  final int potTotal;

  /// Valeurs des jetons.
  final ChipSet chipSet;

  /// Cartes de la main gagnante, mises en évidence.
  final Set<Card> highlight;

  /// Largeur d'une carte.
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (caption case final c?)
          c
        else if (potTotal > 0)
          Semantics(
            label: 'Pot total ${formatChips(potTotal)}',
            excludeSemantics: true,
            child: Text(
              '${Textes.pot} : ${formatChips(potTotal)}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        const SizedBox(height: 4),
        Semantics(
          label: board.isEmpty
              ? 'Aucune carte commune'
              : 'Cartes communes : ${board.map((c) => c.labelFr).join(', ')}',
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                if (i < board.length)
                  FlipCard(
                    key: ValueKey('board-${board[i].code}'),
                    progress: flips[i],
                    width: cardWidth,
                    style: style,
                    face: PlayingCardView(
                      card: board[i],
                      width: cardWidth,
                      highlight: highlight.contains(board[i])
                          ? AppColors.gold
                          : null,
                      dimmed:
                          highlight.isNotEmpty && !highlight.contains(board[i]),
                    ),
                  )
                else
                  CardSlot(width: cardWidth),
              ],
            ],
          ),
        ),
        if (pots.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final (i, pot) in pots.indexed)
                Tooltip(
                  message: i == 0 ? Textes.mainPot : Textes.sidePot(i),
                  child: ChipStackView(
                    amount: pot.amount,
                    chipSet: chipSet,
                    chipWidth: 14,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Carte retournée en 3D (rotation autour de l'axe vertical, avec
/// perspective) : le dos jusqu'à 90°, puis la face.
class FlipCard extends StatelessWidget {
  /// Crée la carte.
  const FlipCard({
    required this.face,
    required this.width,
    this.progress,
    this.style,
    super.key,
  });

  /// Face de la carte.
  final Widget face;

  /// Largeur de la carte.
  final double width;

  /// Apparence qui donne le dos.
  final PlayerStyle? style;

  /// Avancement du retournement (0 à 1), négatif avant le début, `null`
  /// hors animation (face visible).
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    if (p == null || p >= 1) return face;
    if (p <= 0) return PlayingCardView(width: width, style: style);
    final angle = p * math.pi;
    final showFace = angle > math.pi / 2;
    final transform = Matrix4.identity()
      ..setEntry(3, 2, 0.0015)
      ..multiply(Matrix4.rotationY(showFace ? angle - math.pi : angle));
    return Transform(
      alignment: Alignment.center,
      transform: transform,
      child: showFace ? face : PlayingCardView(width: width, style: style),
    );
  }
}
