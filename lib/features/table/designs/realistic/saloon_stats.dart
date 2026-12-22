import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../../../network/network.dart';
import '../../table_ui.dart';
import '../help/combos.dart';
import 'scene_state.dart';

/// Compteurs du tableau noir.
enum Tally {
  /// Mains distribuées.
  hands,

  /// Pots gagnés.
  won,

  /// Abattages.
  showdowns,

  /// Abattages gagnés.
  showdownsWon,

  /// Mains passées.
  folded,

  /// Mises volontaires avant le flop.
  played,

  /// Mises et relances.
  raises,

  /// Décisions.
  decisions,

  /// Tapis.
  allIns,

  /// Pots gagnés après une relance, sans montrer.
  bluffs,

  /// Joueurs éliminés.
  knockouts,

  /// Whiskys.
  whisky,

  /// Bouffées de cigare.
  puffs,

  /// Secondes de jeu.
  seconds,

  /// Jetons gagnés ou perdus.
  net,
}

int _count(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

/// Chiffres d'une partie, ou de plusieurs.
final class StatSheet {
  /// Crée une feuille.
  StatSheet();

  /// Lit une feuille enregistrée ; ce qui est illisible vaut zéro.
  factory StatSheet.fromJson(Object? json) {
    final s = StatSheet();
    if (json is! Map) return s;
    for (final t in Tally.values) {
      final v = _count(json[t.name]);
      s[t] = t == Tally.net ? v : max(0, v);
    }
    s.biggestPot = max(0, _count(json['pot']));
    final best = json['best'];
    if (best is List && best.length >= 5 && best.length <= 7) {
      try {
        s.best = [for (final c in best) Card.parse('$c')];
      } on FormatException {
        s.best = const [];
      }
    }
    final combos = json['combos'];
    if (combos is List) {
      for (var i = 0; i < min(combos.length, s.combos.length); i++) {
        s.combos[i] = max(0, _count(combos[i]));
      }
    }
    final history = json['history'];
    if (history is List) {
      s.history.addAll(history.map(_count).take(maxHistory));
    }
    return s;
  }

  /// Nombre de mains gardées dans la courbe.
  static const maxHistory = 400;

  final List<int> _values = List.filled(Tally.values.length, 0);

  /// Plus gros pot gagné.
  int biggestPot = 0;

  /// Cartes de ma meilleure main.
  List<Card> best = const [];

  /// Nombre d'abattages par combinaison.
  final List<int> combos = List.filled(HandCategory.values.length, 0);

  /// Mon tapis après chaque main.
  final List<int> history = [];

  /// Valeur d'un compteur.
  int operator [](Tally t) => _values[t.index];

  /// Change un compteur.
  void operator []=(Tally t, int value) => _values[t.index] = value;

  /// Garde [cards] si c'est la meilleure main.
  void offerBest(List<Card> cards) {
    if (cards.length < 5) return;
    if (best.isEmpty ||
        HandEvaluator.evaluate(cards).compareTo(HandEvaluator.evaluate(best)) >
            0) {
      best = cards;
    }
  }

  /// Somme de deux feuilles (sans la courbe).
  StatSheet operator +(StatSheet other) {
    final s = StatSheet();
    for (final t in Tally.values) {
      s[t] = this[t] + other[t];
    }
    s.biggestPot = max(biggestPot, other.biggestPot);
    s
      ..offerBest(best)
      ..offerBest(other.best);
    for (var i = 0; i < combos.length; i++) {
      s.combos[i] = combos[i] + other.combos[i];
    }
    return s;
  }

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    for (final t in Tally.values) t.name: this[t],
    'pot': biggestPot,
    'best': [for (final c in best) c.code],
    'combos': combos,
    'history': history,
  };
}

/// Une partie terminée : ma place (0 : abandon), sur combien, mains, date.
typedef PastGame = ({int place, int players, int hands, int at});

/// Statistiques du tableau noir : partie en cours et toutes mes parties.
/// Elles restent sur ce téléphone.
final class SaloonStats extends ChangeNotifier {
  /// Crée des statistiques, éventuellement à partir d'un enregistrement.
  SaloonStats([Map<String, Object?>? json]) {
    if (json != null) _read(json);
  }

  /// Partie en cours.
  StatSheet current = StatSheet();

  /// Parties terminées.
  StatSheet past = StatSheet();

  /// Dernières parties, la plus récente en premier.
  final List<PastGame> games = [];

  /// Nombre de parties terminées, victoires, parties classées, somme des
  /// places.
  int finished = 0;

  /// Victoires.
  int wins = 0;

  /// Parties jouées jusqu'au bout.
  int ranked = 0;

  /// Somme des places de ces parties.
  int placeSum = 0;

  /// Bilan de jetons, partie après partie.
  final List<int> balance = [0];

  /// Créatures qui m'ont emporté.
  final Map<Creature, int> takenBy = {};

  // Main en cours.
  int? _handStart;
  bool _raised = false;
  bool _played = false;
  bool _folded = false;
  bool _allIn = false;
  int _decisions = 0;
  int _raises = 0;
  int _wonNow = 0;
  bool _closed = false;

  void _read(Map<String, Object?> json) {
    current = StatSheet.fromJson(json['current']);
    past = StatSheet.fromJson(json['past']);
    finished = max(0, _count(json['finished']));
    wins = max(0, _count(json['wins']));
    ranked = max(0, _count(json['ranked']));
    placeSum = max(0, _count(json['placeSum']));
    if (json['balance'] case final List<Object?> list when list.isNotEmpty) {
      balance
        ..clear()
        ..addAll(list.map(_count).take(120));
    }
    if (json['games'] case final List<Object?> list) {
      for (final g in list.take(8)) {
        if (g is! Map) continue;
        games.add((
          place: max(0, _count(g['place'])),
          players: max(0, _count(g['players'])),
          hands: max(0, _count(g['hands'])),
          at: max(0, _count(g['at'])),
        ));
      }
    }
    if (json['takenBy'] case final Map<Object?, Object?> map) {
      for (final c in Creature.values) {
        final n = _count(map[c.name]);
        if (n > 0) takenBy[c] = n;
      }
    }
  }

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    'current': current.toJson(),
    'past': past.toJson(),
    'finished': finished,
    'wins': wins,
    'ranked': ranked,
    'placeSum': placeSum,
    'balance': balance,
    'games': [
      for (final g in games)
        {'place': g.place, 'players': g.players, 'hands': g.hands, 'at': g.at},
    ],
    'takenBy': {
      for (final MapEntry(:key, :value) in takenBy.entries) key.name: value,
    },
  };

  /// Toutes mes parties, celle en cours comprise.
  StatSheet get all => past + current;

  /// Ajoute 1 à un compteur de la partie en cours.
  void add(Tally t, [int n = 1]) {
    current[t] += n;
    if (t != Tally.seconds) notifyListeners();
  }

  /// Une créature m'a emporté.
  void takenAway(Creature c) => takenBy[c] = (takenBy[c] ?? 0) + 1;

  /// Efface tout.
  void clear() {
    current = StatSheet();
    past = StatSheet();
    games.clear();
    finished = wins = ranked = placeSum = 0;
    balance
      ..clear()
      ..add(0);
    takenBy.clear();
    notifyListeners();
  }

  /// Suit le passage de [before] à [after]. Renvoie vrai si une main ou une
  /// partie vient de finir : il faut enregistrer.
  bool update(TableUi before, TableUi after) {
    final t = after.table;
    final seat = after.mySeat;
    if (seat == null || t.stateVersion == before.table.stateVersion) {
      return false;
    }
    if (t.gameNumber != before.table.gameNumber) _closeGame(0, 0);
    if (t.stateVersion != before.table.stateVersion + 1) {
      // Des événements manquent : cette main ne compte pas.
      _handStart = null;
    }
    final me = after.me;
    var changed = false;
    var knocked = 0;
    for (final e in t.events) {
      final mine = e.seat == seat;
      switch (e.type) {
        case TableEventType.handStart:
          final playing = me != null && me.status != SeatStatus.eliminated;
          if (_closed) {
            _closed = false;
            current = StatSheet();
          }
          final sameGame = before.table.gameNumber == t.gameNumber;
          _handStart = playing
              ? (sameGame ? before.me?.stack : null) ?? me.stack + me.bet
              : null;
          _raised = _played = _folded = _allIn = false;
          _decisions = _raises = _wonNow = 0;
        case TableEventType.fold when mine:
          _decisions++;
          _folded = true;
        case TableEventType.check when mine:
          _decisions++;
        case TableEventType.call || TableEventType.bet || TableEventType.raise
            when mine:
          _decisions++;
          if (before.table.board.isEmpty) _played = true;
          if (e.type != TableEventType.call) {
            _raises++;
            _raised = true;
          }
          if (e.data['allIn'] == true) _allIn = true;
        case TableEventType.award:
          final shares = e.data['shares'];
          for (final s in shares is List ? shares : const <Object?>[]) {
            if (s is Map && s['seat'] == seat) _wonNow += _count(s['amount']);
          }
        case TableEventType.eliminated:
          if (!mine) knocked++;
        case TableEventType.handEnd:
          changed = _closeHand(after, e.data['showdown'] == true) || changed;
        default:
          break;
      }
    }
    if (changed && _wonNow > 0) current[Tally.knockouts] += knocked;
    for (final e in t.events) {
      if (e.type == TableEventType.eliminated && e.seat == seat) {
        _closeGame(_count(e.data['place']), t.seats.length);
        changed = true;
      }
      if (e.type == TableEventType.gameOver && !_closed) {
        _closeGame(1, t.seats.length);
        changed = true;
      }
    }
    if (changed) notifyListeners();
    return changed;
  }

  bool _closeHand(TableUi ui, bool showdown) {
    final start = _handStart;
    final me = ui.me;
    if (start == null || me == null) return false;
    _handStart = null;
    final c = current;
    if (c.history.isEmpty) c.history.add(start);
    c.history.add(me.stack);
    if (c.history.length > StatSheet.maxHistory) c.history.removeAt(0);
    c[Tally.hands]++;
    c[Tally.net] += me.stack - start;
    c[Tally.decisions] += _decisions;
    c[Tally.raises] += _raises;
    if (_played) c[Tally.played]++;
    if (_folded) c[Tally.folded]++;
    if (_allIn) c[Tally.allIns]++;
    final seen = showdown && !_folded;
    if (seen) c[Tally.showdowns]++;
    if (_wonNow > 0) {
      c[Tally.won]++;
      c.biggestPot = max(c.biggestPot, _wonNow);
      if (seen) {
        c[Tally.showdownsWon]++;
      } else if (_raised && ui.table.board.isNotEmpty) {
        c[Tally.bluffs]++;
      }
    }
    final cards = ui.myCards;
    if (cards != null && !_folded && ui.table.board.length >= 3) {
      if (seen && ui.table.board.length == 5) {
        final combo = MyCombo.of(cards, ui.table.board);
        c.combos[combo.rank.category.index]++;
      }
      c.offerBest([...cards, ...ui.table.board]);
    }
    return true;
  }

  /// Range la partie en cours ; [place] vaut 0 si elle n'est pas finie.
  void _closeGame(int place, int players) {
    if (_closed) return;
    final hands = current[Tally.hands];
    _closed = true;
    if (hands == 0) return;
    past = past + current;
    balance.add(past[Tally.net]);
    if (balance.length > 120) balance.removeAt(0);
    finished++;
    if (place > 0) {
      ranked++;
      placeSum += place;
      if (place == 1) wins++;
    }
    games.insert(0, (
      place: place,
      players: players,
      hands: hands,
      at: DateTime.now().millisecondsSinceEpoch,
    ));
    if (games.length > 8) games.removeLast();
    // La courbe reste au mur jusqu'à la partie suivante, sans compter deux
    // fois.
    final history = [...current.history];
    current = StatSheet()..history.addAll(history);
  }
}
