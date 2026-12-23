import 'dart:async';

import 'table_plan.dart';

/// Joue les sons d'un plan d'effets, chacun à son moment. Partagé par la
/// table animée et par les autres designs.
final class TableCues {
  /// Crée le lecteur.
  TableCues(this._play);

  final void Function(SoundCue cue) _play;
  final _timers = <Timer>{};

  /// Programme tous les sons de [plan].
  void schedule(TablePlan plan) => plan.sounds.forEach(_schedule);

  void _schedule(SoundCue cue) {
    if (cue.delayMs <= 0) {
      _play(cue);
      return;
    }
    late final Timer timer;
    timer = Timer(Duration(milliseconds: cue.delayMs), () {
      _timers.remove(timer);
      _play(cue);
    });
    _timers.add(timer);
  }

  /// Annule les sons en attente.
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }
}
