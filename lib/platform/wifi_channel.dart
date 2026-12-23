import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../network/network.dart';
import 'platform_error.dart';

/// Canal `poker_local/wifi` : rejoindre le Wi-Fi de l'hôte.
///
/// - Android : `WifiNetworkSpecifier` (le système demande toujours
///   confirmation), puis liaison du processus à ce réseau ;
/// - iOS : `NEHotspotConfiguration` (exige l'entitlement « Hotspot
///   Configuration », donc un compte Apple Developer payant).
class WifiChannel {
  /// Crée le canal.
  /// [android] et [ios] remplacent la détection de la plateforme (tests).
  WifiChannel({MethodChannel? channel, bool? android, bool? ios})
    : _channel = channel ?? const MethodChannel('poker_local/wifi'),
      _android = android ?? (!kIsWeb && Platform.isAndroid),
      _ios = ios ?? (!kIsWeb && Platform.isIOS);

  final MethodChannel _channel;
  final bool _android;
  final bool _ios;
  var _listening = false;

  /// Écoute les notifications du code natif (au premier abonnement).
  void _listen() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'lost') _lost.add(null);
    });
  }

  final StreamController<void> _lost = StreamController<void>.broadcast();

  /// Messages des erreurs natives.
  static const messages = {
    'USER_REJECTED':
        'Connexion au Wi-Fi refusée. Acceptez la demande du système, ou '
        'connectez-vous au Wi-Fi dans les réglages du téléphone.',
    'UNAVAILABLE':
        'Wi-Fi de la table introuvable. Approchez-vous du téléphone hôte, '
        'ou connectez-vous au Wi-Fi dans les réglages.',
    'TIMEOUT': 'Le Wi-Fi de la table ne répond pas.',
    'WIFI_OFF': 'Activez le Wi-Fi du téléphone, puis réessayez.',
    'ENTITLEMENT_MISSING':
        'Cette version de l’appli ne peut pas rejoindre un Wi-Fi '
        'automatiquement. Connectez-vous au Wi-Fi dans les réglages.',
    'LOCAL_NETWORK_DENIED':
        'L’accès au réseau local est refusé. Autorisez-le dans Réglages > '
        'Confidentialité > Réseau local.',
    'GENERIC': 'Impossible de rejoindre le Wi-Fi de la table.',
  };

  /// Vrai si la plateforme sait rejoindre un Wi-Fi par programme.
  bool get isSupported => _android || _ios;

  /// Le réseau rejoint a été perdu (Android).
  Stream<void> get lost {
    _listen();
    return _lost.stream;
  }

  /// Rejoint le Wi-Fi [ssid].
  Future<void> connect({
    required String ssid,
    required String? password,
    required WifiSecurity? security,
  }) async {
    if (!isSupported) throw PlatformFailure.unsupported;
    try {
      await _channel.invokeMethod<void>('connect', {
        'ssid': ssid,
        'password': password,
        'security': (security ?? WifiSecurity.wpa2).wire,
      });
    } on PlatformException catch (e) {
      throw PlatformFailure.from(e, messages);
    } on MissingPluginException {
      throw PlatformFailure.unsupported;
    }
  }

  /// Lie l'appli au Wi-Fi actuel (connexion manuelle), pour que le trafic
  /// ne parte pas par les données mobiles (Android). Sans effet ailleurs.
  Future<bool> bindToCurrentWifi() async {
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('bindToCurrentWifi') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Libère le réseau demandé (fin de partie).
  Future<void> release() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('release');
    } on PlatformException {
      // Rien à libérer.
    } on MissingPluginException {
      // Rien à libérer.
    }
  }
}
