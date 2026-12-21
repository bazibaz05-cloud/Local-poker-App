import 'package:poker_engine/poker_engine.dart';

import '../../../app/sound/sfx.dart';
import '../../../network/network.dart';

export '../../../app/sound/sfx.dart';

/// Durées des animations (PLAN §9.6), en millisecondes.
abstract final class Timing {
  /// Jetons du joueur vers sa zone de mise.
  static const bet = 350;

  /// Décalage entre deux jetons d'une même mise.
  static const betStagger = 35;

  /// Mises ramassées vers le pot.
  static const collect = 400;

  /// Pot vers son ou ses gagnants.
  static const award = 500;

  /// Écart entre deux pots attribués.
  static const awardGap = 250;

  /// Écart entre deux cartes distribuées.
  static const dealGap = 90;

  /// Trajet d'une carte distribuée.
  static const deal = 250;

  /// Retournement d'une carte commune.
  static const flip = 350;

  /// Écart entre deux cartes du flop.
  static const flipGap = 120;
}

/// À qui appartient un son (décision D8).
enum SoundScope {
  /// Son d'un joueur (mise, parole, couché, tapis, gain) : sur son téléphone.
  player,

  /// Son de la table (distribution, cartes, ramassage, niveau) : sur le
  /// téléphone de l'hôte.
  table,
}

/// Son à jouer, avec son décalage par rapport à la réception de l'état.
final class SoundCue {
  /// Crée le son.
  const SoundCue(this.sfx, this.scope, {this.seat, this.delayMs = 0});

  /// Son.
  final Sfx sfx;

  /// Portée.
  final SoundScope scope;

  /// Siège du joueur concerné (sons de joueur).
  final int? seat;

  /// Décalage en millisecondes.
  final int delayMs;

  @override
  String toString() => 'SoundCue(${sfx.name}, seat: $seat, +$delayMs ms)';
}

/// Vrai si ce téléphone doit jouer [cue] (décision D8). Les sons des
/// [botSeats] (bots joués par ce téléphone, mode développeur) sortent ici,
/// comme ceux de [mySeat].
bool shouldPlay(
  SoundCue cue, {
  required int? mySeat,
  required bool isHost,
  required bool allSoundsHere,
  Set<int> botSeats = const {},
}) {
  if (allSoundsHere) return true;
  return switch (cue.scope) {
    SoundScope.player =>
      cue.seat != null && (cue.seat == mySeat || botSeats.contains(cue.seat)),
    SoundScope.table => isHost,
  };
}

/// Point de départ ou d'arrivée d'un objet en vol.
sealed class Spot {
  const Spot();
}

/// Le siège d'un joueur (son tapis).
final class SeatSpot extends Spot {
  /// Crée le point.
  const SeatSpot(this.seat);

  /// Siège.
  final int seat;

  @override
  bool operator ==(Object other) => other is SeatSpot && other.seat == seat;

  @override
  int get hashCode => seat.hashCode;

  @override
  String toString() => 'siège $seat';
}

/// La zone de mise d'un joueur.
final class BetSpot extends Spot {
  /// Crée le point.
  const BetSpot(this.seat);

  /// Siège.
  final int seat;

  @override
  bool operator ==(Object other) => other is BetSpot && other.seat == seat;

  @override
  int get hashCode => seat.hashCode + 1000;

  @override
  String toString() => 'mise $seat';
}

/// Le pot, au centre.
final class PotSpot extends Spot {
  /// Crée le point.
  const PotSpot();

  @override
  bool operator ==(Object other) => other is PotSpot;

  @override
  int get hashCode => 7;

  @override
  String toString() => 'pot';
}

/// Élément de la table qui garde sa valeur de l'état précédent tant que
/// l'objet en vol qui le modifie n'est pas arrivé.
sealed class Hidden {
  const Hidden();
}

/// La mise d'un siège.
final class HiddenBet extends Hidden {
  /// Crée la clé.
  const HiddenBet(this.seat);

  /// Siège.
  final int seat;

  @override
  bool operator ==(Object other) => other is HiddenBet && other.seat == seat;

  @override
  int get hashCode => seat.hashCode;
}

/// Les cartes privées (dos) d'un siège.
final class HiddenCards extends Hidden {
  /// Crée la clé.
  const HiddenCards(this.seat);

  /// Siège.
  final int seat;

  @override
  bool operator ==(Object other) => other is HiddenCards && other.seat == seat;

  @override
  int get hashCode => seat.hashCode + 100;
}

/// Le tapis d'un siège (gains, mise rendue).
final class HiddenStack extends Hidden {
  /// Crée la clé.
  const HiddenStack(this.seat);

  /// Siège.
  final int seat;

  @override
  bool operator ==(Object other) => other is HiddenStack && other.seat == seat;

  @override
  int get hashCode => seat.hashCode + 200;
}

/// Les piles des pots.
final class HiddenPots extends Hidden {
  /// Crée la clé.
  const HiddenPots();

  @override
  bool operator ==(Object other) => other is HiddenPots;

  @override
  int get hashCode => 3;
}

/// Objet qui se déplace sur la table.
sealed class Flight {
  const Flight({
    required this.from,
    required this.to,
    required this.startMs,
    required this.durationMs,
    this.hides,
  });

  /// Départ.
  final Spot from;

  /// Arrivée.
  final Spot to;

  /// Début, après la réception de l'état.
  final int startMs;

  /// Durée du trajet.
  final int durationMs;

  /// Élément qui garde sa valeur précédente jusqu'à la fin du trajet.
  final Hidden? hides;

  /// Fin du trajet.
  int get endMs => startMs + durationMs;
}

/// Un jeton (ou une pile) en vol.
final class ChipFlight extends Flight {
  /// Crée le vol.
  const ChipFlight({
    required super.from,
    required super.to,
    required super.startMs,
    required super.durationMs,
    required this.amount,
    this.single,
    super.hides,
  });

  /// Montant représenté.
  final int amount;

  /// Valeur du jeton isolé représenté, ou `null` pour une pile.
  final ChipDenomination? single;

  @override
  String toString() => 'ChipFlight($amount, $from → $to, +$startMs ms)';
}

/// Une carte (dos) distribuée.
final class CardFlight extends Flight {
  /// Crée le vol.
  const CardFlight({
    required super.to,
    required super.startMs,
    required super.durationMs,
    super.hides,
  }) : super(from: const PotSpot());

  @override
  String toString() => 'CardFlight($to, +$startMs ms)';
}

/// Effets d'un nouvel état : objets en vol, cartes retournées, sons.
final class TablePlan {
  /// Crée le plan.
  const TablePlan({
    this.flights = const [],
    this.flips = const {},
    this.sounds = const [],
    this.levelUp,
  });

  /// Rien à animer (premier état, ou trou de version).
  static const none = TablePlan();

  /// Objets en vol.
  final List<Flight> flights;

  /// Cartes communes à retourner : indice → début du retournement (ms).
  final Map<int, int> flips;

  /// Sons.
  final List<SoundCue> sounds;

  /// Nouveau niveau à annoncer.
  final LevelInfo? levelUp;

  /// Vrai s'il n'y a rien à faire.
  bool get isEmpty =>
      flights.isEmpty && flips.isEmpty && sounds.isEmpty && levelUp == null;

  /// Fin du dernier effet visuel.
  int get endMs {
    var end = 0;
    for (final f in flights) {
      if (f.endMs > end) end = f.endMs;
    }
    for (final start in flips.values) {
      if (start + Timing.flip > end) end = start + Timing.flip;
    }
    return end;
  }
}

/// Jetons isolés pour animer une mise : au plus [max], du plus gros au
/// plus petit (découpage glouton).
List<ChipDenomination> chipsFor(int amount, ChipSet chipSet, {int max = 5}) {
  final result = <ChipDenomination>[];
  for (final c in chipSet.breakdown(amount)) {
    for (var i = 0; i < c.count && result.length < max; i++) {
      result.add(c.denomination);
    }
  }
  return result;
}

/// Calcule les effets du passage de [previous] à [next] (fonction pure,
/// testée). Un état qui ne suit pas directement le précédent (trou de
/// version, reconnexion) ne s'anime pas : il s'affiche tel quel.
TablePlan planTable(
  TableStatePayload? previous,
  TableStatePayload next,
  ChipSet chipSet,
) {
  if (previous == null || next.stateVersion != previous.stateVersion + 1) {
    return TablePlan.none;
  }
  final events = next.events;
  if (events.isEmpty) return TablePlan.none;
  final collects = events.any((e) => e.type == TableEventType.collect);
  final flights = <Flight>[];
  final flips = <int, int>{};
  final sounds = <SoundCue>[];
  LevelInfo? levelUp;
  // Les attributions et les cartes suivent le ramassage du même état.
  final afterCollect = collects ? Timing.collect : 0;
  var awardIndex = 0;
  // Mises rendues avant le ramassage (elles ne vont pas au pot).
  final returned = <int, int>{};
  for (final e in events) {
    if (e.type == TableEventType.uncalled && e.seat != null) {
      returned[e.seat!] = (returned[e.seat!] ?? 0) + _int(e.data['amount']);
    }
  }

  void chipsToBet(int seat, int amount) {
    if (amount <= 0) return;
    if (collects) {
      // Ramassées dans le même état : directement vers le pot.
      flights.add(
        ChipFlight(
          from: SeatSpot(seat),
          to: const PotSpot(),
          startMs: 0,
          durationMs: Timing.collect,
          amount: amount,
          hides: const HiddenPots(),
        ),
      );
      return;
    }
    for (final (i, chip) in chipsFor(amount, chipSet).indexed) {
      flights.add(
        ChipFlight(
          from: SeatSpot(seat),
          to: BetSpot(seat),
          startMs: i * Timing.betStagger,
          durationMs: Timing.bet,
          amount: chip.value,
          single: chip,
          hides: HiddenBet(seat),
        ),
      );
    }
  }

  for (final e in events) {
    final seat = e.seat;
    switch (e.type) {
      case TableEventType.blinds:
        if (seat == null) break;
        chipsToBet(seat, _int(e.data['amount']));
        sounds.add(SoundCue(Sfx.chipPlace, SoundScope.player, seat: seat));
      case TableEventType.call || TableEventType.bet || TableEventType.raise:
        if (seat == null) break;
        chipsToBet(seat, _int(e.data['added']));
        sounds.add(
          SoundCue(
            e.data['allIn'] == true ? Sfx.allIn : Sfx.chipPlace,
            SoundScope.player,
            seat: seat,
          ),
        );
      case TableEventType.check:
        sounds.add(SoundCue(Sfx.checkKnock, SoundScope.player, seat: seat));
      case TableEventType.fold:
        sounds.add(SoundCue(Sfx.fold, SoundScope.player, seat: seat));
      case TableEventType.uncalled:
        if (seat == null) break;
        flights.add(
          ChipFlight(
            from: BetSpot(seat),
            to: SeatSpot(seat),
            startMs: 0,
            durationMs: Timing.bet,
            amount: _int(e.data['amount']),
            hides: HiddenStack(seat),
          ),
        );
      case TableEventType.collect:
        for (final s in previous.seats) {
          final amount = s.bet - (returned[s.seat] ?? 0);
          if (amount <= 0) continue;
          flights.add(
            ChipFlight(
              from: BetSpot(s.seat),
              to: const PotSpot(),
              startMs: 0,
              durationMs: Timing.collect,
              amount: amount,
              hides: const HiddenPots(),
            ),
          );
        }
        sounds.add(const SoundCue(Sfx.chipsStack, SoundScope.table));
      case TableEventType.award:
        // Après le ramassage et les cartes retournées du même état.
        var base = afterCollect;
        for (final start in flips.values) {
          if (start + Timing.flip > base) base = start + Timing.flip;
        }
        final start = base + awardIndex * (Timing.award + Timing.awardGap);
        awardIndex++;
        for (final share in _maps(e.data['shares'])) {
          final s = _int(share['seat'], -1);
          final amount = _int(share['amount']);
          if (s < 0 || amount <= 0) continue;
          flights.add(
            ChipFlight(
              from: const PotSpot(),
              to: SeatSpot(s),
              startMs: start,
              durationMs: Timing.award,
              amount: amount,
              hides: HiddenStack(s),
            ),
          );
          sounds.add(
            SoundCue(Sfx.potWin, SoundScope.player, seat: s, delayMs: start),
          );
        }
      case TableEventType.deal:
        final seats = _ints(e.data['seats']);
        final n = seats.length;
        for (var round = 0; round < 2; round++) {
          for (final (i, s) in seats.indexed) {
            final start = afterCollect + (round * n + i) * Timing.dealGap;
            flights.add(
              CardFlight(
                to: SeatSpot(s),
                startMs: start,
                durationMs: Timing.deal,
                // Les dos apparaissent à l'arrivée de la première carte.
                hides: round == 0 ? HiddenCards(s) : null,
              ),
            );
            sounds.add(
              SoundCue(Sfx.cardDeal, SoundScope.table, delayMs: start),
            );
          }
        }
      case TableEventType.board:
        final added = _length(e.data['cards']);
        final total = _length(e.data['board']);
        // Rue suivante dans le même état (tapis) : après le retournement.
        final base = flips.isEmpty
            ? afterCollect
            : flips.values.last + Timing.flip;
        for (var k = 0; k < added; k++) {
          final start = base + k * Timing.flipGap;
          flips[total - added + k] = start;
          sounds.add(SoundCue(Sfx.cardFlip, SoundScope.table, delayMs: start));
        }
      case TableEventType.levelUp:
        levelUp = next.level;
        sounds.add(const SoundCue(Sfx.levelUp, SoundScope.table));
      default:
    }
  }
  return TablePlan(
    flights: flights,
    flips: flips,
    sounds: sounds,
    levelUp: levelUp,
  );
}

int _int(Object? value, [int fallback = 0]) => value is int ? value : fallback;

int _length(Object? value) => value is List ? value.length : 0;

List<int> _ints(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is int) item,
];

List<Map<Object?, Object?>> _maps(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is Map) item,
];
