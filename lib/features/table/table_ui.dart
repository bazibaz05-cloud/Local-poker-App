import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';

/// Tout ce que l'écran de la table affiche, quelle que soit la source
/// (joueur connecté ou hôte spectateur).
final class TableUi {
  /// Crée la vue.
  const TableUi({
    required this.table,
    required this.config,
    required this.remainingMs,
    this.myId,
    this.mySeat,
    this.myCards,
    this.request,
    this.showdown,
    this.handResult,
    this.gameOver,
    this.isHost = false,
    this.connection = ConnectionStatus.connected,
    this.looking = const {},
    this.gestures = const {},
    this.styles = const {},
    this.signals = false,
    this.rebuys = false,
    this.rebuyAsks = const [],
  });

  /// Dernier instantané.
  final TableStatePayload table;

  /// Configuration de la partie.
  final TableConfig config;

  /// Temps restant avant une échéance de l'hôte, vu de ce téléphone.
  final int Function(int deadline) remainingMs;

  /// Mon identifiant (absent pour l'hôte spectateur).
  final String? myId;

  /// Mon siège (absent pour l'hôte spectateur).
  final int? mySeat;

  /// Mes cartes pour la main en cours.
  final List<Card>? myCards;

  /// Demande d'action en cours (mon tour).
  final ActionRequestPayload? request;

  /// Dernier abattage.
  final ShowdownPayload? showdown;

  /// Dernier résultat de main.
  final HandResultPayload? handResult;

  /// Classement final.
  final GameOverPayload? gameOver;

  /// Ce téléphone héberge la table.
  final bool isHost;

  /// État de la connexion du joueur.
  final ConnectionStatus connection;

  /// Sièges des joueurs qui regardent leurs cartes.
  final Set<int> looking;

  /// Dernier geste de chaque siège.
  final Map<int, SeatGesture> gestures;

  /// Apparence choisie par chaque joueur, par identifiant.
  final Map<String, PlayerStyle> styles;

  /// L'hôte comprend les regards et les cartes montrées par choix.
  final bool signals;

  /// L'hôte comprend les demandes de nouvelle chance.
  final bool rebuys;

  /// Hôte : joueurs qui attendent sa réponse pour une nouvelle chance.
  final List<RebuyAsk> rebuyAsks;

  /// J'attends la réponse de l'hôte à ma demande de nouvelle chance.
  bool get rebuyAsked => table.rebuyAsks.contains(mySeat);

  /// Éliminé, je peux demander une nouvelle chance.
  bool get canAskRebuy =>
      rebuys &&
      me?.status == SeatStatus.eliminated &&
      connection == ConnectionStatus.connected &&
      !rebuyAsked;

  /// Vrai pour l'hôte qui ne joue pas.
  bool get spectator => mySeat == null;

  /// Mon siège dans l'instantané.
  SeatState? get me {
    final seat = mySeat;
    if (seat == null) return null;
    for (final s in table.seats) {
      if (s.seat == seat) return s;
    }
    return null;
  }

  /// Siège [seat] de l'instantané.
  SeatState? seat(int seat) {
    for (final s in table.seats) {
      if (s.seat == seat) return s;
    }
    return null;
  }

  /// Apparence choisie par le joueur du siège [seat], s'il l'a fait.
  PlayerStyle? styleOf(int? seat) =>
      seat == null ? null : styles[this.seat(seat)?.playerId];

  /// Apparence du joueur du siège [seat], choisie ou par défaut.
  PlayerStyle personOf(int seat) => styleOf(seat) ?? PlayerStyle.ofSeat(seat);

  /// Abattage de la main en cours, s'il a eu lieu.
  ShowdownPayload? get currentShowdown {
    final s = showdown;
    return s != null && s.handNumber == table.handNumber ? s : null;
  }

  /// Résultat de la main en cours, s'il est connu.
  HandResultPayload? get currentResult {
    final r = handResult;
    return r != null && r.handNumber == table.handNumber ? r : null;
  }

  /// Demande d'action valable pour l'instantané affiché.
  ActionRequestPayload? get currentRequest {
    final r = request;
    if (r == null || r.handNumber != table.handNumber) return null;
    if (table.turn?.seat != r.seat) return null;
    return r;
  }

  /// Je peux encore choisir de montrer mes cartes de la main terminée.
  bool get canShowCards =>
      signals &&
      table.phase == WirePhase.complete &&
      !table.isOver &&
      connection == ConnectionStatus.connected &&
      myCards != null &&
      me != null &&
      me!.status != SeatStatus.folded &&
      me!.cards == null;

  /// Mains montrées à l'abattage, par siège.
  Map<int, ShownHand> get shownHands => {
    for (final h in currentShowdown?.hands ?? const <ShownHand>[]) h.seat: h,
  };

  /// Gains de la main, par siège.
  Map<int, int> get winnings {
    final result = <int, int>{};
    for (final pot in currentResult?.pots ?? const <PotResult>[]) {
      for (final share in pot.shares) {
        result[share.seat] = (result[share.seat] ?? 0) + share.amount;
      }
    }
    return result;
  }

  /// Blinds en cours.
  BlindLevel get blinds => table.level.blinds;
}
