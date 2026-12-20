import 'dart:convert';
import 'dart:typed_data';

import '../crypto/bytes.dart';
import '../util/json_fields.dart';
import 'constants.dart';
import 'error_code.dart';
import 'message_type.dart';

/// Trame refusée, avec le code d'erreur à renvoyer.
final class FrameException implements Exception {
  /// Crée l'erreur.
  const FrameException(this.code, this.detail, {this.peerVersion});

  /// Code d'erreur du protocole.
  final ErrorCode code;

  /// Détail technique (journal, tests).
  final String detail;

  /// Version annoncée par l'autre partie, si elle est connue.
  final int? peerVersion;

  @override
  String toString() => 'FrameException(${code.wire}): $detail';
}

/// Trame WebSocket : un objet JSON dont le format d'enveloppe ne change
/// jamais d'une version à l'autre (on peut toujours lire `v`).
sealed class Frame {
  const Frame({
    required this.version,
    required this.tableId,
    required this.seq,
  });

  /// Version du protocole de l'émetteur.
  final int version;

  /// Table visée.
  final String tableId;

  /// Numéro de séquence dans le sens de la trame.
  final int seq;

  /// Texte JSON de la trame.
  String encode();
}

/// Trame en clair : seulement `HELLO`, et `ERROR` avant la fin de la poignée
/// de main.
final class ClearFrame extends Frame {
  /// Crée une trame en clair.
  const ClearFrame({
    required super.version,
    required super.tableId,
    required super.seq,
    required this.type,
    required this.payload,
  });

  /// Type du message (HELLO ou ERROR).
  final MessageType type;

  /// Contenu du message.
  final JsonMap payload;

  @override
  String encode() => jsonEncode({
    'v': version,
    'tableId': tableId,
    'seq': seq,
    'type': type.wire,
    'payload': payload,
  });
}

/// Trame chiffrée : `ct` contient le message interne chiffré par AES-GCM,
/// suivi de l'étiquette de 16 octets.
final class SealedFrame extends Frame {
  /// Crée une trame chiffrée.
  const SealedFrame({
    required super.version,
    required super.tableId,
    required super.seq,
    required this.ciphertext,
    this.clientPublicKey,
  });

  /// Texte chiffré suivi de l'étiquette d'authentification.
  final Uint8List ciphertext;

  /// Clé publique éphémère du client (première trame du client seulement).
  final Uint8List? clientPublicKey;

  @override
  String encode() => jsonEncode({
    'v': version,
    'tableId': tableId,
    'seq': seq,
    if (clientPublicKey case final cpk?) 'cpk': encodeBase64Url(cpk),
    'ct': encodeBase64Url(ciphertext),
  });
}

/// Lit une trame reçue.
///
/// Vérifie, dans l'ordre : la taille, le JSON, la version (refus poli si elle
/// est hors de [minProtocolVersion]..[maxProtocolVersion]), puis les champs.
/// Lève une [FrameException] en cas de problème.
Frame decodeFrame(Object? data) {
  if (data is! String) {
    throw const FrameException(
      ErrorCode.trameInvalide,
      'trame binaire refusée',
    );
  }
  if (data.length > maxFrameBytes) {
    throw const FrameException(ErrorCode.trameInvalide, 'trame trop grande');
  }
  final JsonMap json;
  try {
    json = asJsonMap(jsonDecode(data), 'Trame');
  } on FormatException catch (e) {
    throw FrameException(
      ErrorCode.trameInvalide,
      'JSON invalide : ${e.message}',
    );
  }
  final v = json['v'];
  if (v is! int) {
    throw const FrameException(ErrorCode.trameInvalide, 'version absente');
  }
  if (v < minProtocolVersion || v > maxProtocolVersion) {
    throw FrameException(
      ErrorCode.versionIncompatible,
      'version $v non prise en charge',
      peerVersion: v,
    );
  }
  try {
    final tableId = json.reqString('tableId', maxLength: 16);
    final seq = json.reqInt('seq', min: 0);
    if (json.containsKey('ct')) {
      final ct = decodeBase64Url(
        json.reqString('ct', maxLength: maxFrameBytes),
      );
      final cpkText = json.optString('cpk', maxLength: 64);
      if (ct.length < 16) {
        throw const FormatException('texte chiffré trop court');
      }
      return SealedFrame(
        version: v,
        tableId: tableId,
        seq: seq,
        ciphertext: ct,
        clientPublicKey: cpkText == null ? null : decodeBase64Url(cpkText),
      );
    }
    final type = MessageType.fromWire(json.reqString('type', maxLength: 32));
    if (type != MessageType.hello && type != MessageType.error) {
      throw FormatException('message ${type.wire} reçu en clair');
    }
    return ClearFrame(
      version: v,
      tableId: tableId,
      seq: seq,
      type: type,
      payload: json.reqMap('payload'),
    );
  } on FormatException catch (e) {
    throw FrameException(ErrorCode.trameInvalide, e.message);
  }
}
