import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../network/protocol/player_style.dart';
import '../../style/style_view.dart';
import 'card_painter.dart';

/// Carte à jouer, face visible ou dos, avec son libellé d'accessibilité
/// (« As de pique »).
class PlayingCardView extends StatelessWidget {
  /// Carte face visible ([card] non nul) ou dos ([card] nul).
  const PlayingCardView({
    super.key,
    this.card,
    this.width = 48,
    this.dimmed = false,
    this.highlight,
    this.style,
  });

  /// Carte donnée par son code (« As », « Td »).
  PlayingCardView.code(String code, {super.key, this.width = 48})
    : card = Card.parse(code),
      dimmed = false,
      highlight = null,
      style = null;

  /// Carte, ou `null` pour le dos.
  final Card? card;

  /// Largeur en dp (la hauteur suit le format de la carte).
  final double width;

  /// Carte grisée.
  final bool dimmed;

  /// Liseré coloré.
  final Color? highlight;

  /// Apparence du joueur à qui est la carte, pour son dos.
  final PlayerStyle? style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: card?.labelFr ?? 'Carte cachée',
    image: true,
    child: SizedBox(
      width: width,
      height: width / cardAspectRatio,
      child: CustomPaint(
        painter: CardPainter(
          card: card,
          dimmed: dimmed,
          highlight: highlight,
          back: switch (style) {
            final style? when card == null => PixelSprite.back(style),
            _ => null,
          },
        ),
      ),
    ),
  );
}

/// Emplacement vide (carte commune pas encore retournée).
class CardSlot extends StatelessWidget {
  /// Crée l'emplacement.
  const CardSlot({super.key, this.width = 48});

  /// Largeur en dp.
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width / cardAspectRatio,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(width * 0.1),
        border: Border.all(color: const Color(0x40FFFFFF), width: 1.2),
      ),
    ),
  );
}
