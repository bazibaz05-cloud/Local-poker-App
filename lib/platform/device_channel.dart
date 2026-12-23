import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'browser_page.dart';

/// Mode de sonnerie du téléphone (Android).
enum RingerMode {
  /// Sonnerie normale : les sons de l'appli sont joués.
  normal,

  /// Vibreur : sons coupés.
  vibrate,

  /// Silencieux : sons coupés.
  silent;

  /// Lit la valeur native (`normal`, `vibrate`, `silent`).
  static RingerMode fromWire(Object? value) => switch (value) {
    'vibrate' => vibrate,
    'silent' => silent,
    _ => normal,
  };
}

/// Canal `poker_local/device` : écran allumé et mode de sonnerie.
class DeviceChannel {
  /// Crée le canal.
  DeviceChannel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('poker_local/device');

  final MethodChannel _channel;
  var _listening = false;
  final StreamController<RingerMode> _ringer =
      StreamController<RingerMode>.broadcast();

  /// Changements du mode de sonnerie.
  Stream<RingerMode> get ringerModeChanges {
    if (!_listening) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'ringerModeChanged') {
          _ringer.add(RingerMode.fromWire(call.arguments));
        }
      });
    }
    return _ringer.stream;
  }

  /// Garde l'écran allumé (salon et partie) ou rend la main au système.
  Future<void> keepScreenOn(bool on) async {
    if (kIsWeb) return keepPageAwake(on);
    try {
      await _channel.invokeMethod<void>('keepScreenOn', on);
    } on PlatformException {
      // Sans effet si la plateforme refuse.
    } on MissingPluginException {
      // Plateforme sans code natif (tests, ordinateur).
    }
  }

  /// Mode de sonnerie actuel (toujours « normal » hors Android : sur iOS, la
  /// catégorie audio « ambient » respecte déjà le bouton silencieux).
  Future<RingerMode> ringerMode() async {
    try {
      return RingerMode.fromWire(
        await _channel.invokeMethod<String>('ringerMode'),
      );
    } on PlatformException {
      return RingerMode.normal;
    } on MissingPluginException {
      return RingerMode.normal;
    }
  }
}
