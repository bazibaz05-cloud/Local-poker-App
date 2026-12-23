import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/theme.dart';
import '../../network/network.dart';
import 'board_view.dart';
import 'cards/playing_card.dart';
import 'chips/chip_painter.dart';
import 'effects/table_animator.dart';
import 'effects/table_plan.dart';
import 'gesture_watch.dart';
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

/// Montant affichable par des jetons : arrondi à l'unité, au moins une.
int displayableAmount(int amount, ChipSet chipSet) {
  final unit = chipSet.unit;
  final rounded = amount - amount % unit;
  return rounded <= 0 ? unit : rounded;
}

/// Table vue de dessus : tapis, sièges, mises, tableau et pots.
class PokerTable extends StatelessWidget {
  /// Crée la vue.
  const PokerTable({
    required this.ui,
    this.frame,
    this.reducedMotion = false,
    this.onMyTimerTick,
    super.key,
  });

  /// Données affichées.
  final TableUi ui;

  /// Animation en cours : valeurs retenues et objets en vol.
  final TableFrame? frame;

  /// Animations réduites (halo de tapis fixe).
  final bool reducedMotion;

  /// Secondes restantes de mon minuteur.
  final void Function(int secondsLeft)? onMyTimerTick;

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
      onTick: s.seat == ui.mySeat ? onMyTimerTick : null,
    );
  }

  /// Mise affichée : celle d'avant tant que ses jetons sont en vol.
  int _betOf(SeatState s) {
    final f = frame;
    if (f == null || !f.holds(HiddenBet(s.seat))) return s.bet;
    return f.previousSeat(s.seat)?.bet ?? 0;
  }

  /// Tapis affiché : celui d'avant tant que ses gains sont en vol.
  int _stackOf(SeatState s) {
    final f = frame;
    if (f == null || !f.holds(HiddenStack(s.seat))) return s.stack;
    return f.previousSeat(s.seat)?.stack ?? s.stack;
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
    final f = frame;
    final pots = f != null && f.holds(const HiddenPots())
        ? f.previous.pots
        : t.pots;
    final chipSet = ui.config.chipSet;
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

        const betBox = Size(92, 28);
        final slotOf = {for (final slot in slots) slot.seat: slot};
        Offset? centerOf(Spot spot) => switch (spot) {
          SeatSpot(:final seat) => switch (slotOf[seat]) {
            final slot? =>
              at(slot.position, seatSize) + Offset(seatSize.width / 2, 29),
            null => null,
          },
          BetSpot(:final seat) => switch (slotOf[seat]) {
            final slot? =>
              at(slot.bet, betBox) +
                  Offset(betBox.width / 2, betBox.height / 2),
            null => null,
          },
          PotSpot() => Offset(
            size.width / 2,
            size.height / 2 + cardWidth * 0.7 + 16,
          ),
        };

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: CustomPaint(painter: const FeltPainter())),
            Align(
              child: BoardView(
                board: t.board,
                pots: pots,
                potTotal: t.potTotal,
                chipSet: chipSet,
                highlight: highlight,
                flips: f?.flips ?? const {},
                cardWidth: cardWidth,
                style: ui.styleOf(ui.mySeat),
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
              if (ui.seat(slot.seat) case final s? when _betOf(s) > 0)
                Positioned(
                  left: at(slot.bet, betBox).dx,
                  top: at(slot.bet, betBox).dy,
                  width: betBox.width,
                  height: betBox.height,
                  // Réduite si besoin (grosse mise sur un petit écran).
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ChipStackView(
                      amount: _betOf(s),
                      chipSet: chipSet,
                      chipWidth: 13,
                      style: ui.styleOf(s.seat),
                    ),
                  ),
                ),
            for (final slot in slots)
              if (ui.seat(slot.seat) case final s?)
                Positioned(
                  key: ValueKey('seat-${s.seat}'),
                  left: at(slot.position, seatSize).dx,
                  top: at(slot.position, seatSize).dy,
                  child: GestureWatch(
                    gestures: ui.gestures,
                    builder: (context, gestures) => SeatTile(
                      seat: s,
                      stack: _stackOf(s),
                      badges: badgesOf(t, s.seat),
                      timer: _timerFor(s),
                      isMe: s.seat == ui.mySeat,
                      showCards: f == null || !f.holds(HiddenCards(s.seat)),
                      shown: shown[s.seat],
                      won: won[s.seat],
                      allIn:
                          s.status == SeatStatus.allIn &&
                          t.phase != WirePhase.complete,
                      reducedMotion: reducedMotion,
                      looking: ui.looking.contains(s.seat),
                      gesture: gestures[s.seat],
                      style: ui.styleOf(s.seat),
                    ),
                  ),
                ),
            if (f != null)
              for (final (flight, progress) in f.active)
                if ((centerOf(flight.from), centerOf(flight.to)) case (
                  final from?,
                  final to?,
                ))
                  _FlightView(
                    flight: flight,
                    position: Offset.lerp(
                      from,
                      to,
                      _curveOf(flight).transform(progress),
                    )!,
                    progress: progress,
                    chipSet: chipSet,
                    style: ui.styleOf(
                      _ownerOf(flight.from) ?? _ownerOf(flight.to),
                    ),
                  ),
          ],
        );
      },
    );
  }
}

Curve _curveOf(Flight flight) => switch (flight) {
  ChipFlight(to: PotSpot()) => Curves.easeInOutCubic,
  ChipFlight(from: PotSpot()) => Curves.easeInOutCubic,
  ChipFlight() => Curves.easeOutCubic,
  CardFlight() => Curves.easeOut,
};

/// Siège du joueur à qui appartient [spot], `null` pour le pot.
int? _ownerOf(Spot spot) => switch (spot) {
  SeatSpot(:final seat) || BetSpot(:final seat) => seat,
  PotSpot() => null,
};

/// Objet en vol, centré sur [position].
class _FlightView extends StatelessWidget {
  const _FlightView({
    required this.flight,
    required this.position,
    required this.progress,
    required this.chipSet,
    required this.style,
  });

  final Flight flight;
  final Offset position;
  final double progress;
  final ChipSet chipSet;
  final PlayerStyle? style;

  @override
  Widget build(BuildContext context) {
    final child = switch (flight) {
      ChipFlight(:final single?) => ChipStackView(
        amount: displayableAmount(single.value, chipSet),
        chipSet: chipSet,
        chipWidth: 13,
        maxStacks: 1,
        style: style,
        showLabel: false,
      ),
      ChipFlight(:final amount) => ChipStackView(
        amount: displayableAmount(amount, chipSet),
        chipSet: chipSet,
        style: style,
        chipWidth: 13,
        showLabel: false,
      ),
      CardFlight() => Transform.rotate(
        angle: (1 - progress) * 0.8,
        child: PlayingCardView(width: 22, style: style),
      ),
    };
    return Positioned(
      left: position.dx,
      top: position.dy,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: child,
          ),
        ),
      ),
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
