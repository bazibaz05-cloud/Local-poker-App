import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../protocol/constants.dart';
import '../protocol/error_code.dart';
import '../protocol/frame.dart';
import '../protocol/message.dart';
import '../protocol/message_type.dart';
import '../util/json_fields.dart';
import 'key_exchange.dart';

/// Rôle d'une extrémité du canal.
enum ChannelRole {
  /// L'hôte (reçoit dans le sens client → hôte).
  host,

  /// Un client.
  client,
}

/// Sens d'une trame, codé sur 4 octets dans le nonce.
enum ChannelDirection {
  /// Client → hôte.
  clientToHost(1),

  /// Hôte → client.
  hostToClient(2);

  const ChannelDirection(this.id);

  /// Valeur dans le nonce et les données associées.
  final int id;
}

/// Trame refusée par le canal, avec le code d'erreur à renvoyer.
final class ChannelException implements Exception {
  /// Crée l'erreur.
  const ChannelException(this.code, this.detail);

  /// Code d'erreur du protocole.
  final ErrorCode code;

  /// Détail technique.
  final String detail;

  @override
  String toString() => 'ChannelException(${code.wire}): $detail';
}

/// Canal chiffré d'une connexion : AES-256-GCM, une clé par sens.
///
/// - nonce (12 octets) = sens sur 4 octets ‖ `seq` sur 8 octets ;
/// - données associées = `v|tableId|seq|sens` ;
/// - `seq` augmente d'exactement 1 par trame dans chaque sens : toute trame
///   rejouée, supprimée ou réordonnée est refusée.
final class SecureChannel {
  /// Crée le canal d'une extrémité.
  SecureChannel({
    required SessionKeys keys,
    required this.role,
    required this.tableId,
    this.version = protocolVersion,
  }) : _sendKey = SecretKeyData(
         role == ChannelRole.host ? keys.hostToClient : keys.clientToHost,
       ),
       _receiveKey = SecretKeyData(
         role == ChannelRole.host ? keys.clientToHost : keys.hostToClient,
       );

  /// Rôle de cette extrémité.
  final ChannelRole role;

  /// Table de la connexion.
  final String tableId;

  /// Version du protocole utilisée.
  final int version;

  final SecretKeyData _sendKey;
  final SecretKeyData _receiveKey;
  static final DartAesGcm _aes = DartAesGcm.with256bits();

  int _sentSeq = 0;
  int _receivedSeq = 0;

  /// Dernier numéro de séquence envoyé.
  int get sentSeq => _sentSeq;

  /// Dernier numéro de séquence reçu et accepté.
  int get receivedSeq => _receivedSeq;

  ChannelDirection get _sendDirection => role == ChannelRole.host
      ? ChannelDirection.hostToClient
      : ChannelDirection.clientToHost;

  ChannelDirection get _receiveDirection => role == ChannelRole.host
      ? ChannelDirection.clientToHost
      : ChannelDirection.hostToClient;

  /// Chiffre un message dont le contenu est déjà encodé en JSON
  /// ([payloadJson]) et renvoie la trame prête à envoyer.
  ///
  /// [clientPublicKey] n'est donné que pour la première trame du client.
  SealedFrame seal(
    MessageType type,
    String payloadJson, {
    Uint8List? clientPublicKey,
  }) {
    final expected = role == ChannelRole.host
        ? MessageDirection.toClient
        : MessageDirection.toHost;
    if (type.direction != expected) {
      throw ArgumentError('${type.wire} ne part pas dans ce sens.');
    }
    final seq = ++_sentSeq;
    // Le contenu est inséré tel quel : il est déjà du JSON valide.
    final inner =
        '{"type":${jsonEncode(type.wire)},"seq":$seq,'
        '"tableId":${jsonEncode(tableId)},"payload":$payloadJson}';
    final box = _aes.encryptSync(
      utf8.encode(inner),
      secretKeyData: _sendKey,
      nonce: nonceFor(_sendDirection, seq),
      aad: associatedData(version, tableId, seq, _sendDirection),
    );
    final ct = Uint8List(box.cipherText.length + box.mac.bytes.length)
      ..setAll(0, box.cipherText)
      ..setAll(box.cipherText.length, box.mac.bytes);
    return SealedFrame(
      version: version,
      tableId: tableId,
      seq: seq,
      ciphertext: ct,
      clientPublicKey: clientPublicKey,
    );
  }

  /// Déchiffre et vérifie une trame reçue.
  ///
  /// Lève [ChannelException] : `REJEU_DETECTE` si `seq` n'est pas le suivant
  /// attendu, `DECHIFFREMENT_IMPOSSIBLE` si l'authentification échoue,
  /// `TRAME_INVALIDE` si le message interne est incohérent.
  ProtocolMessage open(SealedFrame frame) {
    if (frame.version != version || frame.tableId != tableId) {
      throw const ChannelException(
        ErrorCode.trameInvalide,
        'version ou table différente de la connexion',
      );
    }
    if (frame.seq != _receivedSeq + 1) {
      throw ChannelException(
        ErrorCode.rejeuDetecte,
        'seq ${frame.seq} reçu, ${_receivedSeq + 1} attendu',
      );
    }
    final ct = frame.ciphertext;
    final List<int> clear;
    try {
      clear = _aes.decryptSync(
        SecretBox(
          Uint8List.sublistView(ct, 0, ct.length - 16),
          nonce: nonceFor(_receiveDirection, frame.seq),
          mac: Mac(Uint8List.sublistView(ct, ct.length - 16)),
        ),
        secretKeyData: _receiveKey,
        aad: associatedData(version, tableId, frame.seq, _receiveDirection),
      );
    } on SecretBoxAuthenticationError {
      throw const ChannelException(
        ErrorCode.dechiffrementImpossible,
        'étiquette GCM invalide',
      );
    }
    final ProtocolMessage message;
    try {
      message = ProtocolMessage.fromJson(
        asJsonMap(jsonDecode(utf8.decode(clear)), 'Message'),
      );
    } on FormatException catch (e) {
      throw ChannelException(ErrorCode.trameInvalide, e.message);
    }
    if (message.seq != frame.seq || message.tableId != tableId) {
      throw const ChannelException(
        ErrorCode.trameInvalide,
        'seq ou table du message interne différents de l\'enveloppe',
      );
    }
    final expected = role == ChannelRole.host
        ? MessageDirection.toHost
        : MessageDirection.toClient;
    if (message.type.direction != expected) {
      throw ChannelException(
        ErrorCode.trameInvalide,
        '${message.type.wire} ne vient pas de ce côté',
      );
    }
    _receivedSeq = frame.seq;
    return message;
  }

  /// Nonce AES-GCM : sens (4 octets) ‖ seq (8 octets), gros-boutiste.
  static Uint8List nonceFor(ChannelDirection direction, int seq) {
    final data = ByteData(12)
      ..setUint32(0, direction.id)
      ..setUint32(4, (seq >> 32) & 0xFFFFFFFF)
      ..setUint32(8, seq & 0xFFFFFFFF);
    return data.buffer.asUint8List();
  }

  /// Données associées : `v|tableId|seq|sens`.
  static Uint8List associatedData(
    int version,
    String tableId,
    int seq,
    ChannelDirection direction,
  ) => utf8.encode('$version|$tableId|$seq|${direction.id}');
}

/// Clés et canal d'une connexion côté client, après la poignée de main.
final class ClientHandshake {
  ClientHandshake._(this.channel, this.clientPublicKey);

  /// Prépare la poignée de main d'un client : nouvelle paire éphémère,
  /// secret partagé avec [hostPublicKey], dérivation des clés.
  ///
  /// Lève [CryptoFailure] si la clé de l'hôte est invalide.
  static Future<ClientHandshake> start({
    required List<int> hostPublicKey,
    required String tableId,
  }) async {
    final pair = await X25519KeyPair.generate();
    final secret = pair.sharedSecret(hostPublicKey);
    final keys = SessionKeys.derive(
      sharedSecret: secret,
      tableId: tableId,
      clientPublicKey: pair.publicKey,
      hostPublicKey: hostPublicKey,
    );
    return ClientHandshake._(
      SecureChannel(keys: keys, role: ChannelRole.client, tableId: tableId),
      pair.publicKey,
    );
  }

  /// Canal chiffré prêt à l'emploi.
  final SecureChannel channel;

  /// Clé publique éphémère à joindre à la première trame (`cpk`).
  final Uint8List clientPublicKey;
}
