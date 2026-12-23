import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../network/network.dart';
import 'platform_error.dart';

/// Point d'accès créé par le téléphone hôte (Android, `LocalOnlyHotspot`).
final class HotspotInfo {
  /// Crée la description.
  const HotspotInfo({
    required this.ssid,
    required this.password,
    required this.security,
    required this.ip,
  });

  /// Lit la réponse du code natif.
  factory HotspotInfo.fromMap(Map<Object?, Object?> map) {
    String text(String key) {
      final value = map[key];
      if (value is! String || value.isEmpty) {
        throw const PlatformFailure(
          'BAD_REPLY',
          'Réponse inattendue du point d’accès.',
        );
      }
      return value;
    }

    return HotspotInfo(
      ssid: text('ssid'),
      password: text('password'),
      security: WifiSecurity.values.firstWhere(
        (s) => s.wire == map['security'],
        orElse: () => WifiSecurity.wpa2,
      ),
      ip: text('ip'),
    );
  }

  /// Nom du réseau (choisi par le système).
  final String ssid;

  /// Mot de passe (choisi par le système).
  final String password;

  /// Sécurité (WPA2 ou WPA3).
  final WifiSecurity security;

  /// Adresse de l'hôte sur ce réseau.
  final String ip;
}

/// Canal `poker_local/hotspot`.
class HotspotChannel {
  /// Crée le canal.
  /// [android] remplace la détection de la plateforme (tests).
  HotspotChannel({MethodChannel? channel, bool? android})
    : _channel = channel ?? const MethodChannel('poker_local/hotspot'),
      _android = android ?? (!kIsWeb && Platform.isAndroid);

  final MethodChannel _channel;
  final bool _android;
  var _listening = false;

  /// Écoute les notifications du code natif (au premier abonnement).
  void _listen() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stopped') _stopped.add(null);
    });
  }

  final StreamController<void> _stopped = StreamController<void>.broadcast();

  /// Messages des erreurs natives.
  static const messages = {
    'PERMISSION_DENIED':
        'Autorisation refusée : le point d’accès a besoin de l’accès aux '
        'appareils Wi-Fi à proximité (ou à la localisation).',
    'LOCATION_DISABLED':
        'Activez la localisation du téléphone : Android l’exige pour créer '
        'un point d’accès.',
    'INCOMPATIBLE_MODE':
        'Désactivez d’abord le partage de connexion du téléphone, puis '
        'réessayez.',
    'NO_CHANNEL': 'Aucun canal Wi-Fi libre. Réessayez dans un instant.',
    'WIFI_OFF': 'Activez le Wi-Fi du téléphone, puis réessayez.',
    'NO_IP':
        'Le point d’accès est créé mais son adresse est introuvable. '
        'Réessayez, ou utilisez le mode « même Wi-Fi ».',
    'GENERIC': 'Le point d’accès n’a pas pu être créé.',
  };

  /// Vrai si la plateforme sait créer un point d'accès.
  bool get isSupported => _android;

  /// Le système a arrêté le point d'accès.
  Stream<void> get stopped {
    _listen();
    return _stopped.stream;
  }

  /// Crée le point d'accès (permissions demandées au besoin).
  Future<HotspotInfo> start() async {
    if (!isSupported) throw PlatformFailure.unsupported;
    try {
      final reply = await _channel.invokeMapMethod<Object?, Object?>('start');
      if (reply == null) {
        throw const PlatformFailure('BAD_REPLY', 'Réponse vide.');
      }
      return HotspotInfo.fromMap(reply);
    } on PlatformException catch (e) {
      throw PlatformFailure.from(e, messages);
    } on MissingPluginException {
      throw PlatformFailure.unsupported;
    }
  }

  /// Arrête le point d'accès.
  Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // Déjà arrêté.
    } on MissingPluginException {
      // Rien à arrêter.
    }
  }
}
