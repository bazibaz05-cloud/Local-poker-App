import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../../app/settings/table_design.dart';
import '../../../network/network.dart';
import '../bet_sizing.dart';
import '../effects/table_cues.dart';
import '../effects/table_plan.dart';
import '../gesture_watch.dart';
import '../table_screen.dart';
import '../table_ui.dart';
import 'design_model.dart';
import 'seat_says.dart';

/// Temps laissé pour choisir de montrer ses cartes.
const showCardsDelay = Duration(seconds: 5);

/// Tient l'état propre à l'écran d'un joueur, commun à tous les nouveaux
/// designs : regard sur ses cartes, réglage de la mise, choix de montrer
/// ses cartes, minuteurs, sons et vibrations.
class DesignHost extends StatefulWidget {
  /// Crée l'hôte du design.
  const DesignHost({
    required this.ui,
    required this.commands,
    required this.builder,
    this.choices = const DesignChoices(),
    this.haptics = false,
    this.reducedMotion = false,
    this.onSound,
    super.key,
  });

  /// État de la table.
  final TableUi ui;

  /// Commandes de la table.
  final TableCommands commands;

  /// Construit le design.
  final Widget Function(BuildContext context, DesignModel model) builder;

  /// Réglages des designs.
  final DesignChoices choices;

  /// Vibrations activées.
  final bool haptics;

  /// Animations réduites.
  final bool reducedMotion;

  /// Son à jouer (filtré par l'appelant).
  final void Function(SoundCue cue)? onSound;

  @override
  State<DesignHost> createState() => _DesignHostState();
}

class _DesignHostState extends State<DesignHost>
    with WidgetsBindingObserver
    implements DesignActions {
  final _clock = ValueNotifier<DesignClock>(const DesignClock());
  late final _cues = TableCues((cue) {
    if (mounted) widget.onSound?.call(cue);
  });
  late final Timer _tick;
  late SeatSays _says;
  bool _looking = false;
  bool _seen = false;
  bool _sizing = false;
  int _amount = 0;
  bool _keptHidden = false;

  /// Temps restant pour montrer mes cartes (ms), `null` hors du choix.
  int? _showMs;
  int? _requestId;
  int? _lastSecond;
  LevelInfo? _levelUp;
  Timer? _levelTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _says = SeatSays.fromSnapshot(widget.ui.table);
    _requestId = widget.ui.currentRequest?.requestId;
    _armShowChoice();
    _updateClock();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_showMs case final ms? when !widget.ui.table.paused) {
        _showMs = ms - 200;
      }
      _updateClock();
    });
  }

  @override
  void didUpdateWidget(DesignHost old) {
    super.didUpdateWidget(old);
    final before = old.ui.table;
    final after = widget.ui.table;
    if (after.handNumber != before.handNumber) {
      if (_looking) look(looking: false);
      _seen = false;
      _keptHidden = false;
      _showMs = null;
    }
    if (after.stateVersion != before.stateVersion) {
      _says = _says.after(before, after);
      final plan = planTable(before, after, widget.ui.config.chipSet);
      _cues.schedule(plan);
      if (plan.levelUp case final level?) {
        _levelUp = level;
        _levelTimer?.cancel();
        _levelTimer = Timer(const Duration(milliseconds: 3000), () {
          if (mounted) setState(() => _levelUp = null);
        });
      }
    }
    final request = widget.ui.currentRequest;
    if (request?.requestId != _requestId) {
      _requestId = request?.requestId;
      _sizing = false;
      if (request != null) {
        _amount = BetSizing(request.options).min;
        if (widget.haptics) unawaited(HapticFeedback.mediumImpact());
      }
    }
    _armShowChoice();
    _updateClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _looking) look(looking: false);
  }

  /// Lance le compte à rebours dès que le choix est possible ; il s'arrête
  /// juste avant la main suivante.
  void _armShowChoice() {
    if (!widget.ui.canShowCards || _showMs != null) return;
    final next = widget.ui.table.nextHandAt;
    final left = next == null
        ? showCardsDelay.inMilliseconds
        : widget.ui.remainingMs(next) - 300;
    _showMs = left.clamp(0, showCardsDelay.inMilliseconds);
  }

  ShowChoice get _choice {
    final ui = widget.ui;
    if (ui.table.phase != WirePhase.complete || ui.myCards == null) {
      return ShowChoice.none;
    }
    if (ui.me?.cards != null) return ShowChoice.shown;
    if (!ui.canShowCards) return ShowChoice.none;
    return _keptHidden ? ShowChoice.hidden : ShowChoice.asking;
  }

  void _updateClock() {
    final ui = widget.ui;
    final t = ui.table;
    final turn = t.phase == WirePhase.betting ? t.turn : null;
    int? seconds;
    var fraction = 0.0;
    if (turn != null) {
      final ms = t.paused ? turn.remainingMs : ui.remainingMs(turn.deadline);
      final total =
          (turn.usingTimeBank ? ui.config.timeBank : ui.config.actionTimeout)
              .inMilliseconds;
      seconds = (ms / 1000).ceil().clamp(0, 9999);
      fraction = total <= 0
          ? 0
          : ((ms / total).clamp(0.0, 1.0) * 20).ceil() / 20;
      if (turn.seat == ui.mySeat && !t.paused && seconds != _lastSecond) {
        _lastSecond = seconds;
        if (seconds >= 1 && seconds <= 5) _lastSeconds();
      }
    }
    int? show;
    if (_choice == ShowChoice.asking) {
      show = ((_showMs ?? 0) / 1000).ceil();
      if (show <= 0) {
        show = null;
        _keptHidden = true;
        // Appelé aussi pendant une mise à jour : on repasse par une image.
        scheduleMicrotask(() {
          if (mounted) setState(() {});
        });
      }
    }
    final level = t.level;
    final endsAt = level.endsAt;
    final levelMs = level.next == null || level.pendingIndex > level.index
        ? null
        : endsAt == null
        ? level.remainingMs
        : ui.remainingMs(endsAt);
    _clock.value = DesignClock(
      turnSeconds: seconds,
      turnFraction: fraction,
      bank: turn?.usingTimeBank ?? false,
      showSeconds: show,
      levelMs: levelMs == null ? null : (levelMs / 1000).ceil() * 1000,
    );
  }

  void _lastSeconds() {
    if (widget.haptics) unawaited(HapticFeedback.selectionClick());
    widget.onSound?.call(
      SoundCue(Sfx.timerAlert, SoundScope.player, seat: widget.ui.mySeat),
    );
  }

  @override
  void look({required bool looking}) {
    if (_looking == looking) return;
    if (looking && widget.ui.myCards == null) return;
    if (looking && widget.haptics) unawaited(HapticFeedback.selectionClick());
    _looking = looking;
    if (looking) _seen = true;
    widget.commands.look(looking: looking);
    // Peut être appelé par une mise à jour, qui redessine déjà.
    scheduleMicrotask(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void setSizing({required bool sizing}) {
    final request = widget.ui.currentRequest;
    if (request == null) return;
    setState(() {
      _sizing = sizing;
      _amount = BetSizing(request.options).min;
    });
  }

  @override
  void setAmount(num amount) {
    final request = widget.ui.currentRequest;
    if (request == null) return;
    setState(() => _amount = BetSizing(request.options).clamp(amount));
  }

  @override
  void act(PlayerAction action) {
    if (widget.haptics) unawaited(HapticFeedback.mediumImpact());
    _sizing = false;
    widget.commands.act(action);
  }

  @override
  void showCards() {
    widget.commands.showHand(widget.ui.table.handNumber);
    setState(() => _keptHidden = true);
  }

  @override
  void keepHidden() => setState(() => _keptHidden = true);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_looking) widget.commands.look(looking: false);
    _tick.cancel();
    _levelTimer?.cancel();
    _cues.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureWatch(
    gestures: widget.ui.gestures,
    builder: (context, gestures) => widget.builder(
      context,
      DesignModel(
        gestures: gestures,
        ui: widget.ui,
        choices: widget.choices,
        says: _says,
        actions: this,
        commands: widget.commands,
        clock: _clock,
        looking: _looking,
        seen: _seen,
        sizing: _sizing,
        amount: _amount,
        showChoice: _choice,
        levelUp: _levelUp,
        reducedMotion: widget.reducedMotion,
      ),
    ),
  );
}
