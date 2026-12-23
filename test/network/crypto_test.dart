import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' as c;
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_local/network/network.dart';

Uint8List _hex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

String _toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Un hôte et un client reliés par des canaux chiffrés.
Future<(SecureChannel host, SecureChannel client, Uint8List cpk)> _pair({
  String tableId = 'K7Q2MX',
}) async {
  final identity = await X25519KeyPair.generate();
  final handshake = await ClientHandshake.start(
    hostPublicKey: identity.publicKey,
    tableId: tableId,
  );
  final hostChannel = SecureChannel(
    keys: SessionKeys.derive(
      sharedSecret: identity.sharedSecret(handshake.clientPublicKey),
      tableId: tableId,
      clientPublicKey: handshake.clientPublicKey,
      hostPublicKey: identity.publicKey,
    ),
    role: ChannelRole.host,
    tableId: tableId,
  );
  return (hostChannel, handshake.channel, handshake.clientPublicKey);
}

SealedFrame _sealed(String encoded) => decodeFrame(encoded) as SealedFrame;

ChannelException _refused(SecureChannel channel, SealedFrame frame) {
  try {
    channel.open(frame);
  } on ChannelException catch (e) {
    return e;
  }
  fail('trame acceptée');
}

void main() {
  group('Primitives', () {
    test('HKDF-SHA256 : vecteur 1 de la RFC 5869', () {
      final okm = hkdfSha256(
        inputKey: _hex('0b' * 22),
        salt: _hex('000102030405060708090a0b0c'),
        info: _hex('f0f1f2f3f4f5f6f7f8f9'),
        length: 42,
      );
      expect(
        _toHex(okm),
        '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf'
        '34007208d5b887185865',
      );
    });

    test('HKDF synchrone = HKDF du paquet cryptography', () async {
      final ikm = List<int>.generate(32, (i) => i);
      final salt = utf8.encode('poker-local/v1|K7Q2MX');
      final info = List<int>.generate(64, (i) => 255 - i);
      final expected = await c.Hkdf(
        hmac: c.Hmac.sha256(),
        outputLength: 64,
      ).deriveKey(secretKey: c.SecretKey(ikm), nonce: salt, info: info);
      expect(
        hkdfSha256(inputKey: ikm, salt: salt, info: info, length: 64),
        await expected.extractBytes(),
      );
    });

    test('X25519 : vecteur de la RFC 7748', () async {
      final alice = await X25519KeyPair.fromSeed(
        _hex(
          '77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a',
        ),
      );
      final bob = await X25519KeyPair.fromSeed(
        _hex(
          '5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb',
        ),
      );
      expect(
        _toHex(alice.publicKey),
        '8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a',
      );
      expect(
        _toHex(bob.publicKey),
        'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f',
      );
      const shared =
          '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742';
      expect(_toHex(alice.sharedSecret(bob.publicKey)), shared);
      expect(_toHex(bob.sharedSecret(alice.publicKey)), shared);
    });

    test('points de petit ordre refusés (secret nul)', () async {
      final pair = await X25519KeyPair.generate();
      for (final low in [
        '0000000000000000000000000000000000000000000000000000000000000000',
        '0100000000000000000000000000000000000000000000000000000000000000',
        'e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800',
      ]) {
        expect(
          () => pair.sharedSecret(_hex(low)),
          throwsA(isA<CryptoFailure>()),
          reason: low,
        );
      }
      expect(
        () => pair.sharedSecret(Uint8List(31)),
        throwsA(isA<CryptoFailure>()),
      );
    });

    test(
      'clés de session : une par sens, liées à la table et aux clés',
      () async {
        final host = await X25519KeyPair.generate();
        final client = await X25519KeyPair.generate();
        final secret = client.sharedSecret(host.publicKey);
        SessionKeys derive(String table) => SessionKeys.derive(
          sharedSecret: secret,
          tableId: table,
          clientPublicKey: client.publicKey,
          hostPublicKey: host.publicKey,
        );
        final keys = derive('K7Q2MX');
        expect(keys.clientToHost, isNot(keys.hostToClient));
        expect(derive('K7Q2MX').clientToHost, keys.clientToHost);
        expect(derive('AAAAAA').clientToHost, isNot(keys.clientToHost));
      },
    );

    test('nonce : sens sur 4 octets puis seq sur 8 octets', () {
      expect(
        _toHex(SecureChannel.nonceFor(ChannelDirection.hostToClient, 258)),
        '00000002'
        '0000000000000102',
      );
      expect(
        _toHex(
          SecureChannel.nonceFor(ChannelDirection.clientToHost, 0x10000000000),
        ),
        '00000001'
        '0000010000000000',
      );
      expect(
        utf8.decode(
          SecureChannel.associatedData(
            1,
            'K7Q2MX',
            5,
            ChannelDirection.clientToHost,
          ),
        ),
        '1|K7Q2MX|5|1',
      );
    });
  });

  group('Canal chiffré', () {
    test('aller-retour dans les deux sens', () async {
      final (host, client, cpk) = await _pair();
      final first = client.seal(
        MessageType.join,
        jsonEncode({'pseudo': 'Léa'}),
        clientPublicKey: cpk,
      );
      final frame = _sealed(first.encode());
      expect(frame.clientPublicKey, cpk);
      final message = host.open(frame);
      expect(message.type, MessageType.join);
      expect(message.seq, 1);
      expect(message.payload['pseudo'], 'Léa');

      for (var i = 0; i < 3; i++) {
        final reply = host.seal(MessageType.pong, '{"t0":$i,"hostTime":9}');
        expect(client.open(_sealed(reply.encode())).payload['t0'], i);
      }
      expect(host.sentSeq, 3);
      expect(client.receivedSeq, 3);
    });

    test('le texte chiffré ne contient pas le message en clair', () async {
      final (_, client, _) = await _pair();
      final frame = client.seal(
        MessageType.join,
        jsonEncode({'pseudo': 'SECRET'}),
      );
      expect(frame.encode(), isNot(contains('SECRET')));
      expect(frame.encode(), isNot(contains('JOIN')));
    });

    test('texte chiffré altéré : DECHIFFREMENT_IMPOSSIBLE', () async {
      final (host, client, _) = await _pair();
      final frame = client.seal(MessageType.ping, '{"t0":1}');
      for (final index in [0, frame.ciphertext.length - 1]) {
        final tampered = Uint8List.fromList(frame.ciphertext)..[index] ^= 0x80;
        final bad = SealedFrame(
          version: 1,
          tableId: frame.tableId,
          seq: frame.seq,
          ciphertext: tampered,
        );
        expect(_refused(host, bad).code, ErrorCode.dechiffrementImpossible);
      }
      // L'original passe toujours (seq non consommé par les échecs).
      expect(host.open(frame).type, MessageType.ping);
    });

    test('nonce et données associées liés à seq', () async {
      final (host, client, _) = await _pair();
      client.seal(MessageType.ping, '{"t0":1}'); // seq 1, jamais livré
      final second = client.seal(MessageType.ping, '{"t0":2}');
      // La trame n° 2 présentée comme n° 1 : nonce et AAD faux.
      final relabeled = SealedFrame(
        version: 1,
        tableId: second.tableId,
        seq: 1,
        ciphertext: second.ciphertext,
      );
      expect(_refused(host, relabeled).code, ErrorCode.dechiffrementImpossible);
    });

    test('rejeu et trou de séquence : REJEU_DETECTE', () async {
      final (host, client, _) = await _pair();
      final one = client.seal(MessageType.ping, '{"t0":1}');
      host.open(_sealed(one.encode()));
      expect(
        _refused(host, _sealed(one.encode())).code,
        ErrorCode.rejeuDetecte,
      );
      client.seal(MessageType.ping, '{"t0":2}'); // perdue
      final three = client.seal(MessageType.ping, '{"t0":3}');
      expect(_refused(host, three).code, ErrorCode.rejeuDetecte);
    });

    test('mauvaise clé : une autre connexion ne peut pas lire', () async {
      final (host, _, _) = await _pair();
      final (_, otherClient, _) = await _pair();
      final frame = otherClient.seal(MessageType.ping, '{"t0":1}');
      expect(_refused(host, frame).code, ErrorCode.dechiffrementImpossible);
    });

    test("un message ne peut pas être renvoyé à l'expéditeur", () async {
      final (host, client, _) = await _pair();
      final frame = client.seal(MessageType.ping, '{"t0":1}');
      // Le client ne peut pas ouvrir sa propre trame (autre clé, autre sens).
      expect(_refused(client, frame).code, ErrorCode.dechiffrementImpossible);
      expect(
        () => host.seal(MessageType.playerAction, '{}'),
        throwsArgumentError,
      );
    });

    test('table différente : TRAME_INVALIDE', () async {
      final (host, client, _) = await _pair();
      final frame = client.seal(MessageType.ping, '{"t0":1}');
      final moved = SealedFrame(
        version: 1,
        tableId: 'AAAAAA',
        seq: frame.seq,
        ciphertext: frame.ciphertext,
      );
      expect(_refused(host, moved).code, ErrorCode.trameInvalide);
    });
  });

  group('Code de vérification', () {
    final key = List<int>.generate(32, (i) => i);

    test('8 caractères Crockford, stable, lié à la clé et à la table', () {
      final code = verificationCode(key, 'K7Q2MX');
      expect(code, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{8}$')));
      expect(verificationCode(key, 'K7Q2MX'), code);
      expect(verificationCode(key, 'K7Q2MY'), isNot(code));
      expect(verificationCode([...key.take(31), 99], 'K7Q2MX'), isNot(code));
      expect(
        formatVerificationCode(code),
        '${code.substring(0, 4)}-${code.substring(4)}',
      );
    });

    test('valeur fixe : la même sur téléphone et dans un navigateur', () {
      expect(
        verificationCode(List.generate(32, (i) => i), 'K7Q2MX'),
        'SCJ9W7Q7',
      );
    });

    test('saisie tolérante : minuscules, tirets, O pour 0, I ou L pour 1', () {
      expect(normalizeVerificationCode(' ab0o-1il '), 'AB00111');
      final code = verificationCode(key, 'K7Q2MX');
      final typed = formatVerificationCode(code)
          .toLowerCase()
          .replaceAll('0', 'o')
          .replaceAll('1', 'l');
      expect(verificationCodeMatches(typed, key, 'K7Q2MX'), isTrue);
      expect(verificationCodeMatches('ZZZZ-ZZZZ', key, 'K7Q2MX'), isFalse);
    });

    test('base64url sans remplissage', () {
      for (var n = 0; n < 40; n++) {
        final bytes = List<int>.generate(n, (i) => (i * 37) % 256);
        final text = encodeBase64Url(bytes);
        expect(text, isNot(contains('=')));
        expect(decodeBase64Url(text), bytes);
      }
      expect(() => decodeBase64Url('a+b/'), throwsFormatException);
    });
  });
}
