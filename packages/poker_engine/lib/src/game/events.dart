import '../cards/card.dart';
import '../config/blind_structure.dart';
import '../evaluator/hand_rank.dart';
import 'actions.dart';
import 'pots.dart';

/// Tour d'enchères d'une main.
enum Street {
  /// Avant le flop (seules les cartes privées sont distribuées).
  preflop('Préflop'),

  /// Après les trois premières cartes communes.
  flop('Flop'),

  /// Après la quatrième carte commune.
  turn('Turn'),

  /// Après la cinquième carte commune.
  river('River');

  const Street(this.nameFr);

  /// Nom affiché.
  final String nameFr;
}

/// Petite ou grosse blind.
enum BlindType {
  /// Petite blind.
  small,

  /// Grosse blind.
  big,
}

/// Événement public produit par le moteur.
///
/// L'hôte les transmet aux clients (dans `TABLE_STATE`) pour déclencher les
/// animations et les sons. Aucun événement ne contient les cartes privées
/// d'un joueur avant qu'elles soient montrées ([CardsRevealed]).
sealed class GameEvent {
  /// Constructeur commun.
  const GameEvent();
}

/// Début d'une main.
final class HandStarted extends GameEvent {
  /// Crée l'événement.
  const HandStarted({
    required this.handNumber,
    required this.buttonSeat,
    required this.smallBlindSeat,
    required this.bigBlindSeat,
    required this.blinds,
    required this.seats,
  });

  /// Numéro de la main (1 pour la première).
  final int handNumber;

  /// Siège du bouton (peut être un siège vide : bouton mort).
  final int buttonSeat;

  /// Siège qui paie la petite blind, ou `null` (petite blind morte).
  final int? smallBlindSeat;

  /// Siège qui paie la grosse blind.
  final int bigBlindSeat;

  /// Niveau de blinds de la main.
  final BlindLevel blinds;

  /// Sièges qui participent à la main.
  final List<int> seats;
}

/// Changement de niveau de blinds (au début d'une main).
final class LevelChanged extends GameEvent {
  /// Crée l'événement.
  const LevelChanged({required this.levelIndex, required this.blinds});

  /// Index du nouveau niveau (0 pour le premier).
  final int levelIndex;

  /// Nouvelles blinds.
  final BlindLevel blinds;
}

/// Une blind a été payée.
final class BlindPosted extends GameEvent {
  /// Crée l'événement.
  const BlindPosted({
    required this.seat,
    required this.type,
    required this.amount,
    required this.isAllIn,
  });

  /// Siège qui paie.
  final int seat;

  /// Petite ou grosse blind.
  final BlindType type;

  /// Montant réellement payé (moins que la blind si le joueur est trop court).
  final int amount;

  /// Vrai si le joueur est all-in en payant.
  final bool isAllIn;
}

/// Les cartes privées ont été distribuées (deux par joueur).
final class HoleCardsDealt extends GameEvent {
  /// Crée l'événement.
  const HoleCardsDealt(this.seatOrder);

  /// Ordre de distribution (une carte par siège dans cet ordre, deux fois).
  final List<int> seatOrder;
}

/// Un joueur a agi.
final class PlayerActed extends GameEvent {
  /// Crée l'événement.
  const PlayerActed({
    required this.seat,
    required this.kind,
    required this.amountAdded,
    required this.committedStreet,
    required this.isAllIn,
    required this.automatic,
  });

  /// Siège du joueur.
  final int seat;

  /// Action réellement effectuée : un tapis devient [ActionKind.call],
  /// [ActionKind.bet] ou [ActionKind.raise], avec [isAllIn] à vrai.
  final ActionKind kind;

  /// Jetons ajoutés par cette action.
  final int amountAdded;

  /// Total misé par le joueur sur ce tour après l'action.
  final int committedStreet;

  /// Vrai si le joueur n'a plus de jetons après l'action.
  final bool isAllIn;

  /// Vrai si l'action a été jouée automatiquement (temps écoulé).
  final bool automatic;
}

/// Une mise non suivie est rendue au joueur (avant le ramassage).
final class UncalledBetReturned extends GameEvent {
  /// Crée l'événement.
  const UncalledBetReturned({required this.seat, required this.amount});

  /// Siège qui récupère sa mise.
  final int seat;

  /// Montant rendu.
  final int amount;
}

/// Fin d'un tour d'enchères : les mises rejoignent le pot.
final class BetsCollected extends GameEvent {
  /// Crée l'événement.
  const BetsCollected({
    required this.street,
    required this.collected,
    required this.pots,
  });

  /// Tour qui se termine.
  final Street street;

  /// Total des mises ramassées sur ce tour (0 si tout le monde a checké).
  final int collected;

  /// Pots après le ramassage (principal en premier).
  final List<Pot> pots;
}

/// Cartes privées d'un joueur, montrées à tous.
final class RevealedHand {
  /// Crée une main montrée.
  const RevealedHand({required this.seat, required this.cards});

  /// Siège du joueur.
  final int seat;

  /// Ses deux cartes.
  final List<Card> cards;
}

/// Les mains encore en lice sont montrées (abattage, ou tapis avant la fin
/// des cartes communes).
final class CardsRevealed extends GameEvent {
  /// Crée l'événement.
  const CardsRevealed(this.hands);

  /// Mains montrées.
  final List<RevealedHand> hands;
}

/// Des cartes communes ont été retournées.
final class BoardDealt extends GameEvent {
  /// Crée l'événement.
  const BoardDealt({
    required this.street,
    required this.cards,
    required this.board,
  });

  /// Nouveau tour (flop, turn ou river).
  final Street street;

  /// Cartes qui viennent d'être retournées.
  final List<Card> cards;

  /// Toutes les cartes communes.
  final List<Card> board;
}

/// Résultat d'un joueur à l'abattage.
final class ShowdownResult {
  /// Crée un résultat.
  const ShowdownResult({required this.seat, required this.rank});

  /// Siège du joueur.
  final int seat;

  /// Sa meilleure main.
  final HandRank rank;
}

/// Abattage : la meilleure main de chaque joueur en lice.
final class ShowdownEvaluated extends GameEvent {
  /// Crée l'événement.
  const ShowdownEvaluated(this.results);

  /// Résultats, dans l'ordre des sièges à partir de la gauche du bouton.
  final List<ShowdownResult> results;
}

/// Un pot a été attribué.
final class PotAwarded extends GameEvent {
  /// Crée l'événement.
  const PotAwarded({
    required this.potIndex,
    required this.amount,
    required this.shares,
    required this.winningRank,
  });

  /// Index du pot (0 = principal).
  final int potIndex;

  /// Montant du pot.
  final int amount;

  /// Répartition entre les gagnants.
  final List<PotShare> shares;

  /// Main gagnante, ou `null` si le pot est gagné sans abattage.
  final HandRank? winningRank;
}

/// Fin de la main.
final class HandEnded extends GameEvent {
  /// Crée l'événement.
  const HandEnded({
    required this.handNumber,
    required this.stacks,
    required this.wentToShowdown,
  });

  /// Numéro de la main.
  final int handNumber;

  /// Tapis de chaque siège de la main après le partage.
  final Map<int, int> stacks;

  /// Vrai si la main s'est terminée par un abattage.
  final bool wentToShowdown;
}

/// Un joueur n'a plus de jetons, ou l'hôte l'a exclu.
final class PlayerEliminated extends GameEvent {
  /// Crée l'événement.
  const PlayerEliminated({
    required this.seat,
    required this.playerId,
    required this.place,
  });

  /// Siège du joueur.
  final int seat;

  /// Identifiant du joueur.
  final String playerId;

  /// Place finale (2 = deuxième…). Deux joueurs éliminés sur la même main
  /// avec le même tapis de départ partagent la même place.
  final int place;
}

/// Les jetons d'un joueur exclu sont partagés entre les autres.
final class ChipsShared extends GameEvent {
  /// Crée l'événement.
  const ChipsShared({required this.seat, required this.shares});

  /// Siège du joueur exclu.
  final int seat;

  /// Part de chacun.
  final List<PotShare> shares;
}

/// Un joueur éliminé revient avec de nouveaux jetons.
final class PlayerRebought extends GameEvent {
  /// Crée l'événement.
  const PlayerRebought({
    required this.seat,
    required this.playerId,
    required this.amount,
  });

  /// Siège du joueur.
  final int seat;

  /// Identifiant du joueur.
  final String playerId;

  /// Jetons reçus.
  final int amount;
}

/// Ligne du classement.
final class Standing {
  /// Crée une ligne.
  const Standing({
    required this.playerId,
    required this.seat,
    required this.stack,
    required this.place,
  });

  /// Identifiant du joueur.
  final String playerId;

  /// Siège.
  final int seat;

  /// Tapis actuel.
  final int stack;

  /// Place finale, ou `null` si le joueur est encore en jeu.
  final int? place;
}

/// Fin de la partie : il ne reste qu'un joueur.
final class GameOver extends GameEvent {
  /// Crée l'événement.
  const GameOver(this.standings);

  /// Classement final, du premier au dernier.
  final List<Standing> standings;
}
