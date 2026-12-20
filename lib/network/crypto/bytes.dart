import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Encode [bytes] en base64url sans remplissage (`=`), format utilisé partout
/// dans le protocole (QR, clés, texte chiffré).
String encodeBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// Décode du base64url, avec ou sans remplissage. Lève une
/// [FormatException] si le texte est invalide.
Uint8List decodeBase64Url(String text) {
  if (text.contains(RegExp(r'[^A-Za-z0-9_\-=]'))) {
    throw const FormatException('base64url invalide');
  }
  return base64Url.decode(base64Url.normalize(text));
}

/// [length] octets aléatoires tirés de [random] (par défaut
/// `Random.secure()`).
Uint8List randomBytes(int length, [Random? random]) {
  final rng = random ?? Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) rng.nextInt(256),
  ]);
}

/// Comparaison en temps constant de deux suites d'octets.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Concatène plusieurs suites d'octets.
Uint8List concatBytes(List<List<int>> parts) {
  final out = BytesBuilder(copy: false);
  for (final p in parts) {
    out.add(p);
  }
  return out.toBytes();
}
