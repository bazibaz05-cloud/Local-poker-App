/// Contenus des messages de session : présentation, entrée, salon,
/// battement de cœur, erreurs.
library;

import 'dart:typed_data';

import 'package:poker_engine/poker_engine.dart';

import '../crypto/bytes.dart';
import '../util/json_fields.dart';
import 'constants.dart' as constants;
import 'constants.dart' show maxProtocolVersion, minProtocolVersion;
import 'engine_wire.dart';
import 'error_code.dart';
import 'player_style.dart';

/// `HELLO` (hôte → client, en clair) : versions acceptées et clé de la table.
final class HelloPayload {
  /// Crée le contenu.
  HelloPayload({
    this.minVersion = minProtocolVersion,
    this.maxVersion = maxProtocolVersion,
    required this.tableId,
    required List<int> hostPublicKey,
  }) : hostPublicKey = Uint8List.fromList(hostPublicKey);

  /// Lit le contenu.
  factory HelloPayload.fromJson(JsonMap json) => HelloPayload(
    minVersion: json.reqInt('minV', min: 0),
    maxVersion: json.reqInt('maxV', min: 0),
    tableId: json.reqString('tableId', maxLength: 16),
    hostPublicKey: decodeBase64Url(json.reqString('hostPubKey', maxLength: 64)),
  );

  /// Plus petite version acceptée par l'hôte.
  final int minVersion;

  /// Plus grande version acceptée par l'hôte.
  final int maxVersion;

  /// Identifiant de la table.
  final String tableId;

  /// Clé publique X25519 de la table.
  final Uint8List hostPublicKey;

  /// Vrai si l'hôte accepte la [version] donnée.
  bool accepts(int version) => version >= minVersion && version <= maxVersion;

  /// Représentation JSON.
  JsonMap toJson() => {
    'minV': minVersion,
    'maxV': maxVersion,
    'tableId': tableId,
    'hostPubKey': encodeBase64Url(hostPublicKey),
  };
}

/// `JOIN` (client → hôte) : demande d'entrée dans le salon.
final class JoinPayload {
  /// Crée le contenu.
  const JoinPayload({
    required this.pseudo,
    this.appVersion = constants.appVersion,
    this.signals = true,
    this.gestures = true,
  });

  /// Lit le contenu.
  factory JoinPayload.fromJson(JsonMap json) => JoinPayload(
    pseudo: json.reqString('pseudo', maxLength: 64),
    appVersion: json.optString('appVersion', maxLength: 32) ?? '?',
    signals: json.optBool('signals'),
    gestures: json.optBool('gestures'),
  );

  /// Pseudo choisi.
  final String pseudo;

  /// Version de l'application du client.
  final String appVersion;

  /// Ce client comprend `LOOKING` (absent des versions 1.0 et 1.1).
  final bool signals;

  /// Ce client comprend `GESTURED`.
  final bool gestures;

  /// Représentation JSON.
  JsonMap toJson() => {
    'pseudo': pseudo,
    'appVersion': appVersion,
    'signals': signals,
    'gestures': gestures,
  };
}

/// `RECONNECT` (client → hôte) : retour d'un joueur inscrit.
final class ReconnectPayload {
  /// Crée le contenu.
  const ReconnectPayload({
    required this.playerToken,
    required this.lastStateVersion,
    this.signals = true,
    this.gestures = true,
  });

  /// Lit le contenu.
  factory ReconnectPayload.fromJson(JsonMap json) => ReconnectPayload(
    playerToken: json.reqString('playerToken', maxLength: 64),
    lastStateVersion: json.reqInt('lastStateVersion', min: 0),
    signals: json.optBool('signals'),
    gestures: json.optBool('gestures'),
  );

  /// Jeton remis par `JOIN_ACK`.
  final String playerToken;

  /// Dernière version d'état reçue (0 si aucune).
  final int lastStateVersion;

  /// Ce client comprend `LOOKING`.
  final bool signals;

  /// Ce client comprend `GESTURED`.
  final bool gestures;

  /// Représentation JSON.
  JsonMap toJson() => {
    'playerToken': playerToken,
    'lastStateVersion': lastStateVersion,
    'signals': signals,
    'gestures': gestures,
  };
}

/// `JOIN_ACK` (hôte → client) : accueil du joueur.
final class JoinAckPayload {
  /// Crée le contenu.
  const JoinAckPayload({
    required this.playerId,
    required this.playerToken,
    required this.reconnected,
    required this.config,
    required this.hostTime,
    this.signals = true,
    this.gestures = true,
    this.rebuys = true,
    this.styles = true,
  });

  /// Lit le contenu.
  factory JoinAckPayload.fromJson(JsonMap json) => JoinAckPayload(
    playerId: json.reqString('playerId', maxLength: 16),
    playerToken: json.reqString('playerToken', maxLength: 64),
    reconnected: json.reqBool('reconnected'),
    config: tableConfigFromWire(json.reqMap('config')),
    hostTime: json.reqInt('hostTime'),
    signals: json.optBool('signals'),
    gestures: json.optBool('gestures'),
    rebuys: json.optBool('rebuys'),
    styles: json.optBool('styles'),
  );

  /// Identifiant du joueur à cette table.
  final String playerId;

  /// Jeton secret de reconnexion (128 bits).
  final String playerToken;

  /// Vrai s'il s'agit d'une reconnexion.
  final bool reconnected;

  /// Configuration de la table (jetons compris).
  final TableConfig config;

  /// Heure de l'hôte à l'envoi (ms).
  final int hostTime;

  /// Cet hôte comprend `LOOK` et `SHOW_HAND`.
  final bool signals;

  /// Cet hôte comprend `GESTURE`.
  final bool gestures;

  /// Cet hôte comprend `ASK_REBUY`.
  final bool rebuys;

  /// Cet hôte comprend `SET_STYLE`.
  final bool styles;

  /// Représentation JSON.
  JsonMap toJson() => {
    'playerId': playerId,
    'playerToken': playerToken,
    'reconnected': reconnected,
    'config': config.toJson(),
    'hostTime': hostTime,
    'signals': signals,
    'gestures': gestures,
    'rebuys': rebuys,
    'styles': styles,
  };
}

/// Phase de la table vue par le salon.
enum TablePhase {
  /// Salon : on attend les joueurs.
  lobby('lobby'),

  /// Partie en cours.
  playing('playing'),

  /// Partie terminée (l'hôte peut relancer).
  over('over');

  const TablePhase(this.wire);

  /// Nom de transport.
  final String wire;

  /// Lit une phase.
  static TablePhase fromWire(String wire) => values.firstWhere(
    (p) => p.wire == wire,
    orElse: () => throw FormatException('Phase de table inconnue : $wire'),
  );
}

/// Joueur listé dans le salon.
final class LobbyPlayer {
  /// Crée la ligne.
  const LobbyPlayer({
    required this.id,
    required this.pseudo,
    required this.connected,
    required this.isHost,
    this.style,
  });

  /// Lit la ligne.
  factory LobbyPlayer.fromJson(Object? item) {
    final json = jsonItem(item);
    return LobbyPlayer(
      id: json.reqString('id', maxLength: 16),
      pseudo: json.reqString('pseudo', maxLength: 64),
      connected: json.reqBool('connected'),
      isHost: json.reqBool('host'),
      style: styleFromWire(json),
    );
  }

  /// Identifiant du joueur.
  final String id;

  /// Pseudo.
  final String pseudo;

  /// Vrai si le joueur est connecté.
  final bool connected;

  /// Vrai s'il s'agit du joueur qui tient l'hôte.
  final bool isHost;

  /// Apparence choisie, `null` s'il garde celle de son siège.
  final PlayerStyle? style;

  /// Représentation JSON.
  JsonMap toJson() => {
    'id': id,
    'pseudo': pseudo,
    'connected': connected,
    'host': isHost,
    'style': ?style?.toJson(),
  };
}

/// `LOBBY_STATE` (hôte → tous) : état du salon.
final class LobbyStatePayload {
  /// Crée le contenu.
  const LobbyStatePayload({
    required this.phase,
    required this.players,
    required this.maxPlayers,
    required this.config,
    required this.canStart,
    required this.hostPlays,
  });

  /// Lit le contenu.
  factory LobbyStatePayload.fromJson(JsonMap json) => LobbyStatePayload(
    phase: json.reqEnum('phase', TablePhase.fromWire),
    players: json.reqList('players', LobbyPlayer.fromJson, maxLength: 16),
    maxPlayers: json.reqInt('maxPlayers', min: 2, max: 8),
    config: tableConfigFromWire(json.reqMap('config')),
    canStart: json.reqBool('canStart'),
    hostPlays: json.reqBool('hostPlays'),
  );

  /// Phase de la table.
  final TablePhase phase;

  /// Joueurs inscrits, dans l'ordre d'arrivée.
  final List<LobbyPlayer> players;

  /// Nombre maximal de joueurs.
  final int maxPlayers;

  /// Configuration de la table.
  final TableConfig config;

  /// Vrai si l'hôte peut lancer la partie.
  final bool canStart;

  /// Vrai si la personne qui tient l'hôte joue aussi.
  final bool hostPlays;

  /// Représentation JSON.
  JsonMap toJson() => {
    'phase': phase.wire,
    'players': [for (final p in players) p.toJson()],
    'maxPlayers': maxPlayers,
    'config': config.toJson(),
    'canStart': canStart,
    'hostPlays': hostPlays,
  };
}

/// `PING` (client → hôte).
final class PingPayload {
  /// Crée le contenu.
  const PingPayload({required this.t0});

  /// Lit le contenu.
  factory PingPayload.fromJson(JsonMap json) =>
      PingPayload(t0: json.reqInt('t0'));

  /// Heure locale du client à l'envoi (ms).
  final int t0;

  /// Représentation JSON.
  JsonMap toJson() => {'t0': t0};
}

/// `PONG` (hôte → client).
final class PongPayload {
  /// Crée le contenu.
  const PongPayload({required this.t0, required this.hostTime});

  /// Lit le contenu.
  factory PongPayload.fromJson(JsonMap json) =>
      PongPayload(t0: json.reqInt('t0'), hostTime: json.reqInt('hostTime'));

  /// Valeur `t0` du `PING`.
  final int t0;

  /// Heure de l'hôte à la réponse (ms).
  final int hostTime;

  /// Représentation JSON.
  JsonMap toJson() => {'t0': t0, 'hostTime': hostTime};
}

/// `ERROR` (hôte → client).
final class ErrorPayload {
  /// Crée le contenu ; le message par défaut est celui du code.
  ErrorPayload({
    required this.code,
    String? message,
    this.fatal = false,
    this.details,
    this.requestId,
  }) : message = message ?? code.messageFr;

  /// Lit le contenu.
  factory ErrorPayload.fromJson(JsonMap json) => ErrorPayload(
    code: ErrorCode.fromWire(json.reqString('code', maxLength: 64)),
    message: json.reqString('message', maxLength: 512),
    fatal: json.optBool('fatal'),
    details: json.optString('details', maxLength: 512),
    requestId: json.optInt('requestId'),
  );

  /// Code d'erreur.
  final ErrorCode code;

  /// Message pour l'utilisateur, en français.
  final String message;

  /// Vrai si l'hôte ferme la connexion juste après.
  final bool fatal;

  /// Précision technique facultative (en français).
  final String? details;

  /// Demande d'action concernée, le cas échéant.
  final int? requestId;

  /// Représentation JSON.
  JsonMap toJson() => {
    'code': code.wire,
    'message': message,
    'fatal': fatal,
    if (details != null) 'details': details,
    if (requestId != null) 'requestId': requestId,
  };
}
