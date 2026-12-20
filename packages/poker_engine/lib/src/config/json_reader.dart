/// Petites fonctions de lecture JSON typée, avec des messages d'erreur clairs.
///
/// Toute donnée qui arrive du réseau est suspecte : une valeur absente ou du
/// mauvais type lève une [FormatException] au lieu d'une erreur de cast.
library;

/// Lit un entier obligatoire.
int readInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is int) return value;
  throw FormatException('Champ "$key" : entier attendu, reçu $value');
}

/// Lit un entier facultatif.
int? readOptionalInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null || value is int) return value as int?;
  throw FormatException('Champ "$key" : entier attendu, reçu $value');
}

/// Lit une chaîne obligatoire.
String readString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('Champ "$key" : texte attendu, reçu $value');
}

/// Lit une liste obligatoire.
List<Object?> readList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is List<Object?>) return value;
  throw FormatException('Champ "$key" : liste attendue, reçu $value');
}

/// Lit un objet obligatoire.
Map<String, Object?> readMap(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is Map<String, Object?>) return value;
  throw FormatException('Champ "$key" : objet attendu, reçu $value');
}

/// Convertit un élément de liste en objet JSON.
Map<String, Object?> asMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw FormatException('Objet attendu, reçu $value');
}
