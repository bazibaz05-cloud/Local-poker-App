import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Petit stockage clé-valeur persistant (textes JSON).
///
/// L'appli passe par cette interface plutôt que par `SharedPreferences`
/// directement, pour que les tests utilisent un stockage en mémoire.
abstract interface class LocalStore {
  /// Valeur enregistrée sous [key], ou `null`.
  String? read(String key);

  /// Enregistre [value] sous [key].
  Future<void> write(String key, String value);

  /// Supprime [key].
  Future<void> remove(String key);
}

/// Lit un objet JSON enregistré sous [key] (`null` s'il est absent ou
/// illisible).
Map<String, Object?>? readJsonObject(LocalStore store, String key) {
  final text = store.read(key);
  if (text == null) return null;
  try {
    final value = jsonDecode(text);
    return value is Map<String, Object?> ? value : null;
  } on FormatException {
    return null;
  }
}

/// Stockage réel, adossé à `SharedPreferences` (SharedPreferences sur
/// Android, UserDefaults sur iOS).
final class PrefsStore implements LocalStore {
  /// Crée le stockage.
  PrefsStore(this._prefs);

  final SharedPreferences _prefs;

  /// Ouvre le stockage du téléphone.
  static Future<PrefsStore> open() async =>
      PrefsStore(await SharedPreferences.getInstance());

  @override
  String? read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// Stockage en mémoire (tests, mode démo sur ordinateur).
final class MemoryStore implements LocalStore {
  /// Crée le stockage, éventuellement prérempli.
  MemoryStore([Map<String, String>? initial]) : values = {...?initial};

  /// Contenu.
  final Map<String, String> values;

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}
