import 'config_error.dart';
import 'json_reader.dart';

/// Une valeur de jeton et sa couleur.
final class ChipDenomination {
  /// Crée une valeur de jeton.
  const ChipDenomination({
    required this.value,
    required this.color,
    required this.nameFr,
  });

  /// Lit une valeur de jeton depuis le JSON.
  factory ChipDenomination.fromJson(Map<String, Object?> json) =>
      ChipDenomination(
        value: readInt(json, 'value'),
        color: readInt(json, 'color'),
        nameFr: readString(json, 'name'),
      );

  /// Valeur du jeton, en jetons fictifs.
  final int value;

  /// Couleur principale au format ARGB 32 bits (`0xFFRRGGBB`), utilisable
  /// directement par l'interface.
  final int color;

  /// Nom de la couleur en français (« rouge »).
  final String nameFr;

  /// Conversion en JSON.
  Map<String, Object?> toJson() => {
    'value': value,
    'color': color,
    'name': nameFr,
  };

  @override
  bool operator ==(Object other) =>
      other is ChipDenomination &&
      other.value == value &&
      other.color == color &&
      other.nameFr == nameFr;

  @override
  int get hashCode => Object.hash(value, color, nameFr);

  @override
  String toString() => '$value ($nameFr)';
}

/// Nombre de jetons d'une valeur donnée.
final class ChipCount {
  /// Crée un comptage.
  const ChipCount(this.denomination, this.count);

  /// Valeur de jeton concernée.
  final ChipDenomination denomination;

  /// Nombre de jetons de cette valeur.
  final int count;

  @override
  bool operator ==(Object other) =>
      other is ChipCount &&
      other.denomination == denomination &&
      other.count == count;

  @override
  int get hashCode => Object.hash(denomination, count);

  @override
  String toString() => '$count × ${denomination.value}';
}

/// Ensemble des valeurs de jetons d'une table.
///
/// Règles de validité :
/// - au moins une valeur, toutes strictement positives et distinctes ;
/// - chaque valeur est un multiple de la plus petite (l'« unité de jeton »).
///
/// Cette dernière règle garantit que tout montant multiple de l'unité se
/// décompose exactement avec l'algorithme glouton de [breakdown].
final class ChipSet {
  /// Crée un ensemble de jetons. Lève une [ConfigError] s'il est invalide.
  factory ChipSet(List<ChipDenomination> denominations) {
    final errors = validationErrors(denominations);
    if (errors.isNotEmpty) throw ConfigError(errors.first);
    final sorted = denominations.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ChipSet._(List.unmodifiable(sorted));
  }

  const ChipSet._(this.denominations);

  /// Lit un ensemble de jetons depuis le JSON.
  factory ChipSet.fromJson(Map<String, Object?> json) => ChipSet([
    for (final item in readList(json, 'denominations'))
      ChipDenomination.fromJson(asMap(item)),
  ]);

  /// Jetons par défaut : 1 blanc, 5 rouge, 25 vert, 100 noir, 500 violet,
  /// 1000 jaune.
  static final ChipSet standard = ChipSet(const [
    ChipDenomination(value: 1, color: 0xFFF5F5F5, nameFr: 'blanc'),
    ChipDenomination(value: 5, color: 0xFFD32F2F, nameFr: 'rouge'),
    ChipDenomination(value: 25, color: 0xFF2E7D32, nameFr: 'vert'),
    ChipDenomination(value: 100, color: 0xFF212121, nameFr: 'noir'),
    ChipDenomination(value: 500, color: 0xFF7B1FA2, nameFr: 'violet'),
    ChipDenomination(value: 1000, color: 0xFFFBC02D, nameFr: 'jaune'),
  ]);

  /// Valeurs triées de la plus grande à la plus petite.
  final List<ChipDenomination> denominations;

  /// Unité de jeton : la plus petite valeur. Tous les montants du jeu
  /// (tapis, blinds, mises, parts de pot) en sont des multiples.
  int get unit => denominations.last.value;

  /// Liste des erreurs de validation (en français) ; vide si tout va bien.
  static List<String> validationErrors(List<ChipDenomination> denominations) {
    if (denominations.isEmpty) {
      return ['Il faut au moins une valeur de jeton.'];
    }
    final errors = <String>[];
    final values = denominations.map((d) => d.value).toList();
    if (values.any((v) => v <= 0)) {
      errors.add('Les valeurs de jetons doivent être strictement positives.');
    }
    if (values.toSet().length != values.length) {
      errors.add('Deux jetons ont la même valeur.');
    }
    if (errors.isEmpty) {
      final smallest = values.reduce((a, b) => a < b ? a : b);
      if (values.any((v) => v % smallest != 0)) {
        errors.add(
          'Chaque valeur de jeton doit être un multiple de la plus '
          'petite ($smallest).',
        );
      }
    }
    return errors;
  }

  /// Décompose [amount] en un minimum de jetons, par l'algorithme glouton :
  /// on prend autant de jetons que possible de la plus grande valeur, puis de
  /// la suivante, etc.
  ///
  /// Pour les séries « canoniques » comme la série par défaut, le glouton
  /// donne le nombre minimal de jetons. Le résultat est trié de la plus grande
  /// valeur à la plus petite et ne contient que des comptes non nuls.
  List<ChipCount> breakdown(int amount) {
    if (amount < 0) {
      throw ArgumentError.value(amount, 'amount', 'Montant négatif');
    }
    if (amount % unit != 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        "Montant non multiple de l'unité de jeton ($unit)",
      );
    }
    final result = <ChipCount>[];
    var rest = amount;
    for (final d in denominations) {
      final count = rest ~/ d.value;
      if (count > 0) {
        result.add(ChipCount(d, count));
        rest -= count * d.value;
      }
    }
    return result;
  }

  /// Nombre total de jetons nécessaires pour représenter [amount].
  int chipCount(int amount) =>
      breakdown(amount).fold(0, (sum, c) => sum + c.count);

  /// Conversion en JSON.
  Map<String, Object?> toJson() => {
    'denominations': [for (final d in denominations) d.toJson()],
  };

  @override
  bool operator ==(Object other) {
    if (other is! ChipSet ||
        other.denominations.length != denominations.length) {
      return false;
    }
    for (var i = 0; i < denominations.length; i++) {
      if (other.denominations[i] != denominations[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(denominations);
}
