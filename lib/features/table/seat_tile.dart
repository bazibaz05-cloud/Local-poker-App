import 'dart:async';

import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';
import '../style/style_tile.dart';
import 'cards/playing_card.dart';
import 'gesture_watch.dart';
import 'timer_ring.dart';

/// Taille d'un siège sur la table.
const seatSize = Size(84, 112);

/// Badges de position d'un siège.
enum SeatBadge {
  /// Bouton (donneur).
  dealer(Textes.dealer),

  /// Petite blind.
  smallBlind(Textes.smallBlindBadge),

  /// Grosse blind.
  bigBlind(Textes.bigBlindBadge);

  const SeatBadge(this.label);

  /// Texte du badge.
  final String label;
}

/// Compte à rebours affiché sur un siège.
final class SeatTimer {
  /// Crée le compte à rebours.
  const SeatTimer({
    required this.remainingMs,
    required this.totalMs,
    required this.bank,
    this.onTick,
  });

  /// Temps restant, recalculé à chaque image.
  final int Function() remainingMs;

  /// Durée de l'anneau plein.
  final int totalMs;

  /// Banque de temps en cours.
  final bool bank;

  /// Appelé à chaque seconde entière restante.
  final void Function(int secondsLeft)? onTick;
}

/// Texte d'état d'un siège (fonction pure, testée).
String? seatStatusText(SeatState s, {ShownHand? shown, int? won}) {
  if (won != null && won > 0) return '+${formatChips(won)}';
  if (shown != null) return shown.category.nameFr;
  if (s.status == SeatStatus.eliminated) return Textes.eliminated;
  if (!s.connected) return Textes.offline;
  if (s.absent) return Textes.away;
  if (s.status == SeatStatus.folded) return Textes.folded;
  if (s.status == SeatStatus.allIn) return Textes.allInStatus;
  return null;
}

/// Un siège : avatar, minuteur, badges, cartes, pseudo et tapis.
class SeatTile extends StatelessWidget {
  /// Crée le siège.
  const SeatTile({
    required this.seat,
    this.stack,
    this.badges = const [],
    this.timer,
    this.isMe = false,
    this.showCards = true,
    this.shown,
    this.won,
    this.allIn = false,
    this.reducedMotion = false,
    this.looking = false,
    this.gesture,
    this.style,
    super.key,
  });

  /// État du siège.
  final SeatState seat;

  /// Tapis affiché, s'il diffère de celui de l'état (gains en vol).
  final int? stack;

  /// Halo de tapis (le joueur est à tapis et la main n'est pas finie).
  final bool allIn;

  /// Animations réduites : bordure fixe au lieu du halo pulsé.
  final bool reducedMotion;

  /// Regarde ses cartes en ce moment.
  final bool looking;

  /// Geste en cours, écrit à la place de la dernière action.
  final TableGesture? gesture;

  /// Apparence choisie par le joueur.
  final PlayerStyle? style;

  /// Badges de position.
  final List<SeatBadge> badges;

  /// Compte à rebours si c'est à ce joueur de parler.
  final SeatTimer? timer;

  /// Vrai pour mon siège.
  final bool isMe;

  /// Affiche ses cartes (dos, ou faces si elles sont montrées).
  final bool showCards;

  /// Main montrée à l'abattage.
  final ShownHand? shown;

  /// Gain de la main.
  final int? won;

  bool get _inactive =>
      seat.status == SeatStatus.folded || seat.status == SeatStatus.eliminated;

  @override
  Widget build(BuildContext context) {
    final status = switch (gesture) {
      final g? when seat.connected => gestureLabel(g),
      _ => seatStatusText(seat, shown: shown, won: won),
    };
    final theme = Theme.of(context);
    final avatar = PlayerBadge(
      radius: 22,
      background: isMe ? AppColors.gold : AppColors.feltLight,
      foreground: isMe ? Colors.black : AppColors.text,
      style: style,
      fallback: initialsOf(seat.pseudo),
    );
    final t = timer;
    Widget ringed = t == null
        ? Padding(padding: const EdgeInsets.all(5), child: avatar)
        : TimerRing(
            remainingMs: t.remainingMs,
            totalMs: t.totalMs,
            bank: t.bank,
            onTick: t.onTick,
            child: avatar,
          );
    if (allIn) {
      ringed = AllInHalo(reduced: reducedMotion, child: ringed);
    }
    if (!seat.connected || seat.absent) {
      ringed = Stack(
        clipBehavior: Clip.none,
        children: [
          ringed,
          Positioned(
            left: -2,
            bottom: -2,
            child: Icon(
              seat.connected ? Icons.hourglass_bottom : Icons.wifi_off,
              size: 16,
              color: AppColors.danger,
            ),
          ),
        ],
      );
    }
    if (looking) {
      ringed = Stack(
        clipBehavior: Clip.none,
        children: [
          ringed,
          const Positioned(
            left: -6,
            top: -4,
            child: CircleAvatar(
              radius: 10,
              backgroundColor: AppColors.text,
              child: Icon(Icons.visibility, size: 14, color: Colors.black),
            ),
          ),
        ],
      );
    }
    final cards = seat.cards;
    final label = [
      seat.pseudo,
      '${formatChips(stack ?? seat.stack)} jetons',
      ?status,
      if (looking) Textes.looksAtCards,
      if (badges.isNotEmpty) badges.map((b) => b.label).join(', '),
      if (t != null) Textes.yourTurn,
    ].join(', ');
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: _inactive ? 0.55 : 1,
        child: SizedBox.fromSize(
          size: seatSize,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 58,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    if (showCards && seat.hasCards && !isMe)
                      Positioned(
                        top: 0,
                        child: _MiniCards(cards: cards, style: style),
                      ),
                    ringed,
                    if (badges.isNotEmpty)
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Column(
                          children: [for (final b in badges) _Badge(b)],
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                width: seatSize.width,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(8),
                  border: t != null
                      ? Border.all(color: AppColors.gold, width: 1.5)
                      : null,
                ),
                child: Column(
                  children: [
                    Text(
                      seat.pseudo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: isMe ? FontWeight.bold : null,
                      ),
                    ),
                    Text(
                      formatChips(stack ?? seat.stack),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.gold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (status != null)
                Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: won != null && won! > 0
                        ? AppColors.gold
                        : AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halo autour d'un joueur à tapis : pulsé, ou bordure fixe en animations
/// réduites.
class AllInHalo extends StatefulWidget {
  /// Crée le halo.
  const AllInHalo({required this.child, this.reduced = false, super.key});

  /// Avatar entouré.
  final Widget child;

  /// Bordure fixe.
  final bool reduced;

  @override
  State<AllInHalo> createState() => _AllInHaloState();
}

class _AllInHaloState extends State<AllInHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(AllInHalo old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.reduced) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      unawaited(_pulse.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduced) {
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.danger, width: 2.5),
        ),
        child: widget.child,
      );
    }
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_pulse.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.danger.withValues(alpha: 0.35 + 0.4 * v),
                blurRadius: 6 + 10 * v,
                spreadRadius: 1 + 3 * v,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _MiniCards extends StatelessWidget {
  const _MiniCards({required this.cards, required this.style});

  final List<Card>? cards;
  final PlayerStyle? style;

  @override
  Widget build(BuildContext context) {
    final faces = cards;
    const width = 24.0;
    if (faces != null && faces.length == 2) {
      // Cartes montrées : agrandies et décalées vers le haut.
      return Transform.translate(
        offset: const Offset(0, -26),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PlayingCardView(card: faces[0], width: 30),
            const SizedBox(width: 2),
            PlayingCardView(card: faces[1], width: 30),
          ],
        ),
      );
    }
    return Transform.translate(
      offset: const Offset(18, -8),
      child: SizedBox(
        width: width * 1.6,
        height: width / (63 / 88),
        child: Stack(
          children: [
            Transform.rotate(
              angle: -0.15,
              child: PlayingCardView(width: width, style: style),
            ),
            Positioned(
              left: width * 0.5,
              child: Transform.rotate(
                angle: 0.12,
                child: PlayingCardView(width: width, style: style),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.badge);

  final SeatBadge badge;

  @override
  Widget build(BuildContext context) {
    final dealer = badge == SeatBadge.dealer;
    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: dealer ? Colors.white : AppColors.rail,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black26),
      ),
      child: Text(
        badge.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: dealer ? Colors.black : AppColors.text,
        ),
      ),
    );
  }
}
