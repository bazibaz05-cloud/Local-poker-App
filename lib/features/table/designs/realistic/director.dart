import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../../../../network/network.dart';
import '../design_model.dart';
import '../help/combos.dart';
import '../seat_says.dart';
import 'pixel_props.dart';
import 'scene_state.dart';

/// Mouvement en cours ou à venir.
final class _Act {
  _Act(this.start, this.length, {this.begin, this.step, this.done});

  final double start;
  final double length;
  final void Function()? begin;
  final void Function(double q)? step;
  final void Function()? done;
  bool started = false;

  double get end => start + length;
}

/// Transforme les états reçus de l'hôte en mouvements : jetons qui glissent,
/// cartes distribuées, joueurs qui se couchent, gagnant payé, éliminé
/// emporté. Quand plus rien ne bouge, la scène montre exactement le dernier
/// état reçu.
final class SceneDirector {
  /// Prépare la scène de [model].
  SceneDirector(DesignModel model, this.props)
    : _model = model,
      order = seatOrder(model),
      state = SceneState(seatOrder(model).length) {
    state.startingStack = model.ui.config.startingStack;
    _sync();
  }

  /// Sièges par place : le mien (ou -1 pour un spectateur), puis les autres.
  static List<int> seatOrder(DesignModel model) => [
    model.ui.mySeat ?? -1,
    for (final s in model.opponents) s.seat,
  ];

  /// Sièges par place.
  final List<int> order;

  /// Cartes et jetons.
  Props props;

  /// Scène à dessiner.
  final SceneState state;

  /// Je gagne un pot.
  void Function()? onWin;

  /// Une créature arrive pour une place.
  void Function(int place, Creature creature, double seconds)? onAbduction;

  DesignModel _model;
  double _now = 0;
  final List<_Act> _acts = [];
  final List<_Act> _abductions = [];
  final Set<int> _leaving = {};
  final Map<int, Creature> _relics = {};

  /// Durée voulue d'un enlèvement, et durée minimale.
  static const abductionLength = 7.4;
  static const _shortest = 2.6;

  /// Une animation est en cours.
  bool get busy => _acts.isNotEmpty || _abductions.isNotEmpty;

  /// Une créature emporte quelqu'un.
  bool get abducting => _abductions.isNotEmpty;

  int _place(int? seat) => seat == null ? -1 : order.indexOf(seat);

  String _chips(int amount) => plainText(_model.chips(amount));

  String _name(int place) => plainText(state.poses[place].name).toUpperCase();

  /// Texte que la police de la scène sait écrire.
  static String plainText(String s) =>
      s.replaceAll('\u202F', ' ').replaceAll('\u00A0', ' ');

  /// Nouvel état de la table ou de l'écran.
  void update(DesignModel next, double now) {
    final before = _model.table;
    final after = next.table;
    _model = next;
    _now = now;
    if (after.stateVersion == before.stateVersion) {
      if (!busy) _sync();
      return;
    }
    final follows = after.stateVersion == before.stateVersion + 1;
    final events = after.events;
    if (!follows || after.gameNumber != before.gameNumber) {
      _acts.clear();
      _abductions.clear();
      _leaving.clear();
      state.abduction = null;
      if (after.gameNumber != before.gameNumber) _relics.clear();
      _sync();
      return;
    }
    if (events.any((e) => _playing.contains(e.type))) {
      _finish(_acts);
      if (events.any((e) => e.type == TableEventType.handStart)) {
        _finish(_abductions);
        state.abduction = null;
        _leaving.clear();
      }
    }
    _schedule(events);
    if (!busy) _sync();
  }

  static const _playing = {
    TableEventType.handStart,
    TableEventType.blinds,
    TableEventType.fold,
    TableEventType.check,
    TableEventType.call,
    TableEventType.bet,
    TableEventType.raise,
    TableEventType.board,
    TableEventType.award,
  };

  void _finish(List<_Act> acts) {
    // Un acte terminé peut en lancer un autre (mises ramassées).
    while (acts.isNotEmpty) {
      final all = [...acts]..sort((a, b) => a.end.compareTo(b.end));
      acts.clear();
      for (final a in all) {
        if (!a.started) a.begin?.call();
        a.step?.call(1);
        a.done?.call();
      }
    }
    state.flying.clear();
    state.dealt.clear();
  }

  /// Pose l'état réel, sans mouvement.
  void _sync() {
    final t = _model.table;
    final s = state;
    var bets = 0;
    for (final (i, seatNumber) in order.indexed) {
      final pose = s.poses[i];
      final seat = _model.ui.seat(seatNumber);
      pose.style = i == 0
          ? _model.ui.styleOf(seatNumber) ?? const PlayerStyle()
          : _model.ui.personOf(seatNumber);
      if (seat == null) {
        pose
          ..gone = i > 0
          ..hole = 0
          ..stack = 0
          ..bet = 0;
        continue;
      }
      bets += seat.bet;
      final folded = seat.status == SeatStatus.folded;
      final out = seat.status == SeatStatus.eliminated;
      final cards = seat.cards ?? (i == 0 ? _model.ui.myCards : null);
      pose
        ..name = seat.pseudo
        ..stack = seat.stack
        ..bet = seat.bet
        // Couché, je garde mes cartes en main pour les revoir.
        ..hole = !out && (folded ? i == 0 && cards != null : seat.hasCards)
            ? 2
            : 0
        ..cards = cards ?? const []
        ..show = seat.cards != null && !out ? 1 : null
        ..fold = folded && i > 0 ? 1 : 0
        ..kept = folded && i == 0
        ..arm = 0
        ..tap = 0
        ..gone = out && !_leaving.contains(i)
        ..relic = out ? _relics[i] ??= creatureOf(i) : null
        ..away = seat.absent || !seat.connected;
    }
    s
      ..seated = _model.me != null && _model.me!.status != SeatStatus.eliminated
      ..pot = _model.ended ? 0 : max(0, t.potTotal - bets)
      ..board.clear()
      ..board.addAll([for (final c in t.board) BoardCard(c, 1)]);
    _marks();
    if (!_model.ended) s.winning = const {};
  }

  void _marks() {
    final t = _model.table;
    state
      ..dealer = _place(t.buttonSeat)
      ..small = _place(t.smallBlindSeat)
      ..big = _place(t.bigBlindSeat);
  }

  /// Créature qui emporte la place [place] pendant cette partie.
  Creature creatureOf(int place) =>
      Creature.values[(order[place] * 2 + _model.table.gameNumber) %
          Creature.values.length];

  void _say(int place, String text, {double at = 0, bool hot = false}) {
    if (place < 0) return;
    _acts.add(
      _Act(
        _now + at,
        0,
        done: () {
          state.bubbles
            ..removeWhere((b) => b.seat == place)
            ..add((
              seat: place,
              text: plainText(text).toUpperCase(),
              from: _now,
              length: 1.8,
              hot: hot,
            ));
        },
      ),
    );
  }

  /// Fait parler un adversaire tout de suite (jeux avec le décor).
  void chat(int place, String text) => _say(place, text);

  /// Annonce au centre.
  void announce(
    String text, {
    double at = 0,
    bool hot = false,
    double? length,
  }) {
    _acts.add(
      _Act(
        _now + at,
        0,
        done: () => state.banner = (
          text: plainText(text).toUpperCase(),
          from: _now,
          length: length ?? 2.4,
          hot: hot,
        ),
      ),
    );
  }

  /// Fait glisser [amount] de [from] à [to], à partir de [at].
  double _slide(
    int amount,
    (ChipPlace, int) from,
    (ChipPlace, int) to, {
    required double at,
    void Function()? begin,
    void Function()? done,
    double lift = 14,
    double length = 0.4,
  }) {
    final values = props.chips(amount, most: 7);
    final n = values.length;
    final total = length + (n - 1) * 0.045;
    _acts.add(
      _Act(
        _now + at,
        total,
        begin: begin,
        step: (q) {
          final e = q * total;
          for (final (i, v) in values.indexed) {
            final t = (e - i * 0.045) / length;
            if (t <= 0 || q >= 1) continue;
            state.flying.add((
              value: v,
              from: from,
              fromIndex: i,
              fromCount: n,
              to: to,
              toIndex: i,
              toCount: n,
              t: min(1, t),
              lift: lift,
            ));
          }
        },
        done: done,
      ),
    );
    return total;
  }

  static int _int(Object? v) => v is int ? v : 0;

  void _schedule(List<TableEvent> events) {
    final s = state;
    final calm = _model.reducedMotion;
    var t = 0.0;
    final won = <int, int>{};
    final eliminated = <int>[];
    var showdown = false;
    for (final e in events) {
      final p = _place(e.seat);
      switch (e.type) {
        case TableEventType.handStart:
          for (final (i, pose) in s.poses.indexed) {
            final seat = _model.ui.seat(order[i]);
            pose
              ..bet = 0
              ..hole = 0
              ..fold = 0
              ..kept = false
              ..show = null
              ..cards = i == 0 ? _model.ui.myCards ?? const [] : const []
              ..sad = false
              ..stack = seat == null ? 0 : seat.stack + seat.bet
              ..away = seat != null && (seat.absent || !seat.connected);
          }
          s
            ..pot = 0
            ..board.clear()
            ..winning = const {}
            ..banner = null
            ..bubbles.clear();
          _marks();
        case TableEventType.blinds when p >= 0:
          _bet(p, _int(e.data['amount']), at: t);
          t += 0.2;
        case TableEventType.deal:
          final seats = e.data['seats'];
          final places = [
            if (seats is List)
              for (final seat in seats)
                if (seat is int && _place(seat) >= 0) _place(seat),
          ];
          for (var k = 0; k < 2; k++) {
            for (final i in places) {
              _acts.add(
                _Act(
                  _now + t,
                  0.32,
                  step: (q) {
                    if (q < 1) s.dealt.add((seat: i, index: k, t: q));
                  },
                  done: () => s.poses[i].hole = k + 1,
                ),
              );
              t += 0.075;
            }
          }
          t += 0.3;
        case TableEventType.fold when p >= 0:
          _say(p, SayKind.fold.label, at: t);
          if (p == 0) {
            _acts.add(_Act(_now + t, 0, done: () => s.poses[0].kept = true));
            break;
          }
          _acts.add(
            _Act(
              _now + t,
              0.6,
              step: (q) => s.poses[p].fold = q,
              done: () => s.poses[p].hole = 0,
            ),
          );
        case TableEventType.check when p >= 0:
          _say(p, SayKind.check.label, at: t);
          _acts.add(
            _Act(
              _now + t,
              0.7,
              step: (q) => s.poses[p].tap = q < 1 ? 1 - q : 0,
            ),
          );
          t += 0.35;
        case TableEventType.call || TableEventType.bet || TableEventType.raise
            when p >= 0:
          final kind = switch (e.type) {
            TableEventType.call => SayKind.call,
            TableEventType.bet => SayKind.bet,
            _ => SayKind.raise,
          };
          final allIn = e.data['allIn'] == true;
          _say(
            p,
            Say(kind, amount: _int(e.data['to']), allIn: allIn).text(_chips),
            at: t,
            hot: allIn,
          );
          _acts.add(
            _Act(_now + t, 0.7, step: (q) => s.poses[p].arm = sin(q * pi)),
          );
          t += 0.15 + _bet(p, _int(e.data['added']), at: t + 0.15);
          if (allIn) {
            _acts.add(
              _Act(_now + t, 0.4, step: (q) => s.shake = q < 1 ? 1 - q : 0),
            );
          }
        case TableEventType.uncalled when p >= 0:
          final amount = _int(e.data['amount']);
          t += _slide(
            amount,
            (ChipPlace.bet, p),
            (ChipPlace.stack, p),
            at: t,
            begin: () => s.poses[p].bet = max(0, s.poses[p].bet - amount),
            done: () => s.poses[p].stack += amount,
          );
        case TableEventType.collect:
          // Tout le monde a checké : rien à ramasser, rien à attendre.
          if (e.data['amount'] == 0) continue;
          t += 0.1;
          for (var i = 0; i < order.length; i++) {
            // La mise réelle est lue au départ : elle dépend des actes
            // précédents.
            _acts.add(
              _Act(
                _now + t,
                0,
                done: () {
                  final bet = s.poses[i].bet;
                  if (bet <= 0) return;
                  _slide(
                    bet,
                    (ChipPlace.bet, i),
                    (ChipPlace.pot, 0),
                    at: 0,
                    begin: () => s.poses[i].bet = 0,
                    done: () => s.pot += bet,
                    lift: 6,
                  );
                },
              ),
            );
          }
          t += 0.75;
        case TableEventType.reveal || TableEventType.show:
          final hands = e.data['hands'];
          final shown = e.type == TableEventType.show
              ? [p]
              : [
                  if (hands is List)
                    for (final h in hands)
                      if (h is Map) _place(_int(h['seat'])),
                ];
          for (final i in shown) {
            if (i < 0 || s.poses[i].show != null) continue;
            final cards = _model.ui.seat(order[i])?.cards;
            if (cards == null) continue;
            _acts.add(
              _Act(
                _now + t,
                0.8,
                begin: () => s.poses[i].cards = cards,
                step: (q) => s.poses[i].show = q,
              ),
            );
            t += 0.3;
          }
          t += 0.5;
        case TableEventType.board:
          final cards = _model.table.board;
          for (var i = s.board.length; i < cards.length; i++) {
            final card = BoardCard(cards[i], 0);
            _acts.add(
              _Act(
                _now + t,
                0.7,
                begin: () => s.board.add(card),
                step: (q) => card.t = q,
              ),
            );
            t += 0.2;
          }
          t += 0.6;
        case TableEventType.showdown:
          showdown = true;
          t += 0.3;
        case TableEventType.award:
          final shares = e.data['shares'];
          if (shares is! List) break;
          for (final share in shares) {
            if (share is! Map) continue;
            final i = _place(_int(share['seat']));
            final amount = _int(share['amount']);
            if (i < 0 || amount <= 0) continue;
            won[i] = (won[i] ?? 0) + amount;
          }
        case TableEventType.eliminated when p >= 0:
          eliminated.add(p);
        case TableEventType.levelUp:
          final sb = _chips(_int(e.data['sb']));
          final bb = _chips(_int(e.data['bb']));
          announce('Bougie éteinte : $sb-$bb', length: 2.6);
        default:
          break;
      }
    }
    if (won.isNotEmpty) t = _award(won, t, showdown: showdown);
    if (eliminated.isNotEmpty) _abduct(eliminated, t, calm: calm);
    if (calm) _finish(_acts);
  }

  double _bet(int p, int amount, {required double at}) {
    if (amount <= 0) return 0;
    final pose = state.poses[p];
    return _slide(
      amount,
      (p == 0 && state.selected > 0 ? ChipPlace.held : ChipPlace.stack, p),
      (ChipPlace.bet, p),
      at: at,
      begin: () => pose.stack = max(0, pose.stack - amount),
      done: () => pose.bet += amount,
    );
  }

  /// Le pot part vers les gagnants.
  double _award(Map<int, int> won, double at, {required bool showdown}) {
    final s = state;
    var t = at;
    final board = _model.table.board;
    _acts.add(
      _Act(
        _now + t,
        0,
        done: () {
          final winning = <Card>{};
          for (final i in won.keys) {
            final cards = _model.ui.seat(order[i])?.cards;
            if (showdown && cards != null && board.length == 5) {
              winning.addAll(MyCombo.of(cards, board).used);
            }
          }
          s.winning = winning;
          for (final (i, pose) in s.poses.indexed) {
            pose.sad = !won.containsKey(i) && pose.hole > 0;
          }
        },
      ),
    );
    if (won.length > 1) {
      announce('Pot partagé', at: t, hot: true);
    } else {
      final MapEntry(key: i, value: amount) = won.entries.first;
      announce(
        i == 0 && order[0] >= 0
            ? 'Vous gagnez ${_chips(amount)} !'
            : '${_name(i)} gagne ${_chips(amount)}',
        at: t,
        hot: i == 0,
      );
    }
    t += 0.45;
    for (final MapEntry(key: i, value: amount) in won.entries) {
      final cards = _model.ui.seat(order[i])?.cards;
      if (showdown && cards != null && board.length == 5) {
        _say(i, MyCombo.of(cards, board).name, at: t, hot: true);
      }
      _slide(
        amount,
        (ChipPlace.pot, 0),
        (ChipPlace.stack, i),
        at: t,
        begin: () {
          s.pot = max(0, s.pot - amount);
          if (i == 0) onWin?.call();
        },
        done: () => s.poses[i].stack += amount,
        lift: 26,
        length: 0.6,
      );
    }
    return t + 1;
  }

  /// Une créature emporte chaque éliminé, avant la main suivante.
  void _abduct(List<int> places, double at, {required bool calm}) {
    for (final i in places) {
      _relics[i] = creatureOf(i);
      state.poses[i].relic = _relics[i];
    }
    if (calm) return;
    final next = _model.table.nextHandAt;
    final left = next == null
        ? double.infinity
        : _model.ui.remainingMs(next) / 1000 - at - 0.3;
    // S'il n'y a pas le temps pour tous, les autres chaises se vident sans
    // créature ; je passe en premier.
    final fit = left.isFinite ? max(0, left / _shortest).floor() : 7;
    final shown = [...places]..sort();
    if (shown.length > fit) shown.length = fit;
    final length = min(abductionLength, left / max(1, shown.length));
    for (final (n, i) in shown.indexed) {
      final creature = _relics[i]!;
      _leaving.add(i);
      _abductions.add(
        _Act(
          _now + at + n * length,
          length,
          begin: () {
            state.poses[i]
              ..show = null
              ..hole = 0
              ..peek = 0;
            onAbduction?.call(i, creature, length);
          },
          step: (q) => state.abduction = (seat: i, creature: creature, t: q),
          done: () {
            state.abduction = null;
            _leaving.remove(i);
            state.poses[i].gone = true;
          },
        ),
      );
    }
  }

  /// Avance la scène jusqu'à [now], [dt] secondes après l'image précédente.
  void advance(double now, double dt, DesignClock clock) {
    _now = now;
    final s = state;
    s.flying.clear();
    s.dealt.clear();
    var moving = busy;
    for (final list in [_acts, _abductions]) {
      // Copie : un acte peut en ajouter d'autres.
      for (final a in [...list]) {
        if (now < a.start) continue;
        if (!a.started) {
          a.started = true;
          a.begin?.call();
        }
        final q = a.length <= 0
            ? 1.0
            : ((now - a.start) / a.length).clamp(0.0, 1.0);
        a.step?.call(q);
        if (q >= 1) {
          list.remove(a);
          a.done?.call();
        }
      }
    }
    if (_acts.isEmpty && _abductions.isEmpty) {
      if (moving) _sync();
      moving = false;
    }
    _follow(dt, clock);
  }

  /// Rapproche [value] de [target], ou l'atteint d'un coup en mode calme.
  double _toward(double value, double target, double k) {
    if (_model.reducedMotion || (target - value).abs() < 0.01) return target;
    return value + (target - value) * min(1, k);
  }

  void _follow(double dt, DesignClock clock) {
    final s = state;
    final m = _model;
    for (final (i, seat) in order.indexed) {
      final pose = s.poses[i];
      final looks = m.isLooking(seat) && pose.hole > 1 && pose.show == null;
      pose.peek = _toward(pose.peek, looks ? 1 : 0, dt * 9);
      if (i == 0 && pose.cards.isEmpty) {
        pose.cards = m.ui.myCards ?? const [];
      }
    }
    s
      ..hold = _toward(s.hold, m.looking && !m.myCardsShown ? 1 : 0, dt * 14)
      ..glow = _toward(s.glow, s.winning.isEmpty ? 0 : 1, dt * 5)
      ..selected = m.sizing && m.request != null
          ? max(0, m.amount - (m.me?.bet ?? 0))
          : 0
      ..grab = _toward(s.grab, s.selected > 0 ? 1 : 0, dt * 9)
      ..turn = m.table.phase == WirePhase.betting
          ? _place(m.table.turn?.seat)
          : -1
      ..turnLeft = clock.turnFraction
      ..showTimer = m.showChoice == ShowChoice.asking
          ? (clock.showSeconds ?? 0) / 5
          : 0;
    final level = m.table.level;
    final total = m.ui.config.levelDuration?.inMilliseconds ?? 0;
    final left = clock.levelMs;
    s
      ..burn =
          level.index +
          (total <= 0 || left == null ? 0 : (1 - left / total).clamp(0, 0.99))
      ..levelLeft = left == null ? '' : _minutes(left);
    s.bubbles.removeWhere((b) => _now > b.from + b.length);
    if (s.banner case final b? when _now > b.from + b.length) s.banner = null;
  }

  static String _minutes(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60} min ${'${seconds % 60}'.padLeft(2, '0')}';
  }
}
