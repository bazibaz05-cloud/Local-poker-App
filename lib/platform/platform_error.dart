import 'package:flutter/services.dart';

/// Échec d'un canal natif, avec un message pour l'utilisateur.
final class PlatformFailure implements Exception {
  /// Crée l'échec.
  const PlatformFailure(this.code, this.messageFr);

  /// Lit une [PlatformException] renvoyée par le code natif.
  factory PlatformFailure.from(
    PlatformException e,
    Map<String, String> messages,
  ) => PlatformFailure(
    e.code,
    messages[e.code] ?? e.message ?? 'Erreur inattendue (${e.code}).',
  );

  /// Fonction absente sur cette plateforme (ou code natif manquant).
  static const unsupported = PlatformFailure(
    'UNSUPPORTED',
    'Fonction indisponible sur cet appareil.',
  );

  /// Code d'erreur natif (`PERMISSION_DENIED`, …).
  final String code;

  /// Message en français.
  final String messageFr;

  @override
  String toString() => 'PlatformFailure($code): $messageFr';
}
