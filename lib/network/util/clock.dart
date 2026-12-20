import 'dart:async';

/// Tâche programmée, que l'on peut annuler.
abstract interface class ScheduledTask {
  /// Annule la tâche (sans effet si elle a déjà eu lieu).
  void cancel();
}

/// Horloge injectable : temps monotone en millisecondes et minuteurs.
///
/// L'hôte et le client n'utilisent jamais `DateTime.now()` ni `Timer`
/// directement : les tests passent une [ManualClock] et deviennent
/// déterministes et instantanés.
abstract interface class Clock {
  /// Temps monotone en millisecondes (origine arbitraire, propre à l'appareil).
  int nowMs();

  /// Appelle [callback] après [delay].
  ScheduledTask schedule(Duration delay, void Function() callback);

  /// Appelle [callback] toutes les [period].
  ScheduledTask every(Duration period, void Function() callback);
}

/// Horloge réelle : chronomètre monotone et `Timer` de `dart:async`.
final class SystemClock implements Clock {
  /// Crée une horloge réelle dont l'origine est l'instant de création.
  SystemClock() : _watch = Stopwatch()..start();

  final Stopwatch _watch;

  @override
  int nowMs() => _watch.elapsedMilliseconds;

  @override
  ScheduledTask schedule(Duration delay, void Function() callback) =>
      _TimerTask(Timer(delay, callback));

  @override
  ScheduledTask every(Duration period, void Function() callback) =>
      _TimerTask(Timer.periodic(period, (_) => callback()));
}

final class _TimerTask implements ScheduledTask {
  _TimerTask(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}

/// Horloge manuelle pour les tests : le temps n'avance que par [advance].
final class ManualClock implements Clock {
  /// Crée une horloge qui démarre à [startMs].
  ManualClock({int startMs = 0}) : _now = startMs;

  int _now;
  int _nextId = 0;
  final List<_ManualTask> _tasks = [];

  @override
  int nowMs() => _now;

  /// Nombre de tâches en attente.
  int get pendingTasks => _tasks.length;

  @override
  ScheduledTask schedule(Duration delay, void Function() callback) {
    final task = _ManualTask(
      this,
      _nextId++,
      _now + _nonNegative(delay),
      callback,
      null,
    );
    _tasks.add(task);
    return task;
  }

  @override
  ScheduledTask every(Duration period, void Function() callback) {
    final ms = _nonNegative(period);
    if (ms == 0) throw ArgumentError.value(period, 'period', 'doit être > 0');
    final task = _ManualTask(this, _nextId++, _now + ms, callback, ms);
    _tasks.add(task);
    return task;
  }

  /// Avance le temps de [duration] en exécutant, dans l'ordre, toutes les
  /// tâches arrivées à échéance (y compris celles programmées entre-temps).
  void advance(Duration duration) {
    final target = _now + _nonNegative(duration);
    while (true) {
      final due = _nextDue(target);
      if (due == null) break;
      _now = due.dueAt;
      if (due.period case final period?) {
        due.dueAt += period;
      } else {
        _tasks.remove(due);
      }
      due.callback();
    }
    _now = target;
  }

  /// Avance jusqu'à la prochaine tâche et l'exécute. Renvoie faux s'il n'y
  /// en a aucune.
  bool runNext() {
    if (_tasks.isEmpty) return false;
    final next = _tasks.reduce(
      (a, b) =>
          a.dueAt < b.dueAt || (a.dueAt == b.dueAt && a.id < b.id) ? a : b,
    );
    advance(Duration(milliseconds: next.dueAt - _now));
    return true;
  }

  _ManualTask? _nextDue(int target) {
    _ManualTask? best;
    for (final t in _tasks) {
      if (t.dueAt > target) continue;
      if (best == null ||
          t.dueAt < best.dueAt ||
          (t.dueAt == best.dueAt && t.id < best.id)) {
        best = t;
      }
    }
    return best;
  }

  static int _nonNegative(Duration d) =>
      d.inMilliseconds < 0 ? 0 : d.inMilliseconds;
}

final class _ManualTask implements ScheduledTask {
  _ManualTask(this._clock, this.id, this.dueAt, this.callback, this.period);

  final ManualClock _clock;
  final int id;
  int dueAt;
  final void Function() callback;
  final int? period;

  @override
  void cancel() => _clock._tasks.remove(this);
}
