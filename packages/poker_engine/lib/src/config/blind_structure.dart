import 'config_error.dart';
import 'json_reader.dart';

/// Un niveau de blinds : petite et grosse blind.
final class BlindLevel {
  /// Crée un niveau.
  const BlindLevel(this.smallBlind, this.bigBlind);

  /// Lit un niveau depuis le JSON.
  factory BlindLevel.fromJson(Map<String, Object?> json) =>
      BlindLevel(readInt(json, 'sb'), readInt(json, 'bb'));

  /// Montant de la petite blind.
  final int smallBlind;

  /// Montant de la grosse blind (c'est aussi la mise minimale).
  final int bigBlind;

  /// Conversion en JSON.
  Map<String, Object?> toJson() => {'sb': smallBlind, 'bb': bigBlind};

  @override
  bool operator ==(Object other) =>
      other is BlindLevel &&
      other.smallBlind == smallBlind &&
      other.bigBlind == bigBlind;

  @override
  int get hashCode => Object.hash(smallBlind, bigBlind);

  /// Affichage « 10/20 ».
  @override
  String toString() => '$smallBlind/$bigBlind';
}

/// Structure des blinds : la suite des niveaux de la partie.
///
/// Le moteur ne gère pas le temps : c'est l'hôte qui décide quand passer au
/// niveau suivant (voir `Game.scheduleLevel`). Au-delà du dernier niveau, on
/// reste sur le dernier.
final class BlindStructure {
  /// Crée une structure. Lève une [ConfigError] si elle est vide.
  BlindStructure(List<BlindLevel> levels) : levels = List.unmodifiable(levels) {
    if (levels.isEmpty) {
      throw ConfigError(
        'La structure des blinds doit avoir au moins un '
        'niveau.',
      );
    }
  }

  /// Structure à un seul niveau (blinds fixes).
  factory BlindStructure.fixed(BlindLevel level) => BlindStructure([level]);

  /// Lit une structure depuis le JSON.
  factory BlindStructure.fromJson(Map<String, Object?> json) => BlindStructure([
    for (final item in readList(json, 'levels'))
      BlindLevel.fromJson(asMap(item)),
  ]);

  /// Structure par défaut, adaptée à un tapis de départ de 2000.
  static final BlindStructure standard = BlindStructure(const [
    BlindLevel(10, 20),
    BlindLevel(15, 30),
    BlindLevel(25, 50),
    BlindLevel(50, 100),
    BlindLevel(75, 150),
    BlindLevel(100, 200),
    BlindLevel(150, 300),
    BlindLevel(200, 400),
    BlindLevel(300, 600),
    BlindLevel(400, 800),
    BlindLevel(500, 1000),
    BlindLevel(750, 1500),
    BlindLevel(1000, 2000),
    BlindLevel(1500, 3000),
    BlindLevel(2000, 4000),
    BlindLevel(3000, 6000),
    BlindLevel(5000, 10000),
  ]);

  /// Les niveaux, dans l'ordre.
  final List<BlindLevel> levels;

  /// Index du dernier niveau.
  int get lastIndex => levels.length - 1;

  /// Niveau d'index [index], borné au premier et au dernier niveau.
  BlindLevel levelAt(int index) => levels[index.clamp(0, lastIndex)];

  /// Conversion en JSON.
  Map<String, Object?> toJson() => {
    'levels': [for (final l in levels) l.toJson()],
  };

  @override
  bool operator ==(Object other) {
    if (other is! BlindStructure || other.levels.length != levels.length) {
      return false;
    }
    for (var i = 0; i < levels.length; i++) {
      if (other.levels[i] != levels[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(levels);
}
