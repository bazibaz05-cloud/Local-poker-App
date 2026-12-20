import 'dart:io';
import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';

/// Réseau sur lequel l'hôte accueille les joueurs.
final class HostNetwork {
  /// Crée la description du réseau.
  const HostNetwork({
    required this.ip,
    this.ssid,
    this.password,
    this.security,
    this.hotspot = false,
  });

  /// Adresse IPv4 de l'hôte sur ce réseau.
  final String ip;

  /// Nom du Wi-Fi à rejoindre (absent en mode « même Wi-Fi »).
  final String? ssid;

  /// Mot de passe du Wi-Fi.
  final String? password;

  /// Sécurité du Wi-Fi.
  final WifiSecurity? security;

  /// Vrai si c'est le point d'accès créé par l'appli (Android).
  final bool hotspot;
}

/// Table hébergée sur ce téléphone : `TableHost` et serveur WebSocket.
final class HostSession {
  HostSession._(
    this.host,
    this.server,
    this.identity,
    this.port,
    this.network,
    this.clock,
  );

  /// Démarre la table et son serveur.
  ///
  /// [loopbackOnly] limite l'écoute à ce téléphone (mode démo).
  static Future<HostSession> start({
    required TableConfig config,
    required HostNetwork network,
    HostTimings timings = const HostTimings(),
    bool loopbackOnly = false,
    void Function(String message)? onLog,
  }) async {
    final clock = SystemClock();
    final host = TableHost(
      tableId: generateTableId(Random.secure()),
      config: config,
      clock: clock,
      timings: timings,
      onLog: onLog,
    );
    final identity = await X25519KeyPair.generate();
    final server = PokerServer(host: host, identity: identity, clock: clock);
    try {
      final port = await server.start(
        address: loopbackOnly
            ? InternetAddress.loopbackIPv4
            : InternetAddress.anyIPv4,
      );
      return HostSession._(host, server, identity, port, network, clock);
    } on Object {
      host.close();
      rethrow;
    }
  }

  /// Table.
  final TableHost host;

  /// Serveur WebSocket.
  final PokerServer server;

  /// Identité de l'hôte pour cette table.
  final X25519KeyPair identity;

  /// Port réellement ouvert.
  final int port;

  /// Réseau d'accueil.
  final HostNetwork network;

  /// Horloge de la table : les échéances (`deadline`, `endsAt`) sont
  /// exprimées dans son repère.
  final Clock clock;

  /// Temps restant avant l'échéance [deadline] de la table.
  int remainingMs(int deadline) => deadline - clock.nowMs();

  /// Contenu du QR code.
  JoinInfo get joinInfo => JoinInfo(
    ssid: network.ssid,
    password: network.ssid == null ? null : network.password,
    security: network.ssid == null ? null : network.security,
    ip: network.ip,
    port: port,
    tableId: host.tableId,
    hostPublicKey: identity.publicKey,
  );

  /// Code de vérification affiché pour la saisie manuelle (`ABCD-EFGH`).
  String get verificationText => formatVerificationCode(
    verificationCode(identity.publicKey, host.tableId),
  );

  /// Cible pour l'interface de l'hôte-joueur (boucle locale, décision D10).
  HostTarget get loopbackTarget => HostTarget(
    host: InternetAddress.loopbackIPv4.address,
    port: port,
    tableId: host.tableId,
    hostPublicKey: identity.publicKey,
  );

  /// Ferme le serveur et la table.
  Future<void> close() async {
    await server.stop();
    host.close();
  }
}
