import 'dart:convert';
import 'dart:math';

import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/network/network.dart';

/// Message envoyé par l'hôte à une connexion factice.
final class Sent {
  /// Crée l'enregistrement.
  Sent(this.type, this.payload, this.raw);

  /// Type du message.
  final MessageType type;

  /// Contenu décodé.
  final JsonMap payload;

  /// Texte JSON tel qu'envoyé.
  final String raw;
}

/// Connexion en mémoire : enregistre tout ce que l'hôte envoie.
final class FakeLink implements HostLink {
  /// Crée la connexion.
  FakeLink(this.name);

  /// Nom pour les messages d'échec.
  final String name;

  /// Messages reçus de l'hôte, dans l'ordre.
  final List<Sent> sent = [];

  /// Code de fermeture, si l'hôte a fermé.
  int? closeCode;

  @override
  void send(MessageType type, String payloadJson) =>
      sent.add(Sent(type, asJsonMap(jsonDecode(payloadJson)), payloadJson));

  @override
  void close(int code, String reason) => closeCode ??= code;

  /// Vrai si l'hôte a fermé la connexion.
  bool get closed => closeCode != null;

  /// Types reçus, dans l'ordre.
  List<MessageType> get types => [for (final s in sent) s.type];

  /// Contenus reçus d'un type.
  List<JsonMap> of(MessageType type) => [
    for (final s in sent)
      if (s.type == type) s.payload,
  ];

  /// Dernier contenu d'un type.
  JsonMap? last(MessageType type) {
    final all = of(type);
    return all.isEmpty ? null : all.last;
  }

  /// Dernière demande d'action reçue.
  ActionRequestPayload? get lastRequest {
    final json = last(MessageType.actionRequest);
    return json == null ? null : ActionRequestPayload.fromJson(json);
  }

  /// Dernier instantané reçu.
  TableStatePayload? get lastTable {
    final json = last(MessageType.tableState);
    return json == null ? null : TableStatePayload.fromJson(json);
  }

  /// Dernier état du salon.
  LobbyStatePayload? get lastLobby {
    final json = last(MessageType.lobbyState);
    return json == null ? null : LobbyStatePayload.fromJson(json);
  }

  /// Erreurs reçues.
  List<ErrorPayload> get errors => [
    for (final e in of(MessageType.error)) ErrorPayload.fromJson(e),
  ];

  /// Événements de tous les instantanés reçus.
  List<TableEvent> get events => [
    for (final t in of(MessageType.tableState))
      ...TableStatePayload.fromJson(t).events,
  ];

  /// Oublie les messages reçus.
  void clear() => sent.clear();
}

/// Minuteurs par défaut, sans fermeture pour silence : les tests qui ne
/// portent pas sur le heartbeat n'ont pas à envoyer de PING.
const HostTimings quietTimings = HostTimings(
  heartbeatTimeout: Duration(days: 1),
);

/// Hôte piloté par une horloge manuelle et des connexions en mémoire.
final class HostHarness {
  /// Crée l'hôte.
  HostHarness({
    TableConfig? config,
    HostTimings timings = quietTimings,
    DeckFactory? deckFactory,
    int seed = 1,
  }) {
    host = TableHost(
      tableId: 'K7Q2MX',
      config: config ?? TableConfig(),
      clock: clock,
      timings: timings,
      random: Random(seed),
      deckFactory: deckFactory,
    );
  }

  /// Horloge de l'hôte.
  final ManualClock clock = ManualClock();

  /// Table testée.
  late final TableHost host;

  /// Connexion actuelle de chaque pseudo.
  final Map<String, FakeLink> links = {};

  /// Identifiant de chaque pseudo.
  final Map<String, String> ids = {};

  /// Jeton de chaque pseudo.
  final Map<String, String> tokens = {};

  /// Ouvre une connexion (sans message).
  FakeLink open(String name) {
    final link = FakeLink(name);
    host.attach(link);
    return link;
  }

  /// Envoie un message à l'hôte sur [link].
  void sendOn(FakeLink link, MessageType type, JsonMap payload) => host.handle(
    link,
    ProtocolMessage(
      type: type,
      seq: 0,
      tableId: host.tableId,
      payload: payload,
    ),
  );

  /// Envoie un message de la part de [pseudo].
  void send(String pseudo, MessageType type, [JsonMap payload = const {}]) =>
      sendOn(links[pseudo]!, type, payload);

  /// Rejoint le salon sous [pseudo].
  FakeLink join(String pseudo) {
    final link = open(pseudo);
    sendOn(link, MessageType.join, JoinPayload(pseudo: pseudo).toJson());
    final ack = link.last(MessageType.joinAck);
    if (ack != null) {
      final payload = JoinAckPayload.fromJson(ack);
      ids[pseudo] = payload.playerId;
      tokens[pseudo] = payload.playerToken;
      links[pseudo] = link;
    }
    return link;
  }

  /// Se reconnecte sur une nouvelle connexion.
  FakeLink reconnect(String pseudo, {String? token, int lastVersion = 0}) {
    final link = open(pseudo);
    sendOn(
      link,
      MessageType.reconnect,
      ReconnectPayload(
        playerToken: token ?? tokens[pseudo]!,
        lastStateVersion: lastVersion,
      ).toJson(),
    );
    if (link.last(MessageType.joinAck) != null) links[pseudo] = link;
    return link;
  }

  /// Lance la partie et attend la première main.
  void start() {
    host.startGame();
    clock.advance(host.timings.gameStartDelay);
  }

  /// Siège de [pseudo].
  int seatOf(String pseudo) => host.game!.seatOf(ids[pseudo]!)!;

  /// Pseudo du joueur qui doit parler.
  String get toAct {
    final seat = host.game!.hand!.toActSeat;
    return ids.entries
        .firstWhere((e) => host.game!.seatOf(e.value) == seat)
        .key;
  }

  /// Pseudo qui ne doit pas parler (tête-à-tête).
  String get other => ids.keys.firstWhere((p) => p != toAct);

  /// Joue [action] pour [pseudo], en répondant à sa dernière demande.
  void act(String pseudo, PlayerAction action, {int? requestId, int? hand}) {
    final request = links[pseudo]!.lastRequest;
    send(
      pseudo,
      MessageType.playerAction,
      PlayerActionPayload.fromAction(
        requestId: requestId ?? request!.requestId,
        handNumber: hand ?? request?.handNumber ?? host.game!.handNumber,
        action: action,
      ).toJson(),
    );
  }

  /// Avance l'horloge.
  void advance(Duration d) => clock.advance(d);

  /// Vrai si un joueur doit parler.
  bool get betting => host.game?.hand?.phase == HandPhase.betting;

  /// Avance l'horloge de minuteur en minuteur jusqu'à ce qu'un joueur doive
  /// parler (ou que la partie soit finie).
  void untilBetting() {
    for (var guard = 0; guard < 10000; guard++) {
      if (betting || host.phase != TablePhase.playing) return;
      if (!clock.runNext()) return;
    }
    throw StateError('Aucune demande d\'action.');
  }
}
