import 'dart:math';

import '../crypto/bytes.dart';

/// Alphabet des identifiants de table : sans I, L, O, 0 ni 1, pour éviter
/// les confusions à la lecture.
const String tableIdAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// Longueur d'un identifiant de table.
const int tableIdLength = 6;

final RegExp _tableIdPattern = RegExp('^[$tableIdAlphabet]{$tableIdLength}\$');

/// Tire un identifiant de table (6 caractères).
String generateTableId([Random? random]) {
  final rng = random ?? Random.secure();
  return String.fromCharCodes([
    for (var i = 0; i < tableIdLength; i++)
      tableIdAlphabet.codeUnitAt(rng.nextInt(tableIdAlphabet.length)),
  ]);
}

/// Vrai si [id] a le format d'un identifiant de table.
bool isValidTableId(String id) => _tableIdPattern.hasMatch(id);

/// Tire un jeton de joueur de 128 bits (base64url, 22 caractères).
String generatePlayerToken([Random? random]) =>
    encodeBase64Url(randomBytes(16, random));
