import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/network/network.dart';

import 'net_harness.dart';

/// Délais courts pour les tests de reconnexion.
const _fast = ClientTimings(
  pingInterval: Duration(milliseconds: 50),
  reconnect: ReconnectPolicy(
    delays: [Duration(milliseconds: 20), Duration(milliseconds: 50)],
    window: Duration(milliseconds: 600),
  ),
);

/// Socket factice : renvoie ce que le test lui fait recevoir.
final class _FakeSocket implements WireSocket {
  final StreamController<Object?> _incoming = StreamController<Object?>();

  /// Trames envoyées par le client.
  final List<String> sent = [];

  @override
  int? closeCode;

  @override
  Stream<Object?> get frames => _incoming.stream;

  @override
  void send(String text) => sent.add(text);

  @override
  Future<void> close([int? code, String? reason]) async {
    closeCode ??= code;
    unawaited(_incoming.close());
  }

  /// Fait recevoir [text] au client.
  void receive(String text) => _incoming.add(text);
}

/// Horloge réelle décalée de [skewMs] (appli suspendue).
final class _SkewClock implements Clock {
  final SystemClock _inner = SystemClock();

  /// Décalage ajouté à l'heure réelle.
  int skewMs = 0;

  @override
  int nowMs() => _inner.nowMs() + skewMs;

  @override
  ScheduledTask schedule(Duration delay, void Function() callback) =>
      _inner.schedule(delay, callback);

  @override
  ScheduledTask every(Duration period, void Function() callback) =>
      _inner.every(period, callback);
}

ProtocolMessage _message(MessageType type, JsonMap payload) =>
    ProtocolMessage(type: type, seq: 1, tableId: 'K7Q2MX', payload: payload);

TableStatePayload _state(
  int version, {
  int hand = 1,
  int? turnSeat = 0,
  String id = 'p1',
}) => TableStatePayload(
  stateVersion: version,
  gameNumber: 1,
  handNumber: hand,
  street: Street.preflop,
  phase: WirePhase.betting,
  board: const [],
  pots: const [],
  potTotal: 0,
  currentBet: 0,
  buttonSeat: 0,
  smallBlindSeat: 0,
  bigBlindSeat: 1,
  level: const LevelInfo(
    index: 0,
    blinds: BlindLevel(10, 20),
    next: BlindLevel(15, 30),
    pendingIndex: 0,
    endsAt: null,
    remainingMs: null,
  ),
  paused: false,
  isOver: false,
  turn: turnSeat == null
      ? null
      : TurnInfo(
          seat: turnSeat,
          deadline: 1000,
          remainingMs: 1000,
          usingTimeBank: false,
        ),
  nextHandAt: null,
  totalChips: 4000,
  seats: [
    SeatState(
      seat: 0,
      playerId: id,
      pseudo: 'Alice',
      stack: 2000,
      bet: 0,
      status: SeatStatus.active,
      hasCards: true,
      cards: null,
      connected: true,
      absent: false,
      timeBankMs: 0,
    ),
  ],
  events: const [],
);

void main() {
  group('Synchronisation d\'horloge', () {
    test("garde l'échantillon au plus court aller-retour", () {
      final sync = ClockSync(window: 3);
      expect(sync.hasEstimate, isFalse);
      expect(sync.offsetMs, 0);
      sync
        ..addSample(t0: 1000, t1: 1100, hostTime: 5070) // rtt 100, +4020
        ..addSample(t0: 2000, t1: 2010, hostTime: 6005) // rtt 10, +4000
        ..addSample(t0: 3000, t1: 3050, hostTime: 7030); // rtt 50, +4005
      expect(sync.bestRttMs, 10);
      expect(sync.offsetMs, 4000);
      expect(sync.hostTimeAt(10000), 14000);
      expect(sync.remainingMs(14500, 10000), 500);
      expect(sync.remainingMs(13000, 10000), 0);
      // Fenêtre glissante : le meilleur échantillon finit par sortir.
      sync
        ..addSample(t0: 4000, t1: 4040, hostTime: 8022)
        ..addSample(t0: 5000, t1: 5040, hostTime: 9022);
      expect(sync.bestRttMs, 40);
      // Échantillon incohérent ignoré.
      sync.addSample(t0: 10, t1: 5, hostTime: 0);
      expect(sync.bestRttMs, 40);
      sync.reset();
      expect(sync.hasEstimate, isFalse);
    });
  });

  group('Politique de reconnexion', () {
    test('0,5 / 1 / 2 / 3 / 5 s puis 5 s, pendant 2 minutes', () {
      const policy = ReconnectPolicy();
      final delays = [
        for (var i = 0; i < 7; i++) policy.delayBefore(i, Duration.zero),
      ];
      expect(delays.map((d) => d!.inMilliseconds), [
        500,
        1000,
        2000,
        3000,
        5000,
        5000,
        5000,
      ]);
      expect(
        policy.delayBefore(9, const Duration(seconds: 118)),
        const Duration(seconds: 2),
      );
      expect(policy.delayBefore(9, const Duration(minutes: 2)), isNull);
      final quick = policy.scaled(0.1);
      expect(quick.delays.first, const Duration(milliseconds: 50));
      expect(quick.window, const Duration(seconds: 12));
    });
  });

  group('Modèle de table côté client', () {
    test('animation si version +1, sinon instantané direct', () {
      final model = ClientTableModel();
      final first = model.apply(
        _message(MessageType.tableState, _state(5).toJson()),
      )!;
      expect(first.animate, isFalse);
      final next = model.apply(
        _message(MessageType.tableState, _state(6).toJson()),
      )!;
      expect(next.animate, isTrue);
      final jump = model.apply(
        _message(MessageType.tableState, _state(9).toJson()),
      )!;
      expect(jump.animate, isFalse);
      expect(model.snaps, 2);
      expect(model.lastStateVersion, 9);
    });

    test('la demande est oubliée quand la main ou le tour change', () {
      final model = ClientTableModel()
        ..apply(_message(MessageType.tableState, _state(1).toJson()));
      final request = ActionRequestPayload(
        requestId: 3,
        handNumber: 1,
        seat: 0,
        options: ActionOptions(
          canCheck: true,
          callAmount: 0,
          callIsAllIn: false,
          canBet: true,
          canRaise: false,
          minRaiseTo: 20,
          maxRaiseTo: 2000,
          canAllIn: true,
          allInTo: 2000,
          currentBet: 0,
          committed: 0,
          stack: 2000,
          potTotal: 40,
          chipUnit: 1,
        ),
        deadline: 1000,
        remainingMs: 1000,
        timeBankMs: 0,
        usingTimeBank: false,
      );
      model.apply(_message(MessageType.actionRequest, request.toJson()));
      model.apply(_message(MessageType.tableState, _state(2).toJson()));
      expect(model.request, isNotNull);
      model.apply(
        _message(MessageType.tableState, _state(3, turnSeat: 1).toJson()),
      );
      expect(model.request, isNull);
      model
        ..apply(_message(MessageType.actionRequest, request.toJson()))
        ..apply(_message(MessageType.tableState, _state(4, hand: 2).toJson()));
      expect(model.request, isNull);
    });

    test('cartes privées liées à la main en cours', () {
      final model = ClientTableModel()
        ..apply(
          _message(MessageType.joinAck, {
            'playerId': 'p1',
            'playerToken': 'AAAAAAAAAAAAAAAAAAAAAA',
            'reconnected': false,
            'config': TableConfig().toJson(),
            'hostTime': 0,
          }),
        )
        ..apply(_message(MessageType.tableState, _state(1).toJson()))
        ..apply(
          _message(
            MessageType.dealPrivate,
            DealPrivatePayload(
              handNumber: 1,
              cards: [Card.parse('As'), Card.parse('Kd')],
            ).toJson(),
          ),
        );
      expect(model.mySeat, 0);
      expect(model.myCards!.map((c) => c.code), ['As', 'Kd']);
      model.apply(
        _message(MessageType.tableState, _state(2, hand: 2).toJson()),
      );
      expect(model.myCards, isNull);
    });
  });

  group('Client réel contre un vrai serveur', () {
    late LiveTable table;
    final clients = <PokerClient>[];

    PokerClient newClient([ClientTimings timings = _fast]) {
      final client = PokerClient(timings: timings);
      clients.add(client);
      return client;
    }

    setUp(() async => table = await LiveTable.start());
    tearDown(() async {
      for (final c in clients) {
        await c.close();
      }
      clients.clear();
      await table.stop();
    });

    test('rejoindre par QR code : session, salon, heure de l\'hôte', () async {
      final alice = newClient();
      final ack = await alice.join(table.target, 'Alice');
      expect(ack.playerId, 'p1');
      expect(alice.status, ConnectionStatus.connected);
      expect(alice.session!.playerToken, ack.playerToken);
      expect(alice.session!.hostPublicKey, table.identity.publicKey);
      await eventually(
        () => alice.model.lobby?.players.length == 1,
        reason: 'salon reçu',
      );
      await eventually(() => alice.clockSync.hasEstimate, reason: 'PONG reçu');
      expect((alice.hostNow - table.clock.nowMs()).abs(), lessThan(50));
    });

    test('rejoindre par code de vérification tapé à la main', () async {
      final code = formatVerificationCode(
        verificationCode(table.identity.publicKey, table.host.tableId),
      );
      final bob = newClient();
      final ack = await bob.join(
        HostTarget(
          host: '127.0.0.1',
          port: table.port,
          verificationCode: ' ${code.toLowerCase()} ',
        ),
        'Bob',
      );
      expect(ack.playerId, 'p1');
      // La vraie clé est retenue pour les reconnexions.
      expect(bob.session!.hostPublicKey, table.identity.publicKey);
    });

    test("clé de l'hôte différente : refus, rien n'est envoyé", () async {
      final mallory = newClient();
      final fake = Uint8List.fromList(
        List.generate(32, (i) => Random(i).nextInt(256)),
      );
      await expectLater(
        mallory.join(
          HostTarget(
            host: '127.0.0.1',
            port: table.port,
            tableId: table.host.tableId,
            hostPublicKey: fake,
          ),
          'Mallory',
        ),
        throwsA(
          isA<ClientFailure>().having(
            (f) => f.code,
            'code',
            ErrorCode.dechiffrementImpossible,
          ),
        ),
      );
      expect(mallory.status, ConnectionStatus.failed);
      expect(table.host.playerIds, isEmpty);
    });

    test('mauvais code de vérification : refus', () async {
      final client = newClient();
      await expectLater(
        client.join(
          HostTarget(
            host: '127.0.0.1',
            port: table.port,
            verificationCode: '0000-0000',
          ),
          'Eve',
        ),
        throwsA(isA<ClientFailure>()),
      );
      expect(table.host.playerIds, isEmpty);
    });

    test('pseudo déjà pris : échec définitif, sans nouvel essai', () async {
      await newClient().join(table.target, 'Alice');
      final twin = newClient();
      await expectLater(
        twin.join(table.target, 'alice'),
        throwsA(
          isA<ClientFailure>().having(
            (f) => f.code,
            'code',
            ErrorCode.pseudoPris,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(twin.status, ConnectionStatus.failed);
      expect(table.host.playerIds, ['p1']);
    });

    test('hôte en version 2 : message clair, pas de reconnexion', () async {
      final socket = _FakeSocket();
      final client = PokerClient(
        timings: _fast,
        connector: (uri, timeout) async => socket,
      );
      clients.add(client);
      final joining = client.join(table.target, 'Alice');
      await Future<void>.delayed(Duration.zero);
      socket.receive(
        ClearFrame(
          version: protocolVersion,
          tableId: table.host.tableId,
          seq: 0,
          type: MessageType.hello,
          payload: HelloPayload(
            minVersion: 2,
            maxVersion: 2,
            tableId: table.host.tableId,
            hostPublicKey: table.identity.publicKey,
          ).toJson(),
        ).encode(),
      );
      await expectLater(
        joining,
        throwsA(
          isA<ClientFailure>()
              .having((f) => f.code, 'code', ErrorCode.versionIncompatible)
              .having((f) => f.message, 'message', contains('version')),
        ),
      );
      expect(socket.sent, isEmpty);
    });

    test('coupure en pleine main : reconnexion, mêmes cartes', () async {
      final alice = newClient();
      final bob = newClient();
      await alice.join(table.target, 'Alice');
      await bob.join(table.target, 'Bob');
      table.host.startGame();
      await eventually(() => alice.model.myCards != null, reason: 'cartes');
      final cards = alice.model.myCards!.map((c) => c.code).toList();
      final statuses = <ConnectionStatus>[];
      final sub = alice.events.listen((e) {
        if (e is StatusChanged) statuses.add(e.status);
      });
      addTearDown(sub.cancel);
      alice.model.hole = null;
      alice.debugDropConnection();
      await eventually(
        () => alice.reconnections == 1 && alice.model.myCards != null,
        reason: 'reconnexion',
      );
      expect(alice.status, ConnectionStatus.connected);
      expect(
        statuses,
        containsAllInOrder([
          ConnectionStatus.reconnecting,
          ConnectionStatus.connected,
        ]),
      );
      expect(alice.model.myCards!.map((c) => c.code), cards);
      expect(alice.model.joinAck!.reconnected, isTrue);
      expect(table.host.isConnected('p1'), isTrue);
    });

    test(
      "reprise après redémarrage de l'appli (session enregistrée)",
      () async {
        final alice = newClient();
        await alice.join(table.target, 'Alice');
        final saved = jsonEncode(alice.session!.toJson());
        await alice.close();
        await eventually(() => !table.host.isConnected('p1'), reason: 'départ');
        final again = newClient();
        final ack = await again.resume(
          SavedSession.fromJson(asJsonMap(jsonDecode(saved))),
        );
        expect(ack.reconnected, isTrue);
        expect(ack.playerId, 'p1');
        expect(table.host.isConnected('p1'), isTrue);
      },
    );

    test('retour au premier plan après une longue pause : reconnexion '
        'immédiate', () async {
      final clock = _SkewClock();
      final alice = PokerClient(
        clock: clock,
        timings: const ClientTimings(
          pingInterval: Duration(milliseconds: 200),
          silenceTimeout: Duration(seconds: 30),
          reconnect: ReconnectPolicy(
            delays: [Duration(milliseconds: 20)],
            window: Duration(seconds: 5),
          ),
        ),
      );
      clients.add(alice);
      await alice.join(table.target, 'Alice');
      // Connexion vivante : un simple battement, pas de reconnexion.
      alice.onForeground();
      expect(alice.status, ConnectionStatus.connected);
      // Appli suspendue 20 s : le silence dépasse deux battements.
      clock.skewMs += 20000;
      alice.onForeground();
      expect(alice.status, ConnectionStatus.reconnecting);
      await eventually(
        () => alice.status == ConnectionStatus.connected,
        reason: 'reconnexion',
      );
      expect(alice.reconnections, 1);
    });

    test('hôte disparu : abandon à la fin de la fenêtre', () async {
      final alice = newClient();
      await alice.join(table.target, 'Alice');
      await table.server.stop();
      await eventually(
        () => alice.status == ConnectionStatus.reconnecting,
        reason: 'reconnexion tentée',
      );
      await eventually(
        () => alice.status == ConnectionStatus.failed,
        reason: 'abandon',
      );
      expect(alice.failure!.message, contains('ne répond plus'));
    });

    test('exclusion : échec définitif, sans nouvel essai', () async {
      final alice = newClient();
      await alice.join(table.target, 'Alice');
      table.host.kick('p1');
      await eventually(
        () => alice.status == ConnectionStatus.failed,
        reason: 'exclusion reçue',
      );
      expect(alice.failure!.code, ErrorCode.excluParHote);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(alice.status, ConnectionStatus.failed);
      expect(table.host.playerIds, isEmpty);
    });

    test('place reprise depuis un autre téléphone : pas de bagarre', () async {
      final alice = newClient();
      await alice.join(table.target, 'Alice');
      final other = newClient();
      await other.resume(alice.session!);
      await eventually(
        () => alice.status == ConnectionStatus.failed,
        reason: 'ancienne connexion remplacée',
      );
      expect(alice.failure!.message, contains('reprise'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(other.status, ConnectionStatus.connected);
      expect(table.host.isConnected('p1'), isTrue);
    });

    test('action envoyée et appliquée par l\'hôte', () async {
      final alice = newClient();
      final bob = newClient();
      await alice.join(table.target, 'Alice');
      await bob.join(table.target, 'Bob');
      table.host.startGame();
      await eventually(
        () => alice.model.request != null || bob.model.request != null,
        reason: 'demande',
      );
      final actor = alice.model.request != null ? alice : bob;
      final request = actor.model.request!;
      expect(
        actor.sendAction(
          PlayerActionPayload.fromAction(
            requestId: request.requestId,
            handNumber: request.handNumber,
            action: const PlayerAction.fold(),
          ),
        ),
        isTrue,
      );
      expect(actor.model.request, isNull);
      await eventually(
        () => alice.model.handResult != null && bob.model.handResult != null,
        reason: 'résultat',
      );
      expect(alice.model.handResult!.wentToShowdown, isFalse);
    });
  });
}
