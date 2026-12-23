import 'blind_structure.dart';
import 'chip_set.dart';
import 'json_reader.dart';

/// Configuration d'une table, choisie par l'hôte à la création.
///
/// Les durées sont de simples données : le moteur ne mesure pas le temps,
/// c'est l'hôte qui s'en charge. Le constructeur n'impose aucune limite (les
/// simulations utilisent par exemple des minuteurs très courts) ; l'interface
/// doit appeler [validate] sur les choix de l'utilisateur.
final class TableConfig {
  /// Crée une configuration (valeurs par défaut : 2000 jetons, 8 joueurs
  /// maximum, structure standard, blinds fixes, 30 s par action, 60 s de
  /// banque de temps, jetons standard).
  TableConfig({
    this.startingStack = 2000,
    this.maxPlayers = maxSeats,
    BlindStructure? blindStructure,
    this.levelDuration,
    this.actionTimeout = const Duration(seconds: 30),
    this.timeBank = const Duration(seconds: 60),
    ChipSet? chipSet,
    this.beginnerDesigns = true,
  }) : blindStructure = blindStructure ?? BlindStructure.standard,
       chipSet = chipSet ?? ChipSet.standard;

  /// Lit une configuration depuis le JSON.
  factory TableConfig.fromJson(Map<String, Object?> json) {
    final levelMs = readOptionalInt(json, 'levelDurationMs');
    return TableConfig(
      startingStack: readInt(json, 'startingStack'),
      maxPlayers: readInt(json, 'maxPlayers'),
      blindStructure: BlindStructure.fromJson(readMap(json, 'blinds')),
      levelDuration: levelMs == null ? null : Duration(milliseconds: levelMs),
      actionTimeout: Duration(milliseconds: readInt(json, 'actionTimeoutMs')),
      timeBank: Duration(milliseconds: readInt(json, 'timeBankMs')),
      chipSet: ChipSet.fromJson(readMap(json, 'chips')),
      // Absent des configurations d'avant ce réglage.
      beginnerDesigns: json['beginnerDesigns'] != false,
    );
  }

  /// Nombre minimal de joueurs pour lancer une partie.
  static const int minPlayers = 2;

  /// Nombre maximal de sièges à une table.
  static const int maxSeats = 8;

  /// Durée minimale et maximale du minuteur d'action proposées à l'utilisateur.
  static const Duration minActionTimeout = Duration(seconds: 10);

  /// Voir [minActionTimeout].
  static const Duration maxActionTimeout = Duration(seconds: 120);

  /// Banque de temps maximale proposée.
  static const Duration maxTimeBank = Duration(minutes: 10);

  /// Durée de niveau minimale et maximale proposées.
  static const Duration minLevelDuration = Duration(minutes: 1);

  /// Voir [minLevelDuration].
  static const Duration maxLevelDuration = Duration(minutes: 120);

  /// Tapis de départ de chaque joueur.
  final int startingStack;

  /// Nombre maximal de joueurs (2 à 8).
  final int maxPlayers;

  /// Structure des blinds.
  final BlindStructure blindStructure;

  /// Durée d'un niveau de blinds, ou `null` si les blinds n'augmentent pas
  /// (on reste alors au premier niveau).
  final Duration? levelDuration;

  /// Temps accordé pour chaque action.
  final Duration actionTimeout;

  /// Banque de temps de chaque joueur pour toute la partie
  /// ([Duration.zero] = désactivée).
  final Duration timeBank;

  /// Valeurs et couleurs des jetons.
  final ChipSet chipSet;

  /// Les joueurs peuvent choisir un design qui aide les débutants. Sans effet
  /// sur les règles.
  final bool beginnerDesigns;

  /// Unité de jeton (plus petite valeur de jeton).
  int get chipUnit => chipSet.unit;

  /// Vrai si les blinds augmentent avec le temps.
  bool get blindsIncrease =>
      levelDuration != null && blindStructure.levels.length > 1;

  /// Vérifie la configuration et renvoie la liste des problèmes, en français
  /// (vide si la configuration est valide).
  List<String> validate() {
    final errors = <String>[];
    final unit = chipUnit;
    if (maxPlayers < minPlayers || maxPlayers > maxSeats) {
      errors.add(
        'Le nombre de joueurs doit être compris entre $minPlayers '
        'et $maxSeats.',
      );
    }
    if (startingStack <= 0) {
      errors.add('Le tapis de départ doit être positif.');
    } else if (startingStack % unit != 0) {
      errors.add(
        'Le tapis de départ doit être un multiple de $unit '
        '(plus petit jeton).',
      );
    }
    for (var i = 0; i < blindStructure.levels.length; i++) {
      final level = blindStructure.levels[i];
      final n = i + 1;
      if (level.smallBlind <= 0 || level.bigBlind <= 0) {
        errors.add('Niveau $n : les blinds doivent être positives.');
      } else if (level.smallBlind > level.bigBlind) {
        errors.add('Niveau $n : la petite blind dépasse la grosse blind.');
      } else if (level.smallBlind % unit != 0 || level.bigBlind % unit != 0) {
        errors.add(
          'Niveau $n : les blinds doivent être des multiples de '
          '$unit (plus petit jeton).',
        );
      }
    }
    if (startingStack <= blindStructure.levels.first.bigBlind) {
      errors.add(
        'Le tapis de départ doit dépasser la grosse blind du premier '
        'niveau.',
      );
    }
    if (actionTimeout < minActionTimeout || actionTimeout > maxActionTimeout) {
      errors.add(
        'Le minuteur d\'action doit être compris entre '
        '${minActionTimeout.inSeconds} et ${maxActionTimeout.inSeconds} '
        'secondes.',
      );
    }
    if (timeBank.isNegative || timeBank > maxTimeBank) {
      errors.add(
        'La banque de temps doit être comprise entre 0 et '
        '${maxTimeBank.inMinutes} minutes.',
      );
    }
    final duration = levelDuration;
    if (duration != null &&
        (duration < minLevelDuration || duration > maxLevelDuration)) {
      errors.add(
        'La durée d\'un niveau doit être comprise entre '
        '${minLevelDuration.inMinutes} et ${maxLevelDuration.inMinutes} '
        'minutes.',
      );
    }
    return errors;
  }

  /// Copie avec certains champs modifiés. Pour supprimer la durée de niveau,
  /// passer `clearLevelDuration: true`.
  TableConfig copyWith({
    int? startingStack,
    int? maxPlayers,
    BlindStructure? blindStructure,
    Duration? levelDuration,
    bool clearLevelDuration = false,
    Duration? actionTimeout,
    Duration? timeBank,
    ChipSet? chipSet,
    bool? beginnerDesigns,
  }) => TableConfig(
    startingStack: startingStack ?? this.startingStack,
    maxPlayers: maxPlayers ?? this.maxPlayers,
    blindStructure: blindStructure ?? this.blindStructure,
    levelDuration: clearLevelDuration
        ? null
        : (levelDuration ?? this.levelDuration),
    actionTimeout: actionTimeout ?? this.actionTimeout,
    timeBank: timeBank ?? this.timeBank,
    chipSet: chipSet ?? this.chipSet,
    beginnerDesigns: beginnerDesigns ?? this.beginnerDesigns,
  );

  /// Conversion en JSON (durées en millisecondes).
  Map<String, Object?> toJson() => {
    'startingStack': startingStack,
    'maxPlayers': maxPlayers,
    'blinds': blindStructure.toJson(),
    'levelDurationMs': levelDuration?.inMilliseconds,
    'actionTimeoutMs': actionTimeout.inMilliseconds,
    'timeBankMs': timeBank.inMilliseconds,
    'chips': chipSet.toJson(),
    'beginnerDesigns': beginnerDesigns,
  };

  @override
  bool operator ==(Object other) =>
      other is TableConfig &&
      other.startingStack == startingStack &&
      other.maxPlayers == maxPlayers &&
      other.blindStructure == blindStructure &&
      other.levelDuration == levelDuration &&
      other.actionTimeout == actionTimeout &&
      other.timeBank == timeBank &&
      other.chipSet == chipSet &&
      other.beginnerDesigns == beginnerDesigns;

  @override
  int get hashCode => Object.hash(
    startingStack,
    maxPlayers,
    blindStructure,
    levelDuration,
    actionTimeout,
    timeBank,
    chipSet,
    beginnerDesigns,
  );
}
