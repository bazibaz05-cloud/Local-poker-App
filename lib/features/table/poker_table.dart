import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/theme.dart';
import '../../network/network.dart';
import 'board_view.dart';
import 'chips/chip_painter.dart';
import 'hand_result.dart';
import 'seat_layout.dart';
import 'seat_tile.dart';
import 'table_ui.dart';

/// Cartes du tableau à mettre en évidence : la meilleure main du premier
/// gagnant du pot principal, si elle a été montrée (fonction pure, testée).
Set<Card> winningBoardCards(TableUi ui) {
  final result = ui.currentResult;
  if (result == null || result.pots.isEmpty) return const {};
  final shown = ui.shownHands;
  for (final share in result.pots.first.shares) {
    final hand = shown[share.seat];
    if (hand == null || ui.table.board.isEmpty) continue;
    final best = HandEvaluator.evaluate([...hand.cards, ...ui.table.board]);
    return best.cards.where(ui.table.board.contains).toSet();
  }
  return const {};
}

/// Badges de position du siège [seat].
List<SeatBadge> badgesOf(TableStatePayload t, int seat) => [
  if (t.buttonSeat == seat) SeatBadge.dealer,
  if (t.smallBlindSeat == seat) SeatBadge.smallBlind,
  if (t.bigBlindSeat == seat) SeatBadge.bigBlind,
];

/// Table vue de dessus : tapis, sièges, mises, tableau et pots.
class PokerTable extends StatelessWidget {
  /// Crée la vue.
  const PokerTable({required this.ui, super.key});

  /// Données affichées.
  final TableUi ui;

  SeatTimer? _timerFor(SeatState s) {
    final t = ui.table;
    final turn = t.turn;
    if (turn == null || turn.seat != s.seat || t.phase != WirePhase.betting) {
      return null;
    }
    final total = turn.usingTimeBank
        ? ui.config.timeBank.inMilliseconds
        : ui.config.actionTimeout.inMilliseconds;
    final paused = t.paused;
    return SeatTimer(
      remainingMs: paused
          ? () => turn.remainingMs
          : () => ui.remainingMs(turn.deadline),
      totalMs: total,
      bank: turn.usingTimeBank,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ui.table;
    final anchor =
        ui.mySeat ??
        t.seats
            .where((s) => s.status != SeatStatus.eliminated)
            .map((s) => s.seat)
            .firstOrNull;
    final slots = layoutSeats(rotateSeats(t.seats.map((s) => s.seat), anchor));
    final shown = ui.shownHands;
    final won = ui.winnings;
    final highlight = winningBoardCards(ui);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final cardWidth = (size.width * 0.115).clamp(32.0, 52.0);
        Offset at(Offset rel, Size child) {
          final x = (rel.dx * size.width - child.width / 2).clamp(
            0.0,
            size.width - child.width,
          );
          final y = (rel.dy * size.height - child.height / 2).clamp(
            0.0,
            size.height - child.height,
          );
          return Offset(x, y);
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: CustomPaint(painter: const FeltPainter())),
            Align(
              child: BoardView(
                board: t.board,
                pots: t.pots,
                potTotal: t.potTotal,
                chipSet: ui.config.chipSet,
                highlight: highlight,
                cardWidth: cardWidth,
                caption: switch (ui.currentResult) {
                  final result?
                      when t.phase == WirePhase.complete &&
                          !(t.isOver && ui.gameOver != null) =>
                    HandResultPanel(ui: ui, result: result),
                  _ => null,
                },
              ),
            ),
            for (final slot in slots)
              if (ui.seat(slot.seat) case final s? when s.bet > 0)
                Positioned(
                  left: at(slot.bet, const Size(70, 28)).dx,
                  top: at(slot.bet, const Size(70, 28)).dy,
                  width: 70,
                  height: 28,
                  child: Center(
                    child: ChipStackView(
                      amount: s.bet,
                      chipSet: ui.config.chipSet,
                      chipWidth: 13,
                    ),
                  ),
                ),
            for (final slot in slots)
              if (ui.seat(slot.seat) case final s?)
                Positioned(
                  key: ValueKey('seat-${s.seat}'),
                  left: at(slot.position, seatSize).dx,
                  top: at(slot.position, seatSize).dy,
                  child: SeatTile(
                    seat: s,
                    badges: badgesOf(t, s.seat),
                    timer: _timerFor(s),
                    isMe: s.seat == ui.mySeat,
                    shown: shown[s.seat],
                    won: won[s.seat],
                  ),
                ),
          ],
        );
      },
    );
  }
}

/// Tapis de jeu ovale avec sa bordure.
class FeltPainter extends CustomPainter {
  /// Crée le peintre.
  const FeltPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final outer = (Offset.zero & size).deflate(size.shortestSide * 0.06);
    final rail = RRect.fromRectAndRadius(
      outer,
      Radius.circular(outer.shortestSide / 2),
    );
    final felt = rail.deflate(outer.shortestSide * 0.045);
    canvas
      ..drawRRect(
        rail.shift(const Offset(0, 4)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..drawRRect(rail, Paint()..color = AppColors.rail)
      ..drawRRect(
        felt,
        Paint()
          ..shader = RadialGradient(
            colors: const [AppColors.feltLight, AppColors.felt],
            radius: 0.8,
          ).createShader(felt.outerRect),
      )
      ..drawRRect(
        felt.deflate(10),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.08)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(FeltPainter old) => false;
}
