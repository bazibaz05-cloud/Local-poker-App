import 'dart:convert';

import 'bytes.dart';
import 'key_exchange.dart';

/// Alphabet Crockford base32 (sans I, L, O ni U).
const String _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// Code de vérification de 8 caractères d'une table, à saisir à la main
/// quand le QR code ne peut pas être scanné.
///
/// Il vaut les 40 premiers bits de SHA-256(hostPubKey ‖ tableId), en base32
/// Crockford. Le client le compare à l'empreinte de la clé reçue dans
/// `HELLO` : un faux hôte devrait trouver une clé de même empreinte
/// (2⁴⁰ essais en moyenne) pendant la soirée.
String verificationCode(List<int> hostPublicKey, String tableId) {
  final digest = sha256(concatBytes([hostPublicKey, utf8.encode(tableId)]));
  // 40 bits = 5 octets = 8 caractères de 5 bits.
  var bits = 0;
  for (var i = 0; i < 5; i++) {
    bits = (bits << 8) | digest[i];
  }
  final out = StringBuffer();
  for (var i = 7; i >= 0; i--) {
    out.write(_crockford[(bits >> (i * 5)) & 0x1F]);
  }
  return out.toString();
}

/// Code formaté pour l'affichage : `ABCD-EFGH`.
String formatVerificationCode(String code) =>
    code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

/// Normalise une saisie : majuscules, sans espaces ni tirets, et lettres
/// ambiguës corrigées (O → 0, I et L → 1), comme le prévoit Crockford.
String normalizeVerificationCode(String input) => input
    .toUpperCase()
    .replaceAll(RegExp(r'[\s\-]'), '')
    .replaceAll('O', '0')
    .replaceAll(RegExp('[IL]'), '1');

/// Vrai si la saisie [input] correspond à la clé et à la table.
bool verificationCodeMatches(
  String input,
  List<int> hostPublicKey,
  String tableId,
) {
  final expected = verificationCode(hostPublicKey, tableId);
  final given = normalizeVerificationCode(input);
  return constantTimeEquals(given.codeUnits, expected.codeUnits);
}
