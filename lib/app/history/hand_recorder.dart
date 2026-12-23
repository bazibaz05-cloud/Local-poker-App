import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';
import 'hand_record.dart';

/// Construit l'historique à partir de ce que l'hôte envoie : les instantanés
/// de la table et mes cartes privées. Rien d'autre n'est demandé à l'hôte.
final class HandRecorder {
  /// Crée l'enregistreur ; [onRecord] reçoit chaque main terminée, et la
  /// reçoit à nouveau si un joueur montre ensuite ses cartes.
  HandRecorder({
    required this.tableId,
    required this.onRecord,
    this.myId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Table suivie.
  final String Function() tableId;

  /// Main terminée ou complétée.
  final void Function(HandRecord record) onRecord;

  /// Mon identifiant, `null` si cet appareil ne joue pas.
  final String? Function()? myId;

  final DateTime Function() _now;

  _Hand? _hand;
  DealPrivatePayload? _dealt;
  int _version = 0;

  /// Mes cartes viennent d'arriver.
  void deal(DealPrivatePayload dealt) => _dealt = dealt;

  /// Nouvel instantané de la table.
  void table(TableStatePayload t) {
    final follows = t.stateVersion == _version + 1;
    _version = t.stateVersion;
    if (t.handNumber < 1) return;
    var hand = _hand;
    if (hand == null ||
        hand.game != t.gameNumber ||
        hand.number != t.handNumber) {
      // La fin de la main d'avant n'a pas été vue.
      if (hand != null && !hand.ended) _finish(hand..partial = true);
      final fromStart = t.events.any((e) => e.type == TableEventType.handStart);
      // Main déjà finie à mon arrivée : il n'y a rien à raconter.
      if (!fromStart && t.phase == WirePhase.complete) {
        _hand = _Hand(t.gameNumber, t.handNumber)..ended = true;
        return;
      }
      hand = _hand = _Hand(t.gameNumber, t.handNumber)..partial = !fromStart;
      for (final s in t.seats) {
        if (s.status == SeatStatus.eliminated) continue;
        hand.names[s.seat] = s.pseudo;
        // Les blinds sont déjà payées dans ce premier instantané.
        if (fromStart) hand.before[s.seat] = s.stack + s.bet;
      }
    } else if (!follows && !hand.ended) {
      hand.partial = true;
    }
    if (hand.names.isEmpty) return;
    hand
      ..mySeat = switch (myId?.call()) {
        final id? => t.seatOf(id)?.seat,
        null => null,
      }
      ..board = t.board;
    if (_dealt case final d? when d.handNumber == t.handNumber) {
      hand.myCards = d.cards;
    }
    var shown = false;
    for (final s in t.seats) {
      if (s.status == SeatStatus.folded) hand.folded.add(s.seat);
      hand.after[s.seat] = s.stack;
      if (s.cards case final c?) {
        shown |= !hand.shown.containsKey(s.seat);
        hand.shown[s.seat] = c;
      }
    }
    t.events.forEach(hand.event);
    if (hand.ended) {
      if (shown) _finish(hand);
    } else if (t.phase == WirePhase.complete) {
      hand
        ..ended = true
        ..endedAt = _now();
      _finish(hand);
    }
  }

  void _finish(_Hand h) {
    final mine = h.names.containsKey(h.mySeat) ? h.mySeat : null;
    final before = h.before[mine];
    final after = h.after[mine];
    onRecord(
      HandRecord(
        tableId: tableId(),
        gameNumber: h.game,
        handNumber: h.number,
        endedAt: h.endedAt ??= _now(),
        mySeat: mine,
        // Sans la fin de la main, le compte serait faux.
        net: h.ended && before != null && after != null
            ? after - before - (h.gifts[mine] ?? 0)
            : null,
        board: h.board,
        label: h.label,
        actions: List.unmodifiable(h.actions),
        partial: h.partial,
        seats: [
          for (final MapEntry(key: seat, value: pseudo) in h.names.entries)
            RecordedSeat(
              seat: seat,
              pseudo: pseudo,
              cards: seat == mine ? h.myCards : h.shown[seat],
              folded: h.folded.contains(seat),
              won: h.won[seat] ?? 0,
            ),
        ],
      ),
    );
  }
}

/// Main en cours d'enregistrement.
final class _Hand {
  _Hand(this.game, this.number);

  final int game;
  final int number;
  final Map<int, String> names = {};
  final Map<int, int> before = {};
  final Map<int, int> after = {};
  final Map<int, int> won = {};

  /// Jetons reçus hors du jeu : joueur exclu, nouvelle chance.
  final Map<int, int> gifts = {};
  final Map<int, List<Card>> shown = {};
  final Set<int> folded = {};
  final List<RecordedAction> actions = [];
  List<Card> board = const [];
  List<Card>? myCards;
  int? mySeat;
  String? label;
  DateTime? endedAt;
  bool partial = false;
  bool ended = false;

  /// Tour d'enchères des prochaines actions.
  int street = 0;

  static void _addShares(TableEvent e, Map<int, int> into) {
    for (final (:seat, :amount) in e.shares) {
      into[seat] = (into[seat] ?? 0) + amount;
    }
  }

  void event(TableEvent e) {
    int number(String key) => switch (e.data[key]) {
      final int v => v,
      _ => 0,
    };
    void act(int amount) {
      if (e.seat case final seat?) {
        actions.add(
          RecordedAction(
            street: street,
            seat: seat,
            type: e.type,
            amount: amount,
            allIn: e.data['allIn'] == true,
          ),
        );
      }
    }

    switch (e.type) {
      case TableEventType.blinds:
        act(number('amount'));
      case TableEventType.fold || TableEventType.check:
        act(0);
      case TableEventType.call:
        act(number('added'));
      case TableEventType.bet || TableEventType.raise:
        act(number('to'));
      case TableEventType.board:
        street = switch (e.data['board']) {
          final List<Object?> b => (b.length - 2).clamp(0, 3),
          _ => street,
        };
      case TableEventType.award:
        // Le pot principal est attribué en dernier.
        if (e.data['label'] case final String l) label = l;
        _addShares(e, won);
      case TableEventType.chipsShared:
        _addShares(e, gifts);
      case TableEventType.rebuy:
        if (e.seat case final seat?) {
          gifts[seat] = (gifts[seat] ?? 0) + number('amount');
        }
      default:
    }
  }
}
