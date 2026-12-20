import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_settings.dart';
import 'local_store.dart';

/// Stockage persistant de l'appli. Remplacé dans `main` par le vrai
/// stockage (et dans les tests par un [MemoryStore]).
final localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError('localStoreProvider non fourni'),
);

/// Réglages de l'appli.
final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

/// Lit et enregistre les réglages.
final class SettingsController extends Notifier<AppSettings> {
  /// Clé de stockage.
  static const storageKey = 'settings';

  @override
  AppSettings build() {
    final json = readJsonObject(ref.read(localStoreProvider), storageKey);
    return json == null ? const AppSettings() : AppSettings.fromJson(json);
  }

  /// Modifie les réglages et les enregistre.
  void update(AppSettings Function(AppSettings current) change) {
    final next = change(state);
    if (next == state) return;
    state = next;
    unawaited(
      ref.read(localStoreProvider).write(storageKey, jsonEncode(next.toJson())),
    );
  }
}
