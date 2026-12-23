import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/network/network.dart';

/// Encode puis relit [json] comme le ferait le réseau.
JsonMap _wire(JsonMap json) => asJsonMap(jsonDecode(jsonEncode(json)));

final List<int> _key = List<int>.generate(32, (i) => i * 7 % 256);

void main() {
  group('Messages : aller-retour JSON', () {
    test('HELLO, JOIN, RECONNECT, JOIN_ACK', () {
      final hello = HelloPayload.fromJson(
        _wire(HelloPayload(tableId: 'K7Q2MX', hostPublicKey: _key).toJson()),
      );
      expect(hello.tableId, 'K7Q2MX');
      expect(hello.hostPublicKey, _key);
      expect(hello.accepts(protocolVersion), isTrue);
      expect(hello.accepts(protocolVersion + 1), isFalse);

      final join = JoinPayload.fromJson(
        _wire(const JoinPayload(pseudo: 'Zoé').toJson()),
      );
      expect(join.pseudo, 'Zoé');
      expect(join.appVersion, appVersion);

      final reconnect = ReconnectPayload.fromJson(
        _wire(
          const ReconnectPayload(
            playerToken: 'abc',
            lastStateVersion: 12,
          ).toJson(),
        ),
      );
      expect(reconnect.playerToken, 'abc');
      expect(reconnect.lastStateVersion, 12);

      final config = TableConfig(
        startingStack: 3000,
        levelDuration: const Duration(minutes: 10),
      );
      final ack = JoinAckPayload.fromJson(
        _wire(
          JoinAckPayload(
            playerId: 'p3',
            playerToken: 'tok',
            reconnected: true,
            config: config,
            hostTime: 1234,
          ).toJson(),
        ),
      );
      expect(ack.playerId, 'p3');
      expect(ack.reconnected, isTrue);
      expect(ack.config, config);
      expect(ack.hostTime, 1234);
    });

    test('LOBBY_STATE, START_GAME, DEAL_PRIVATE', () {
      final lobby = LobbyStatePayload.fromJson(
        _wire(
          LobbyStatePayload(
            phase: TablePhase.lobby,
            players: const [
              LobbyPlayer(id: 'p1', pseudo: 'A', connected: true, isHost: true),
              LobbyPlayer(
                id: 'p2',
                pseudo: 'B',
                connected: false,
                isHost: false,
              ),
            ],
            maxPlayers: 6,
            config: TableConfig(),
            canStart: true,
            hostPlays: true,
          ).toJson(),
        ),
      );
      expect(lobby.players.map((p) => p.pseudo), ['A', 'B']);
      expect(lobby.players[1].connected, isFalse);
      expect(lobby.players[0].isHost, isTrue);
      expect(lobby.maxPlayers, 6);
      expect(lobby.canStart, isTrue);

      final start = StartGamePayload.fromJson(
        _wire(
          StartGamePayload(
            gameNumber: 2,
            config: TableConfig(),
            seats: const [
              SeatAssignment(seat: 0, playerId: 'p2', pseudo: 'B', stack: 2000),
              SeatAssignment(seat: 1, playerId: 'p1', pseudo: 'A', stack: 2000),
            ],
          ).toJson(),
        ),
      );
      expect(start.gameNumber, 2);
      expect(start.seats.map((s) => s.playerId), ['p2', 'p1']);

      final deal = DealPrivatePayload.fromJson(
        _wire(
          DealPrivatePayload(
            handNumber: 4,
            cards: Card.parseAll('As Td'),
          ).toJson(),
        ),
      );
      expect(deal.cards, Card.parseAll('As Td'));
      expect(
        () => DealPrivatePayload.fromJson({
          'handNumber': 1,
          'cards': ['As'],
        }),
        throwsFormatException,
      );
      expect(
        () => DealPrivatePayload.fromJson({
          'handNumber': 1,
          'cards': ['As', 'As'],
        }),
        throwsFormatException,
      );
    });

    test('TABLE_STATE complet, avec événements', () {
      final state = TableStatePayload(
        stateVersion: 7,
        gameNumber: 1,
        handNumber: 3,
        street: Street.turn,
        phase: WirePhase.betting,
        board: Card.parseAll('Ah Kd 7c 2s'),
        pots: const [
          Pot(amount: 300, eligibleSeats: [0, 1, 2]),
          Pot(amount: 100, eligibleSeats: [1, 2]),
        ],
        potTotal: 440,
        currentBet: 40,
        buttonSeat: 2,
        smallBlindSeat: null,
        bigBlindSeat: 1,
        level: const LevelInfo(
          index: 1,
          blinds: BlindLevel(15, 30),
          next: BlindLevel(25, 50),
          pendingIndex: 1,
          endsAt: 99000,
          remainingMs: null,
        ),
        paused: false,
        isOver: false,
        turn: const TurnInfo(
          seat: 0,
          deadline: 5000,
          remainingMs: 2500,
          usingTimeBank: true,
        ),
        nextHandAt: null,
        totalChips: 6000,
        seats: [
          SeatState(
            seat: 0,
            playerId: 'p1',
            pseudo: 'A',
            stack: 1000,
            bet: 40,
            status: SeatStatus.active,
            hasCards: true,
            cards: null,
            connected: true,
            absent: false,
            timeBankMs: 60000,
          ),
          SeatState(
            seat: 1,
            playerId: 'p2',
            pseudo: 'B',
            stack: 0,
            bet: 0,
            status: SeatStatus.allIn,
            hasCards: true,
            cards: Card.parseAll('Qs Qh'),
            connected: false,
            absent: true,
            timeBankMs: 0,
          ),
        ],
        events: const [
          TableEvent(TableEventType.bet, {'seat': 0, 'added': 40, 'to': 40}),
          TableEvent(TableEventType.pause),
        ],
      );
      final back = TableStatePayload.fromJson(_wire(state.toJson()));
      expect(back.toJson(), state.toJson());
      expect(back.street, Street.turn);
      expect(back.smallBlindSeat, isNull);
      expect(back.seats[1].cards, Card.parseAll('Qs Qh'));
      expect(back.seats[0].cards, isNull);
      expect(back.events.first.seat, 0);
      expect(back.seatOf('p2')!.absent, isTrue);
      expect(back.chipsAccounted, 1440);
    });

    test('un événement de type inconnu est ignoré', () {
      final json = {
        ...TableStatePayload.fromJson(_wire(_minimalState())).toJson(),
        'events': [
          {'t': 'FUTUR_EVENEMENT', 'x': 1},
          {'t': 'FOLD', 'seat': 2},
        ],
      };
      final state = TableStatePayload.fromJson(_wire(json));
      expect(state.events.single.type, TableEventType.fold);
    });

    test('ACTION_REQUEST et PLAYER_ACTION', () {
      const options = ActionOptions(
        canCheck: false,
        callAmount: 20,
        callIsAllIn: false,
        canBet: false,
        canRaise: true,
        minRaiseTo: 80,
        maxRaiseTo: 1980,
        canAllIn: true,
        allInTo: 1980,
        currentBet: 40,
        committed: 20,
        stack: 1960,
        potTotal: 70,
        chipUnit: 5,
      );
      final request = ActionRequestPayload.fromJson(
        _wire(
          const ActionRequestPayload(
            requestId: 9,
            handNumber: 2,
            seat: 3,
            options: options,
            deadline: 40000,
            remainingMs: 30000,
            timeBankMs: 60000,
            usingTimeBank: false,
          ).toJson(),
        ),
      );
      expect(request.toJson(), isNotEmpty);
      expect(request.options.minRaiseTo, 80);
      expect(request.options.kinds, [
        ActionKind.fold,
        ActionKind.call,
        ActionKind.raise,
        ActionKind.allIn,
      ]);

      for (final action in const [
        PlayerAction.fold(),
        PlayerAction.check(),
        PlayerAction.call(),
        PlayerAction.bet(60),
        PlayerAction.raise(120),
        PlayerAction.allIn(),
      ]) {
        final payload = PlayerActionPayload.fromJson(
          _wire(
            PlayerActionPayload.fromAction(
              requestId: 9,
              handNumber: 2,
              action: action,
            ).toJson(),
          ),
        );
        expect(payload.toAction(), action);
        expect(payload.amountMalformed, isFalse);
      }
      expect(
        PlayerActionPayload.fromJson({
          'requestId': 1,
          'handNumber': 1,
          'kind': 'allin',
        }).kind,
        ActionKind.allIn,
      );
      // Montant non entier : signalé, pas d'exception.
      final odd = PlayerActionPayload.fromJson({
        'requestId': 1,
        'handNumber': 1,
        'kind': 'raise',
        'amount': 12.5,
      });
      expect(odd.amountMalformed, isTrue);
      expect(odd.amount, isNull);
      expect(
        () => PlayerActionPayload.fromJson({
          'requestId': 1,
          'handNumber': 1,
          'kind': 'triche',
        }),
        throwsFormatException,
      );
    });

    test('SHOWDOWN, HAND_RESULT, GAME_OVER', () {
      final showdown = ShowdownPayload.fromJson(
        _wire(
          ShowdownPayload(
            handNumber: 5,
            board: Card.parseAll('Ah Kd 7c 2s 9h'),
            hands: [
              ShownHand(
                seat: 1,
                playerId: 'p2',
                cards: Card.parseAll('As Ac'),
                category: HandCategory.trips,
                label: "Brelan d'As",
              ),
            ],
          ).toJson(),
        ),
      );
      expect(showdown.hands.single.category, HandCategory.trips);
      expect(showdown.hands.single.label, "Brelan d'As");

      final result = HandResultPayload.fromJson(
        _wire(
          const HandResultPayload(
            handNumber: 5,
            wentToShowdown: true,
            pots: [
              PotResult(
                index: 1,
                amount: 200,
                shares: [ShareResult(seat: 2, amount: 200)],
                label: 'Quinte au Dix',
              ),
              PotResult(
                index: 0,
                amount: 301,
                shares: [
                  ShareResult(seat: 1, amount: 151),
                  ShareResult(seat: 2, amount: 150),
                ],
                label: null,
              ),
            ],
            stacks: {0: 0, 1: 151, 2: 350},
            eliminated: [Elimination(seat: 0, playerId: 'p1', place: 3)],
            nextHandAt: 12000,
          ).toJson(),
        ),
      );
      expect(result.pots.first.label, 'Quinte au Dix');
      expect(result.pots.last.shares.length, 2);
      expect(result.stacks, {0: 0, 1: 151, 2: 350});
      expect(result.eliminated.single.place, 3);

      final over = GameOverPayload.fromJson(
        _wire(
          const GameOverPayload(
            gameNumber: 1,
            standings: [
              StandingResult(
                playerId: 'p2',
                pseudo: 'B',
                seat: 1,
                stack: 4000,
                place: 1,
              ),
              StandingResult(
                playerId: 'p1',
                pseudo: 'A',
                seat: 0,
                stack: 0,
                place: 2,
              ),
            ],
          ).toJson(),
        ),
      );
      expect(over.standings.first.place, 1);
    });

    test('PING, PONG, ERROR', () {
      expect(
        PingPayload.fromJson(_wire(const PingPayload(t0: 5).toJson())).t0,
        5,
      );
      final pong = PongPayload.fromJson(
        _wire(const PongPayload(t0: 5, hostTime: 90).toJson()),
      );
      expect((pong.t0, pong.hostTime), (5, 90));
      final error = ErrorPayload.fromJson(
        _wire(
          ErrorPayload(
            code: ErrorCode.montantInvalide,
            details: 'trop petit',
            requestId: 4,
          ).toJson(),
        ),
      );
      expect(error.code, ErrorCode.montantInvalide);
      expect(error.message, ErrorCode.montantInvalide.messageFr);
      expect(error.fatal, isFalse);
      expect(error.requestId, 4);
      // Un code inconnu (hôte plus récent) devient ERREUR_INTERNE.
      expect(ErrorCode.fromWire('NOUVEAU_CODE'), ErrorCode.erreurInterne);
    });

    test('chaque type et chaque code a un nom unique', () {
      expect(
        MessageType.values.map((t) => t.wire).toSet().length,
        MessageType.values.length,
      );
      expect(
        ErrorCode.values.map((c) => c.wire).toSet().length,
        ErrorCode.values.length,
      );
      for (final t in MessageType.values) {
        expect(MessageType.fromWire(t.wire), t);
      }
      expect(() => MessageType.fromWire('NOPE'), throwsFormatException);
    });

    test('les champs manquants ou mal typés sont refusés', () {
      expect(() => JoinPayload.fromJson({}), throwsFormatException);
      expect(() => JoinPayload.fromJson({'pseudo': 12}), throwsFormatException);
      expect(
        () => ReconnectPayload.fromJson({
          'playerToken': 'x',
          'lastStateVersion': -1,
        }),
        throwsFormatException,
      );
      expect(
        () => TableStatePayload.fromJson({..._minimalState(), 'board': 'As'}),
        throwsFormatException,
      );
      expect(
        () => TableStatePayload.fromJson({
          ..._minimalState(),
          'board': ['as'],
        }),
        throwsFormatException,
      );
    });
  });

  group('Trames', () {
    test('trame en clair : HELLO', () {
      final frame = decodeFrame(
        ClearFrame(
          version: 1,
          tableId: 'K7Q2MX',
          seq: 0,
          type: MessageType.hello,
          payload: const {'a': 1},
        ).encode(),
      );
      expect(frame, isA<ClearFrame>());
      expect((frame as ClearFrame).type, MessageType.hello);
    });

    test('trame chiffrée avec cpk', () {
      final frame = decodeFrame(
        SealedFrame(
          version: 1,
          tableId: 'K7Q2MX',
          seq: 1,
          ciphertext: Uint8List(20),
          clientPublicKey: Uint8List.fromList(_key),
        ).encode(),
      );
      expect(frame, isA<SealedFrame>());
      expect((frame as SealedFrame).clientPublicKey, _key);
      expect(frame.ciphertext.length, 20);
    });

    FrameException rejected(Object? data) {
      try {
        decodeFrame(data);
      } on FrameException catch (e) {
        return e;
      }
      fail('trame acceptée : $data');
    }

    test('trames malformées', () {
      expect(rejected('pas du json').code, ErrorCode.trameInvalide);
      expect(rejected('[1,2]').code, ErrorCode.trameInvalide);
      expect(
        rejected('{"tableId":"A","seq":1,"ct":"AA"}').code,
        ErrorCode.trameInvalide,
      );
      expect(rejected(<int>[1, 2, 3]).code, ErrorCode.trameInvalide);
      expect(
        rejected('{"v":1,"tableId":"A","seq":-1,"ct":"AAAAAAAAAAAAAAAAAAAAAA"}')
            .code,
        ErrorCode.trameInvalide,
      );
      // Texte chiffré plus court que l'étiquette GCM.
      expect(
        rejected('{"v":1,"tableId":"A","seq":1,"ct":"AAAA"}').code,
        ErrorCode.trameInvalide,
      );
      // Seuls HELLO et ERROR circulent en clair.
      expect(
        rejected(
          '{"v":1,"tableId":"A","seq":1,"type":"PLAYER_ACTION","payload":{}}',
        ).code,
        ErrorCode.trameInvalide,
      );
    });

    test('trame trop grande', () {
      final big = '{"v":1,"pad":"${'x' * maxFrameBytes}"}';
      expect(rejected(big).code, ErrorCode.trameInvalide);
    });

    test('version inconnue : refus poli avec la version de l\'autre', () {
      final e = rejected('{"v":2,"tableId":"A","seq":1,"ct":"…","futur":true}');
      expect(e.code, ErrorCode.versionIncompatible);
      expect(e.peerVersion, 2);
    });
  });

  group('QR code', () {
    JoinInfo sample({
      String? ssid = 'AndroidShare_4821',
      String? pwd = 'x7k2m9q4',
    }) => JoinInfo(
      ssid: ssid,
      password: pwd,
      security: pwd == null ? null : WifiSecurity.wpa2,
      ip: '192.168.43.1',
      port: 8765,
      tableId: 'K7Q2MX',
      hostPublicKey: _key,
    );

    test('adresse de la version navigateur : aller et retour', () {
      final info = sample();
      final uri = info.webUri;
      expect('$uri', startsWith('http://${info.ip}:${info.port}/#'));
      final read = JoinInfo.fromWebUri(Uri.parse('$uri'));
      expect(read.ip, info.ip);
      expect(read.port, info.port);
      expect(read.tableId, info.tableId);
      expect(read.hostPublicKey, info.hostPublicKey);
      expect(read.ssid, isNull);
      for (final bad in ['http://${info.ip}:8765/', '$uri.x', '${uri}AAAA']) {
        expect(
          () => JoinInfo.fromWebUri(Uri.parse(bad)),
          throwsFormatException,
          reason: bad,
        );
      }
    });

    test('QR code du Wi-Fi pour l’appareil photo', () {
      expect(
        sample(ssid: r'Chez "Bob"; \o/', pwd: 'a:b,c;d8').wifiQrText,
        r'WIFI:T:WPA;S:Chez \"Bob\"\; \\o/;P:a\:b\,c\;d8;;',
      );
      expect(sample(ssid: null, pwd: null).wifiQrText, isNull);
    });

    test('aller-retour', () {
      final info = JoinInfo.parse(sample().encode());
      expect(info.ssid, 'AndroidShare_4821');
      expect(info.password, 'x7k2m9q4');
      expect(info.security, WifiSecurity.wpa2);
      expect(info.ip, '192.168.43.1');
      expect(info.port, 8765);
      expect(info.hostPublicKey, _key);
      expect(info.hasWifi, isTrue);
      expect(info.verificationCodeText, hasLength(8));
    });

    test('mode « même Wi-Fi » : ssid, pwd et sec à null', () {
      final info = JoinInfo.parse(sample(ssid: null, pwd: null).encode());
      expect(info.hasWifi, isFalse);
      expect(jsonDecode(info.encode()), containsPair('ssid', null));
    });

    test('contenus invalides', () {
      final valid = asJsonMap(jsonDecode(sample().encode()));
      String with_(String key, Object? value) =>
          jsonEncode({...valid, key: value});
      for (final bad in [
        with_('ip', '192.168.43'),
        with_('ip', '300.1.1.1'),
        with_('ip', 'exemple.fr'),
        with_('port', 0),
        with_('port', 70000),
        with_('tableId', 'k7q2mx'),
        with_('tableId', 'K7Q2M0'),
        with_('hostPubKey', 'AAAA'),
        with_('sec', 'wep'),
        with_('pwd', 'court'),
        jsonEncode({...valid, 'ssid': null}),
        'bonjour',
        '{}',
      ]) {
        expect(() => JoinInfo.parse(bad), throwsFormatException, reason: bad);
      }
    });

    test('QR d\'une autre version', () {
      final json = asJsonMap(jsonDecode(sample().encode()));
      expect(
        () => JoinInfo.parse(jsonEncode({...json, 'v': 2})),
        throwsA(
          isA<JoinInfoVersionException>().having((e) => e.version, 'v', 2),
        ),
      );
    });

    test('identifiants de table et jetons', () {
      final random = Random(3);
      for (var i = 0; i < 100; i++) {
        expect(isValidTableId(generateTableId(random)), isTrue);
      }
      expect(isValidTableId('ABCDE1'), isFalse);
      final token = generatePlayerToken();
      expect(decodeBase64Url(token), hasLength(16));
      expect(generatePlayerToken(), isNot(token));
    });
  });
}

JsonMap _minimalState() => {
  'stateVersion': 1,
  'gameNumber': 1,
  'handNumber': 0,
  'board': <String>[],
  'pots': <Object>[],
  'potTotal': 0,
  'currentBet': 0,
  'level': {'index': 0, 'sb': 10, 'bb': 20, 'pending': 0},
  'paused': false,
  'over': false,
  'totalChips': 0,
  'seats': <Object>[],
  'events': <Object>[],
};
