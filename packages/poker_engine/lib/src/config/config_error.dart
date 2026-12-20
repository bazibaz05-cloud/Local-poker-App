/// Erreur de configuration (jetons, blinds, table), avec un message en
/// français affichable tel quel à l'utilisateur.
final class ConfigError implements Exception {
  /// Crée une erreur de configuration.
  ConfigError(this.message);

  /// Message en français.
  final String message;

  @override
  String toString() => 'ConfigError: $message';
}
