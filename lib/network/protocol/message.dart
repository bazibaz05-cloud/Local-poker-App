import '../util/json_fields.dart';
import 'message_type.dart';

/// Message interne du protocole, une fois la trame déchiffrée :
/// `{ "type", "seq", "tableId", "payload" }`.
final class ProtocolMessage {
  /// Crée un message.
  const ProtocolMessage({
    required this.type,
    required this.seq,
    required this.tableId,
    required this.payload,
  });

  /// Lit un message ; lève une [FormatException] s'il est mal formé.
  factory ProtocolMessage.fromJson(JsonMap json) => ProtocolMessage(
    type: MessageType.fromWire(json.reqString('type', maxLength: 32)),
    seq: json.reqInt('seq', min: 0),
    tableId: json.reqString('tableId', maxLength: 16),
    payload: json.reqMap('payload'),
  );

  /// Type du message.
  final MessageType type;

  /// Numéro de séquence (identique à celui de l'enveloppe).
  final int seq;

  /// Identifiant de la table (identique à celui de l'enveloppe).
  final String tableId;

  /// Contenu propre au type.
  final JsonMap payload;

  /// Représentation JSON.
  JsonMap toJson() => {
    'type': type.wire,
    'seq': seq,
    'tableId': tableId,
    'payload': payload,
  };
}
