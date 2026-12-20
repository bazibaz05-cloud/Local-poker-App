/// Lecture typée et défensive des objets JSON reçus du réseau.
///
/// Toute donnée venant d'un autre téléphone est considérée comme hostile :
/// chaque champ est vérifié, et une erreur lève une [FormatException] au
/// message en français.
library;

/// Objet JSON (clés texte).
typedef JsonMap = Map<String, Object?>;

/// Convertit [value] en objet JSON ou lève une [FormatException].
JsonMap asJsonMap(Object? value, [String what = 'objet']) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    final out = <String, Object?>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) throw FormatException('$what : clé non textuelle');
      out[key] = entry.value;
    }
    return out;
  }
  throw FormatException('$what : objet JSON attendu');
}

/// Lecteur de champs d'un objet JSON.
extension JsonFields on JsonMap {
  /// Entier obligatoire.
  int reqInt(String key, {int? min, int? max}) {
    final value = this[key];
    if (value is! int) {
      throw FormatException('Champ « $key » : entier attendu');
    }
    _checkRange(key, value, min, max);
    return value;
  }

  /// Entier facultatif (absent ou `null`).
  int? optInt(String key, {int? min, int? max}) {
    if (this[key] == null) return null;
    return reqInt(key, min: min, max: max);
  }

  /// Booléen obligatoire.
  bool reqBool(String key) {
    final value = this[key];
    if (value is! bool) {
      throw FormatException('Champ « $key » : booléen attendu');
    }
    return value;
  }

  /// Booléen facultatif, [fallback] s'il est absent.
  bool optBool(String key, {bool fallback = false}) {
    if (this[key] == null) return fallback;
    return reqBool(key);
  }

  /// Texte obligatoire.
  String reqString(String key, {int? maxLength}) {
    final value = this[key];
    if (value is! String) {
      throw FormatException('Champ « $key » : texte attendu');
    }
    if (maxLength != null && value.length > maxLength) {
      throw FormatException('Champ « $key » : texte trop long');
    }
    return value;
  }

  /// Texte facultatif.
  String? optString(String key, {int? maxLength}) {
    if (this[key] == null) return null;
    return reqString(key, maxLength: maxLength);
  }

  /// Objet obligatoire.
  JsonMap reqMap(String key) {
    final value = this[key];
    if (value == null) throw FormatException('Champ « $key » manquant');
    return asJsonMap(value, 'Champ « $key »');
  }

  /// Objet facultatif.
  JsonMap? optMap(String key) {
    if (this[key] == null) return null;
    return reqMap(key);
  }

  /// Liste obligatoire, dont chaque élément est converti par [convert].
  List<T> reqList<T>(
    String key,
    T Function(Object? item) convert, {
    int? maxLength,
  }) {
    final value = this[key];
    if (value is! List) {
      throw FormatException('Champ « $key » : liste attendue');
    }
    if (maxLength != null && value.length > maxLength) {
      throw FormatException('Champ « $key » : liste trop longue');
    }
    return List<T>.unmodifiable(value.map(convert));
  }

  /// Liste facultative (vide si absente).
  List<T> optList<T>(
    String key,
    T Function(Object? item) convert, {
    int? maxLength,
  }) {
    if (this[key] == null) return List<T>.unmodifiable(const []);
    return reqList(key, convert, maxLength: maxLength);
  }

  /// Liste d'entiers.
  List<int> reqIntList(String key, {int? maxLength}) => reqList(key, (item) {
    if (item is! int) {
      throw FormatException('Champ « $key » : entiers attendus');
    }
    return item;
  }, maxLength: maxLength);

  /// Liste de textes.
  List<String> reqStringList(String key, {int? maxLength}) =>
      reqList(key, (item) {
        if (item is! String) {
          throw FormatException('Champ « $key » : textes attendus');
        }
        return item;
      }, maxLength: maxLength);

  /// Valeur d'énumération, lue par son nom de transport.
  T reqEnum<T>(String key, T Function(String wire) parse) {
    final wire = reqString(key, maxLength: 64);
    return parse(wire);
  }

  static void _checkRange(String key, int value, int? min, int? max) {
    if (min != null && value < min) {
      throw FormatException('Champ « $key » : valeur trop petite ($value)');
    }
    if (max != null && value > max) {
      throw FormatException('Champ « $key » : valeur trop grande ($value)');
    }
  }
}

/// Convertit un élément de liste en objet JSON.
JsonMap jsonItem(Object? item) => asJsonMap(item, 'Élément');
