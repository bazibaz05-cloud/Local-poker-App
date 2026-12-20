import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:poker_local/network/network.dart';

import 'net_harness.dart';

/// Erreur en clair reçue avant la poignée de main.
Future<ErrorPayload> _clearError(RawPeer peer) async {
  final frame = await peer.nextFrame() as ClearFrame;
  expect(frame.type, MessageType.error);
  expect(frame.seq, 0);
  return ErrorPayload.fromJson(frame.payload);
}

/// Saute le `HELLO` puis renvoie l'erreur reçue après [text].
Future<(ErrorPayload, int?)> _sendAfterHello(RawPeer peer, String text) async {
  await peer.next();
  peer.send(text);
  final error = await _clearError(peer);
  return (error, await peer.closed());
}

void main() {
  late LiveTable table;

  setUp(() async => table = await LiveTable.start());
  tearDown(() => table.stop());

  group('Serveur HTTP', () {
    test('requête ordinaire : 404 sans rien révéler', () async {
      final http = HttpClient();
      addTearDown(http.close);
      for (final path in ['/', webSocketPath]) {
        final request = await http.get('127.0.0.1', table.port, path);
        final response = await request.close();
        expect(response.statusCode, HttpStatus.notFound, reason: path);
        expect(await utf8.decodeStream(response), 'Poker Local');
      }
    });

    test('port occupé : repli sur le suivant, sinon échec clair', () async {
      final occupant = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(occupant.close);
      final other = PokerServer(host: table.host, identity: table.identity);
      addTearDown(other.stop);
      final port = await other.start(
        address: InternetAddress.loopbackIPv4,
        port: occupant.port,
        fallback: const [0],
      );
      expect(port, isNot(occupant.port));
      final third = PokerServer(host: table.host, identity: table.identity);
      await expectLater(
        third.start(
          address: InternetAddress.loopbackIPv4,
          port: occupant.port,
          fallback: const [],
        ),
        throwsA(isA<ServerStartException>()),
      );
    });
  });

  group('Poignée de main', () {
    test("HELLO en clair à l'ouverture, avec la clé de l'hôte", () async {
      final peer = await RawPeer.connect(table.port);
      addTearDown(peer.close);
      final frame = await peer.nextFrame() as ClearFrame;
      expect(frame.type, MessageType.hello);
      expect(frame.version, protocolVersion);
      expect(frame.tableId, 'K7Q2MX');
      final hello = HelloPayload.fromJson(frame.payload);
      expect(hello.hostPublicKey, table.identity.publicKey);
      expect(hello.accepts(protocolVersion), isTrue);
    });

    test('après JOIN, tout est chiffré', () async {
      final session = await RawSession.join(table.port, 'Alice');
      addTearDown(session.peer.close);
      expect(session.ack.type, MessageType.joinAck);
      final lobby = await session.nextOf(MessageType.lobbyState);
      expect(
        LobbyStatePayload.fromJson(lobby.payload).players.single.pseudo,
        'Alice',
      );
      for (final raw in session.peer.received.skip(1)) {
        final text = raw! as String;
        expect(text, isNot(contains('Alice')));
        expect(text, isNot(contains('playerToken')));
        expect(text, isNot(contains('"type"')));
        expect(jsonDecode(text), isA<Map<String, Object?>>());
      }
      expect(table.host.playerIds, ['p1']);
    });

    test('première trame en clair : TRAME_INVALIDE, fermeture 4002', () async {
      final peer = await RawPeer.connect(table.port);
      final (error, code) = await _sendAfterHello(
        peer,
        jsonEncode({
          'v': 1,
          'tableId': 'K7Q2MX',
          'seq': 0,
          'type': 'JOIN',
          'payload': {'pseudo': 'Alice', 'appVersion': appVersion},
        }),
      );
      expect(error.code, ErrorCode.trameInvalide);
      expect(error.fatal, isTrue);
      expect(code, CloseCodes.protocolError);
      expect(table.host.playerIds, isEmpty);
    });

    test('version 2 : VERSION_INCOMPATIBLE, fermeture 4001', () async {
      final peer = await RawPeer.connect(table.port);
      final (error, code) = await _sendAfterHello(
        peer,
        jsonEncode({'v': 2, 'tableId': 'K7Q2MX', 'seq': 1, 'ct': 'AAAA'}),
      );
      expect(error.code, ErrorCode.versionIncompatible);
      expect(error.message, contains('version 1'));
      expect(error.message, contains('version 2'));
      expect(code, CloseCodes.versionIncompatible);
    });

    test('mauvaise table : TABLE_INCONNUE', () async {
      final peer = await RawPeer.connect(table.port);
      final handshake = await ClientHandshake.start(
        hostPublicKey: table.identity.publicKey,
        tableId: 'ZZZZZZ',
      );
      final frame = handshake.channel.seal(
        MessageType.join,
        jsonEncode(JoinPayload(pseudo: 'Alice').toJson()),
        clientPublicKey: handshake.clientPublicKey,
      );
      final (error, code) = await _sendAfterHello(peer, frame.encode());
      expect(error.code, ErrorCode.tableInconnue);
      expect(code, CloseCodes.protocolError);
    });

    test('connexion enregistrée puis rejouée : REJEU_DETECTE', () async {
      final session = await RawSession.join(table.port, 'Alice');
      addTearDown(session.peer.close);
      final replay = await RawPeer.connect(table.port);
      final (error, code) = await _sendAfterHello(replay, session.firstFrame);
      expect(error.code, ErrorCode.rejeuDetecte);
      expect(code, CloseCodes.protocolError);
      expect(table.host.playerIds, ['p1']);
    });

    test('clé client de petit ordre : DECHIFFREMENT_IMPOSSIBLE', () async {
      final peer = await RawPeer.connect(table.port);
      final frame = SealedFrame(
        version: protocolVersion,
        tableId: 'K7Q2MX',
        seq: 1,
        ciphertext: Uint8List(48),
        clientPublicKey: Uint8List(32),
      );
      final (error, code) = await _sendAfterHello(peer, frame.encode());
      expect(error.code, ErrorCode.dechiffrementImpossible);
      expect(code, CloseCodes.protocolError);
    });

    test('mauvaise clé de chiffrement : DECHIFFREMENT_IMPOSSIBLE', () async {
      final peer = await RawPeer.connect(table.port);
      // Canal établi avec une autre clé d'hôte que la vraie.
      final impostor = await X25519KeyPair.generate();
      final handshake = await ClientHandshake.start(
        hostPublicKey: impostor.publicKey,
        tableId: 'K7Q2MX',
      );
      final frame = handshake.channel.seal(
        MessageType.join,
        jsonEncode(JoinPayload(pseudo: 'Alice').toJson()),
        clientPublicKey: handshake.clientPublicKey,
      );
      final (error, _) = await _sendAfterHello(peer, frame.encode());
      expect(error.code, ErrorCode.dechiffrementImpossible);
    });

    test('poignée de main trop lente : fermeture 4005', () async {
      await table.stop();
      table = await LiveTable.start(
        timings: const HostTimings(
          handshakeTimeout: Duration(milliseconds: 150),
        ),
      );
      final peer = await RawPeer.connect(table.port);
      await peer.next();
      expect(await peer.closed(), CloseCodes.silent);
    });
  });

  group('Session chiffrée', () {
    test('trame rejouée : REJEU_DETECTE chiffré, fermeture', () async {
      final session = await RawSession.join(table.port, 'Alice');
      final ping = session.seal(MessageType.ping, const {'t0': 1});
      session.peer.send(ping);
      expect((await session.nextOf(MessageType.pong)).type, MessageType.pong);
      session.peer.send(ping);
      final error = ErrorPayload.fromJson(
        (await session.nextOf(MessageType.error)).payload,
      );
      expect(error.code, ErrorCode.rejeuDetecte);
      expect(await session.peer.closed(), CloseCodes.protocolError);
      await eventually(
        () => !table.host.isConnected('p1'),
        reason: 'joueur marqué déconnecté',
      );
    });

    test('trame modifiée : DECHIFFREMENT_IMPOSSIBLE', () async {
      final session = await RawSession.join(table.port, 'Alice');
      final json = asJsonMap(
        jsonDecode(session.seal(MessageType.ping, const {'t0': 1})),
      );
      final ct = decodeBase64Url(json['ct']! as String);
      ct[3] ^= 0x01;
      session.peer.send(jsonEncode({...json, 'ct': encodeBase64Url(ct)}));
      final error = ErrorPayload.fromJson(
        (await session.nextOf(MessageType.error)).payload,
      );
      expect(error.code, ErrorCode.dechiffrementImpossible);
      expect(await session.peer.closed(), CloseCodes.protocolError);
    });

    test('trame de plus de 64 Kio : TRAME_INVALIDE', () async {
      final session = await RawSession.join(table.port, 'Alice');
      session.peer.send('x' * (maxFrameBytes + 1));
      final error = ErrorPayload.fromJson(
        (await session.nextOf(MessageType.error)).payload,
      );
      expect(error.code, ErrorCode.trameInvalide);
      expect(await session.peer.closed(), CloseCodes.protocolError);
    });

    test('arrêt du serveur : fermeture 1001', () async {
      final session = await RawSession.join(table.port, 'Alice');
      await table.server.stop();
      expect(await session.peer.closed(), CloseCodes.goingAway);
    });
  });
}
