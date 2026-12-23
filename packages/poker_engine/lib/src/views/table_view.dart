import '../cards/card.dart';
import '../config/blind_structure.dart';
import '../game/events.dart';
import '../game/game.dart';
import '../game/hand_engine.dart';
import '../game/pots.dart';

/// Statut d'un siège tel qu'affiché à tous.
enum SeatStatus {
  /// En jeu.
  active('En jeu'),

  /// Couché dans la main en cours.
  folded('Couché'),

  /// All-in dans la main en cours.
  allIn('Tapis'),

  /// Éliminé de la partie.
  eliminated('Éliminé');

  const SeatStatus(this.nameFr);

  /// Libellé affiché.
  final String nameFr;
}

/// Vue publique d'un siège : uniquement ce que tout le monde peut voir.
final class SeatView {
  /// Crée la vue d'un siège.
  const SeatView({
    required this.seat,
    required this.playerId,
    required this.stack,
    required this.committedStreet,
    required this.status,
    required this.hasCards,
    required this.revealedCards,
    required this.isButton,
    required this.isSmallBlind,
    required this.isBigBlind,
    required this.isToAct,
  });

  /// Siège.
  final int seat;

  /// Identifiant du joueur.
  final String playerId;

  /// Jetons devant le joueur (hors mise du tour).
  final int stack;

  /// Mise du tour en cours.
  final int committedStreet;

  /// Statut.
  final SeatStatus status;

  /// Vrai si le joueur a des cartes en main (dos visibles).
  final bool hasCards;

  /// Cartes montrées à tous, ou `null` si elles sont cachées.
  final List<Card>? revealedCards;

  /// Vrai si le siège a le bouton.
  final bool isButton;

  /// Vrai si le siège a payé la petite blind.
  final bool isSmallBlind;

  /// Vrai si le siège a payé la grosse blind.
  final bool isBigBlind;

  /// Vrai si c'est à ce joueur d'agir.
  final bool isToAct;
}

/// Vue publique de la table : identique pour tous les joueurs, sans aucune
/// carte privée non montrée. Les cartes d'un joueur lui sont envoyées à part
/// (voir [Game.holeCardsOf]).
final class TableView {
  /// Crée la vue.
  const TableView({
    required this.handNumber,
    required this.street,
    required this.phase,
    required this.board,
    required this.pots,
    required this.potTotal,
    required this.currentBet,
    required this.toActSeat,
    required this.buttonSeat,
    required this.smallBlindSeat,
    required this.bigBlindSeat,
    required this.levelIndex,
    required this.blinds,
    required this.nextBlinds,
    required this.seats,
    required this.isOver,
  });

  /// Construit la vue publique d'une partie.
  factory TableView.fromGame(Game game) {
    final hand = game.hand;
    final revealed = hand?.revealedSeats ?? const <int>{};
    final complete = hand == null || hand.phase == HandPhase.complete;
    return TableView(
      handNumber: game.handNumber,
      street: hand?.street,
      phase: hand?.phase,
      board: hand?.board ?? const [],
      pots: hand?.collectedPots ?? const [],
      potTotal: hand?.potTotal ?? 0,
      currentBet: hand?.currentBet ?? 0,
      toActSeat: hand?.toActSeat,
      buttonSeat: hand?.buttonSeat,
      smallBlindSeat: hand?.smallBlindSeat,
      bigBlindSeat: hand?.bigBlindSeat,
      levelIndex: game.levelIndex,
      blinds: game.currentBlinds,
      nextBlinds: game.nextBlinds,
      isOver: game.isOver,
      seats: [
        for (final p in game.players)
          _seatView(p, hand?.player(p.seat), hand, revealed, complete),
      ],
    );
  }

  static SeatView _seatView(
    GamePlayer p,
    HandPlayer? hp,
    HandEngine? hand,
    Set<int> revealed,
    bool complete,
  ) {
    final SeatStatus status;
    if (p.isEliminated) {
      status = SeatStatus.eliminated;
    } else if (hp == null) {
      status = SeatStatus.active;
    } else if (hp.hasFolded) {
      status = SeatStatus.folded;
    } else if (hp.isAllIn && !complete) {
      status = SeatStatus.allIn;
    } else {
      status = SeatStatus.active;
    }
    return SeatView(
      seat: p.seat,
      playerId: p.id,
      // Entre deux mains, une exclusion ou une nouvelle chance change les
      // tapis.
      stack: complete ? p.stack : hp?.stack ?? p.stack,
      committedStreet: hp?.committedStreet ?? 0,
      status: status,
      hasCards: hp != null && !hp.hasFolded,
      // Seules les cartes montrées sortent du moteur dans la vue publique.
      revealedCards: hp != null && revealed.contains(p.seat)
          ? hp.holeCards
          : null,
      isButton: hand?.buttonSeat == p.seat,
      isSmallBlind: hand?.smallBlindSeat == p.seat,
      isBigBlind: hand?.bigBlindSeat == p.seat,
      isToAct: hand?.toActSeat == p.seat,
    );
  }

  /// Numéro de la main (0 avant la première).
  final int handNumber;

  /// Tour d'enchères, ou `null` avant la première main.
  final Street? street;

  /// Phase de la main, ou `null` avant la première main.
  final HandPhase? phase;

  /// Cartes communes.
  final List<Card> board;

  /// Pots constitués (hors mises du tour en cours), principal en premier.
  final List<Pot> pots;

  /// Total en jeu (pots + mises du tour).
  final int potTotal;

  /// Mise à suivre sur ce tour.
  final int currentBet;

  /// Siège qui doit agir, ou `null`.
  final int? toActSeat;

  /// Siège du bouton.
  final int? buttonSeat;

  /// Siège de la petite blind (`null` si morte ou avant la première main).
  final int? smallBlindSeat;

  /// Siège de la grosse blind.
  final int? bigBlindSeat;

  /// Index du niveau de blinds.
  final int levelIndex;

  /// Blinds en cours.
  final BlindLevel blinds;

  /// Blinds du niveau suivant, ou `null`.
  final BlindLevel? nextBlinds;

  /// Sièges.
  final List<SeatView> seats;

  /// Vrai si la partie est terminée.
  final bool isOver;
}
