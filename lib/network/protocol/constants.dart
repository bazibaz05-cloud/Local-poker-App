/// Constantes du protocole Poker Local.
library;

/// Version du protocole parlée par cette application.
const int protocolVersion = 1;

/// Plus petite version de protocole acceptée.
const int minProtocolVersion = 1;

/// Plus grande version de protocole acceptée.
const int maxProtocolVersion = 1;

/// Version de l'application, envoyée dans `JOIN` (information seulement).
const String appVersion = '0.3.0';

/// Port d'écoute par défaut de l'hôte.
const int defaultPort = 8765;

/// Ports essayés dans l'ordre si [defaultPort] est occupé.
const List<int> fallbackPorts = [8766, 8767, 8768, 8769, 8770];

/// Chemin HTTP de la connexion WebSocket.
const String webSocketPath = '/poker';

/// Taille maximale d'une trame, en octets (64 Kio).
const int maxFrameBytes = 64 * 1024;

/// Longueur maximale d'un pseudo, en caractères.
const int maxPseudoLength = 12;

/// Codes de fermeture WebSocket utilisés par l'hôte et le client.
abstract final class CloseCodes {
  /// Fermeture normale (départ volontaire, table fermée).
  static const int normal = 1000;

  /// L'hôte s'en va (table fermée).
  static const int goingAway = 1001;

  /// Version de protocole incompatible.
  static const int versionIncompatible = 4001;

  /// Erreur de protocole ou de sécurité (trame invalide, rejeu, chiffrement).
  static const int protocolError = 4002;

  /// Accès refusé (table pleine, partie lancée, pseudo, jeton, exclusion).
  static const int refused = 4003;

  /// Connexion remplacée par une reconnexion du même joueur.
  static const int replaced = 4004;

  /// Plus aucune trame reçue depuis trop longtemps.
  static const int silent = 4005;
}
