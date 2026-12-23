import 'package:poker_engine/poker_engine.dart';

import '../protocol/game_payloads.dart';
import '../protocol/message.dart';
import '../protocol/message_type.dart';
import '../protocol/player_style.dart';
import '../protocol/session_payloads.dart';

/// Changement appliqué au modèle par un message de l'hôte.
final class ModelChange {
  /// Crée le changement.
  const ModelChange(this.type, this.payload, {this.animate = false});

  /// Type du message.
  final MessageType type;

  /// Contenu décodé (`TableStatePayload`, `ActionRequestPayload`…).
  final Object payload;

  /// Pour `TABLE_STATE` : vrai si la version suit directement la précédente,
  /// donc si les événements peuvent être animés. Faux après un trou (par
  /// exemple une reconnexion) : on affiche alors l'instantané directement.
  final bool animate;
}

/// Ce que sait un client de la table : rien d'autre que ce que l'hôte lui
/// a envoyé. Aucune règle n'est recalculée ici.
final class ClientTableModel {
  /// Identifiant de ce joueur à la table.
  String? playerId;

  /// Accueil reçu (configuration comprise).
  JoinAckPayload? joinAck;

  /// Dernier état du salon.
  LobbyStatePayload? lobby;

  /// Partie en cours (sièges et configuration).
  StartGamePayload? game;

  /// Dernier instantané de la table.
  TableStatePayload? table;

  /// Cartes privées reçues.
  DealPrivatePayload? hole;

  /// Demande d'action en attente de réponse.
  ActionRequestPayload? request;

  /// Dernier abattage.
  ShowdownPayload? showdown;

  /// Dernier résultat de main.
  HandResultPayload? handResult;

  /// Classement final.
  GameOverPayload? gameOver;

  /// Derniers regards signalés par l'hôte.
  LookingPayload? lookingState;

  /// Dernier geste de chaque siège.
  Map<int, SeatGesture> gestures = const {};

  /// Apparence choisie par chaque joueur, par identifiant. Un joueur parti
  /// n'est plus dans le salon mais garde la sienne à la table.
  Map<String, PlayerStyle> styles = const {};
  int _gestureCount = 0;

  /// Dernière erreur reçue.
  ErrorPayload? lastError;

  /// Nombre d'instantanés appliqués sans animation (trou de version).
  int snaps = 0;

  /// Dernière version d'état connue (0 si aucune).
  int get lastStateVersion => table?.stateVersion ?? 0;

  /// Siège de ce joueur, s'il est assis.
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

  /// Cartes de ce joueur pour la main en cours, si elles sont connues.
  List<Card>? get myCards {
    final h = hole;
    final t = table;
    if (h == null || t == null || h.handNumber != t.handNumber) return null;
    return h.cards;
  }

  /// Sièges des joueurs qui regardent leurs cartes en ce moment.
  Set<int> get looking {
    final l = lookingState;
    return l != null && l.handNumber == table?.handNumber ? l.seats : const {};
  }

  /// Applique un message de l'hôte. Renvoie `null` pour les messages qui ne
  /// touchent pas le modèle (`PONG`…). Lève une [FormatException] si le
  /// contenu est invalide.
  ModelChange? apply(ProtocolMessage message) {
    final json = message.payload;
    switch (message.type) {
      case MessageType.joinAck:
        final ack = JoinAckPayload.fromJson(json);
        if (playerId != null && playerId != ack.playerId) reset();
        playerId = ack.playerId;
        joinAck = ack;
        return ModelChange(message.type, ack);
      case MessageType.lobbyState:
        final state = LobbyStatePayload.fromJson(json);
        lobby = state;
        styles = {
          for (final MapEntry(:key, :value) in styles.entries)
            if (!state.players.any((p) => p.id == key)) key: value,
          for (final p in state.players) p.id: ?p.style,
        };
        return ModelChange(message.type, state);
      case MessageType.startGame:
        final start = StartGamePayload.fromJson(json);
        if (game?.gameNumber != start.gameNumber) {
          table = null;
          hole = null;
          request = null;
          showdown = null;
          handResult = null;
          gameOver = null;
          lookingState = null;
          gestures = const {};
        }
        game = start;
        return ModelChange(message.type, start);
      case MessageType.tableState:
        final state = TableStatePayload.fromJson(json);
        final previous = table;
        final animate =
            previous != null && state.stateVersion == previous.stateVersion + 1;
        if (!animate) snaps++;
        table = state;
        // La partie a repris : un joueur a eu une nouvelle chance.
        if (!state.isOver) gameOver = null;
        final pending = request;
        if (pending != null &&
            (pending.handNumber != state.handNumber ||
                state.turn?.seat != pending.seat)) {
          request = null;
        }
        return ModelChange(message.type, state, animate: animate);
      case MessageType.dealPrivate:
        final deal = DealPrivatePayload.fromJson(json);
        hole = deal;
        return ModelChange(message.type, deal);
      case MessageType.actionRequest:
        final req = ActionRequestPayload.fromJson(json);
        request = req;
        return ModelChange(message.type, req);
      case MessageType.showdown:
        final s = ShowdownPayload.fromJson(json);
        showdown = s;
        return ModelChange(message.type, s);
      case MessageType.handResult:
        final r = HandResultPayload.fromJson(json);
        handResult = r;
        return ModelChange(message.type, r);
      case MessageType.looking:
        final l = LookingPayload.fromJson(json);
        lookingState = l;
        return ModelChange(message.type, l);
      case MessageType.gestured:
        final g = GesturedPayload.fromJson(json);
        final gesture = g.gesture;
        if (gesture == null) return null;
        gestures = {
          ...gestures,
          g.seat: (gesture: gesture, serial: ++_gestureCount),
        };
        return ModelChange(message.type, g);
      case MessageType.gameOver:
        final over = GameOverPayload.fromJson(json);
        gameOver = over;
        request = null;
        return ModelChange(message.type, over);
      case MessageType.error:
        final error = ErrorPayload.fromJson(json);
        lastError = error;
        return ModelChange(message.type, error);
      case MessageType.pong ||
          MessageType.hello ||
          MessageType.join ||
          MessageType.reconnect ||
          MessageType.playerAction ||
          MessageType.leave ||
          MessageType.sitBack ||
          MessageType.look ||
          MessageType.showHand ||
          MessageType.gesture ||
          MessageType.askRebuy ||
          MessageType.setStyle ||
          MessageType.ping:
        return null;
    }
  }

  /// La demande en cours a reçu une réponse (masque la barre d'action en
  /// attendant la confirmation de l'hôte).
  void clearRequest() => request = null;

  /// Oublie tout (nouvelle table).
  void reset() {
    playerId = null;
    joinAck = null;
    lobby = null;
    game = null;
    table = null;
    hole = null;
    request = null;
    showdown = null;
    handResult = null;
    gameOver = null;
    lookingState = null;
    gestures = const {};
    styles = const {};
    lastError = null;
    snaps = 0;
  }
}
