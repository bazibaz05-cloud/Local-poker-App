import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'bytes.dart';

/// Échec cryptographique (clé invalide, secret nul, déchiffrement…).
final class CryptoFailure implements Exception {
  /// Crée l'erreur.
  const CryptoFailure(this.message);

  /// Description en français.
  final String message;

  @override
  String toString() => 'CryptoFailure: $message';
}

/// Longueur d'une clé X25519, en octets.
const int x25519KeyLength = 32;

/// Paire de clés X25519.
///
/// L'hôte en crée une par table (sa clé publique va dans le QR) ; le client
/// en crée une nouvelle, éphémère, à chaque connexion.
final class X25519KeyPair {
  X25519KeyPair._(this._keyPair, this.publicKey);

  final SimpleKeyPairData _keyPair;

  /// Clé publique (32 octets).
  final Uint8List publicKey;

  static const DartX25519 _algorithm = DartX25519();

  /// Génère une paire à partir d'octets aléatoires sûrs (ou de [random],
  /// uniquement pour des tests reproductibles).
  static Future<X25519KeyPair> generate({Random? random}) =>
      fromSeed(randomBytes(x25519KeyLength, random));

  /// Paire issue d'une clé privée de 32 octets (vecteurs de test).
  static Future<X25519KeyPair> fromSeed(List<int> seed) async {
    if (seed.length != x25519KeyLength) {
      throw const CryptoFailure('Clé privée de longueur invalide.');
    }
    final pair = await _algorithm.newKeyPairFromSeed(seed);
    final data = await pair.extract();
    final pub = await pair.extractPublicKey();
    return X25519KeyPair._(data, Uint8List.fromList(pub.bytes));
  }

  /// Secret partagé X25519 avec la clé publique [remotePublicKey].
  ///
  /// Lève [CryptoFailure] si la clé distante n'a pas 32 octets ou si le
  /// secret est entièrement nul (point de petit ordre : un attaquant
  /// imposerait alors un secret connu).
  Uint8List sharedSecret(List<int> remotePublicKey) {
    if (remotePublicKey.length != x25519KeyLength) {
      throw const CryptoFailure('Clé publique de longueur invalide.');
    }
    final SecretKey secret;
    try {
      secret = _algorithm.sharedSecretSync(
        keyPairData: _keyPair,
        remotePublicKey: SimplePublicKey(
          List<int>.of(remotePublicKey),
          type: KeyPairType.x25519,
        ),
      );
    } on ArgumentError {
      throw const CryptoFailure('Clé publique refusée.');
    }
    final bytes = Uint8List.fromList((secret as SecretKeyData).bytes);
    if (bytes.every((b) => b == 0)) {
      throw const CryptoFailure('Secret partagé nul (clé de petit ordre).');
    }
    return bytes;
  }
}

/// HMAC-SHA256 synchrone.
Uint8List hmacSha256(List<int> key, List<int> data) {
  final mac = const DartHmac(DartSha256()).calculateMacSync(
    data,
    secretKeyData: SecretKeyData(List<int>.of(key)),
    nonce: const [],
  );
  return Uint8List.fromList(mac.bytes);
}

/// SHA-256 synchrone.
Uint8List sha256(List<int> data) =>
    Uint8List.fromList(const DartSha256().hashSync(data).bytes);

/// HKDF-SHA256 (RFC 5869), en version synchrone.
Uint8List hkdfSha256({
  required List<int> inputKey,
  required List<int> salt,
  required List<int> info,
  required int length,
}) {
  if (length <= 0 || length > 255 * 32) {
    throw ArgumentError.value(length, 'length');
  }
  // Extraction : PRK = HMAC(sel, clé d'entrée).
  final prk = hmacSha256(salt.isEmpty ? Uint8List(32) : salt, inputKey);
  // Expansion : T(i) = HMAC(PRK, T(i-1) ‖ info ‖ i).
  final out = BytesBuilder(copy: false);
  var previous = Uint8List(0);
  for (var i = 1; out.length < length; i++) {
    previous = hmacSha256(
      prk,
      concatBytes([
        previous,
        info,
        [i],
      ]),
    );
    out.add(previous);
  }
  return Uint8List.sublistView(out.toBytes(), 0, length);
}

/// Clés de session d'une connexion, une par direction.
final class SessionKeys {
  /// Crée les clés à partir de leurs octets (32 chacune).
  SessionKeys({required this.clientToHost, required this.hostToClient}) {
    if (clientToHost.length != 32 || hostToClient.length != 32) {
      throw ArgumentError('Les clés AES-256 font 32 octets.');
    }
  }

  /// Dérive les clés d'une connexion :
  /// HKDF-SHA256(secret, sel = « poker-local/v1| » + tableId,
  /// info = cpk ‖ hostPubKey) → 64 octets, `k_c2s` puis `k_s2c`.
  factory SessionKeys.derive({
    required List<int> sharedSecret,
    required String tableId,
    required List<int> clientPublicKey,
    required List<int> hostPublicKey,
  }) {
    final okm = hkdfSha256(
      inputKey: sharedSecret,
      salt: utf8.encode('poker-local/v1|$tableId'),
      info: concatBytes([clientPublicKey, hostPublicKey]),
      length: 64,
    );
    return SessionKeys(
      clientToHost: Uint8List.fromList(okm.sublist(0, 32)),
      hostToClient: Uint8List.fromList(okm.sublist(32, 64)),
    );
  }

  /// Clé du sens client → hôte.
  final Uint8List clientToHost;

  /// Clé du sens hôte → client.
  final Uint8List hostToClient;
}
