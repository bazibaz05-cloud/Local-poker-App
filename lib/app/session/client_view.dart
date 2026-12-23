import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';

/// Photographie immuable de ce que le client sait de la table, reconstruite
/// à chaque message reçu. Les écrans n'observent que cet objet.
final class ClientView {
  /// Crée la vue.
  const ClientView({
    required this.serial,
    required this.status,
    required this.stage,
    required this.failure,
    required this.playerId,
    required this.lobby,
    required this.game,
    required this.table,
    required this.hole,
    required this.request,
    required this.showdown,
    required this.handResult,
    required this.gameOver,
    required this.lastError,
    required this.reconnections,
    this.looking = const {},
    this.gestures = const {},
    this.styles = const {},
    this.signals = false,
    this.rebuys = false,
  });

  /// Vue tirée de l'état actuel de [client].
  factory ClientView.of(PokerClient client, int serial) {
    final m = client.model;
    return ClientView(
      serial: serial,
      status: client.status,
      stage: client.stage,
      failure: client.failure,
      playerId: m.playerId,
      lobby: m.lobby,
      game: m.game,
      table: m.table,
      hole: m.hole,
      request: m.request,
      showdown: m.showdown,
      handResult: m.handResult,
      gameOver: m.gameOver,
      lastError: m.lastError,
      reconnections: client.reconnections,
      looking: m.looking,
      gestures: m.gestures,
      styles: m.styles,
      signals: client.signals,
      rebuys: client.rebuys,
    );
  }

  /// Numéro de la photographie (croissant).
  final int serial;

  /// État de la connexion.
  final ConnectionStatus status;

  /// Étape de la connexion en cours.
  final ConnectionStage stage;

  /// Cause de l'échec, si la connexion a échoué.
  final ClientFailure? failure;

  /// Mon identifiant de joueur.
  final String? playerId;

  /// Dernier état du salon.
  final LobbyStatePayload? lobby;

  /// Partie en cours (sièges).
  final StartGamePayload? game;

  /// Dernier instantané de la table.
  final TableStatePayload? table;

  /// Mes cartes privées.
  final DealPrivatePayload? hole;

  /// Demande d'action en cours (mon tour).
  final ActionRequestPayload? request;

  /// Dernier abattage.
  final ShowdownPayload? showdown;

  /// Dernier résultat de main.
  final HandResultPayload? handResult;

  /// Classement final.
  final GameOverPayload? gameOver;

  /// Dernière erreur reçue.
  final ErrorPayload? lastError;

  /// Nombre de reconnexions réussies.
  final int reconnections;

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

  /// Mon siège, si je suis assis.
  int? get mySeat {
    final id = playerId;
    if (id == null) return null;
    final fromTable = table?.seatOf(id)?.seat;
    if (fromTable != null) return fromTable;
    for (final s in game?.seats ?? const <SeatAssignment>[]) {
      if (s.playerId == id) return s.seat;
    }
    return null;
  }

  /// Mes cartes pour la main en cours.
  List<Card>? get myCards {
    final h = hole;
    final t = table;
    if (h == null || t == null || h.handNumber != t.handNumber) return null;
    return h.cards;
  }

  /// Vrai si une partie est en cours ou vient de se terminer.
  bool get inGame => game != null && table != null;
}
