/// Moteur de Texas Hold'em No-Limit en Dart pur.
///
/// Aucune dépendance à Flutter, au réseau ni au temps : l'hôte de la table
/// pilote ce moteur et fait autorité.
library;

export 'src/cards/card.dart';
export 'src/cards/deck.dart';
export 'src/config/blind_structure.dart';
export 'src/config/chip_set.dart';
export 'src/config/config_error.dart';
export 'src/config/table_config.dart';
export 'src/evaluator/hand_evaluator.dart';
export 'src/evaluator/hand_rank.dart';
export 'src/game/actions.dart';
export 'src/game/events.dart';
export 'src/game/game.dart';
export 'src/game/hand_engine.dart';
export 'src/game/positions.dart';
export 'src/game/pots.dart';
export 'src/game/rule_violation.dart';
export 'src/views/table_view.dart';
