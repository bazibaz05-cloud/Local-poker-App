import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Card;

import '../../../app/format.dart';
import '../../../app/textes.dart';
import '../../../app/theme.dart';
import '../../../network/network.dart';
import '../poker_table.dart';
import '../table_ui.dart';
import 'table_plan.dart';

/// Image d'une animation en cours : l'état précédent, le plan et le temps
/// écoulé depuis la réception du nouvel état.
final class TableFrame {
  /// Crée l'image.
  const TableFrame({
    required this.previous,
    required this.plan,
    required this.elapsedMs,
  });

  /// État avant le nouvel état.
  final TableStatePayload previous;

  /// Effets à jouer.
  final TablePlan plan;

  /// Temps écoulé (ms).
  final int elapsedMs;

  /// Vrai si [key] doit encore afficher sa valeur précédente.
  bool holds(Hidden key) {
    for (final f in plan.flights) {
      if (f.hides == key && elapsedMs < f.endMs) return true;
    }
    return false;
  }

  /// Objets en vol et avancement de leur trajet (0 à 1).
  List<(Flight, double)> get active => [
    for (final f in plan.flights)
      if (elapsedMs >= f.startMs && elapsedMs < f.endMs)
        (f, (elapsedMs - f.startMs) / f.durationMs),
  ];

  /// Cartes communes en cours de retournement : indice → avancement
  /// (négatif tant que le retournement n'a pas commencé : dos visible).
  Map<int, double> get flips => {
    for (final MapEntry(key: index, value: start) in plan.flips.entries)
      if (elapsedMs < start + Timing.flip)
        index: (elapsedMs - start) / Timing.flip,
  };

  /// Siège [seat] dans l'état précédent.
  SeatState? previousSeat(int seat) {
    for (final s in previous.seats) {
      if (s.seat == seat) return s;
    }
    return null;
  }
}

/// Table animée (PLAN §9.6) : l'état est affiché tout de suite, seuls les
/// objets en vol (jetons, cartes) sont différés visuellement. Un nouvel état
/// termine les animations en cours. Joue aussi les sons et les vibrations
/// de la table.
class AnimatedPokerTable extends StatefulWidget {
  /// Crée la table.
  const AnimatedPokerTable({
    required this.ui,
    this.reducedMotion = false,
    this.haptics = false,
    this.onSound,
    super.key,
  });

  /// Données affichées.
  final TableUi ui;

  /// Animations réduites : ni vols, ni retournements, halo fixe.
  final bool reducedMotion;

  /// Vibrations activées.
  final bool haptics;

  /// Son à jouer (le filtrage D8 est fait par l'appelant).
  final void Function(SoundCue cue)? onSound;

  @override
  State<AnimatedPokerTable> createState() => _AnimatedPokerTableState();
}

class _AnimatedPokerTableState extends State<AnimatedPokerTable>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _elapsed = ValueNotifier<int>(0);
  final _timers = <Timer>{};
  TableStatePayload? _previous;
  TablePlan _plan = TablePlan.none;
  int? _requestId;
  LevelInfo? _levelUp;
  Timer? _levelTimer;

  @override
  void initState() {
    super.initState();
    _requestId = widget.ui.currentRequest?.requestId;
  }

  @override
  void didUpdateWidget(AnimatedPokerTable old) {
    super.didUpdateWidget(old);
    final before = old.ui.table;
    final after = widget.ui.table;
    if (after.stateVersion != before.stateVersion) _onState(before, after);
    final request = widget.ui.currentRequest;
    if (request != null && request.requestId != _requestId) {
      // C'est à moi de parler.
      if (widget.haptics) unawaited(HapticFeedback.mediumImpact());
    }
    _requestId = request?.requestId;
  }

  void _onState(TableStatePayload before, TableStatePayload after) {
    final plan = planTable(before, after, widget.ui.config.chipSet);
    // Un nouvel état termine instantanément les animations en cours.
    _ticker.stop();
    _elapsed.value = 0;
    _previous = before;
    _plan = widget.reducedMotion
        ? TablePlan(sounds: plan.sounds, levelUp: plan.levelUp)
        : plan;
    if (_plan.flights.isNotEmpty || _plan.flips.isNotEmpty) {
      unawaited(_ticker.start());
    }
    for (final cue in plan.sounds) {
      _schedule(cue);
    }
    if (plan.levelUp case final level?) {
      _levelUp = level;
      _levelTimer?.cancel();
      _levelTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _levelUp = null);
      });
    }
  }

  void _schedule(SoundCue cue) {
    final onSound = widget.onSound;
    if (onSound == null) return;
    if (cue.delayMs <= 0) {
      onSound(cue);
      return;
    }
    late final Timer timer;
    timer = Timer(Duration(milliseconds: cue.delayMs), () {
      _timers.remove(timer);
      if (mounted) widget.onSound?.call(cue);
    });
    _timers.add(timer);
  }

  void _onTick(Duration elapsed) {
    final ms = elapsed.inMilliseconds;
    if (ms >= _plan.endMs) {
      _ticker.stop();
      setState(() => _plan = TablePlan.none);
      return;
    }
    _elapsed.value = ms;
  }

  /// Chaque seconde des 5 dernières de mon minuteur : bip et vibration.
  void _onMyTimerTick(int secondsLeft) {
    if (secondsLeft < 1 || secondsLeft > 5) return;
    if (widget.haptics) unawaited(HapticFeedback.selectionClick());
    widget.onSound?.call(
      SoundCue(Sfx.timerAlert, SoundScope.player, seat: widget.ui.mySeat),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    for (final t in _timers) {
      t.cancel();
    }
    _levelTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final previous = _previous;
    final animating = _plan.flights.isNotEmpty || _plan.flips.isNotEmpty;
    final level = _levelUp;
    return Stack(
      children: [
        Positioned.fill(
          child: ValueListenableBuilder<int>(
            valueListenable: _elapsed,
            builder: (context, ms, _) => PokerTable(
              ui: widget.ui,
              frame: previous != null && animating
                  ? TableFrame(previous: previous, plan: _plan, elapsedMs: ms)
                  : null,
              reducedMotion: widget.reducedMotion,
              onMyTimerTick: _onMyTimerTick,
            ),
          ),
        ),
        if (level != null)
          Positioned(
            top: 4,
            left: 0,
            right: 0,
            child: Center(child: LevelUpToast(level: level)),
          ),
      ],
    );
  }
}

/// Annonce d'un nouveau niveau de blinds.
class LevelUpToast extends StatelessWidget {
  /// Crée l'annonce.
  const LevelUpToast({required this.level, super.key});

  /// Nouveau niveau.
  final LevelInfo level;

  @override
  Widget build(BuildContext context) {
    final text = Textes.levelUp(level.index + 1, formatBlinds(level.blinds));
    return Semantics(
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.gold,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8)],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.trending_up, size: 18, color: Colors.black),
              const SizedBox(width: 6),
              Text(
                text,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
