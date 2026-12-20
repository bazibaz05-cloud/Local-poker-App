import 'package:poker_engine/poker_engine.dart';

/// Préréglages de structure de blinds proposés à la création.
enum BlindPreset {
  /// Niveaux courts, progression rapide.
  fast(Duration(minutes: 6), [
    1,
    2,
    3,
    5,
    8,
    12,
    20,
    30,
    50,
    80,
    120,
    200,
    300,
    500,
  ]),

  /// Progression classique de tournoi.
  normal(Duration(minutes: 12), [
    1,
    1.5,
    2,
    3,
    4,
    5,
    6,
    8,
    10,
    15,
    20,
    25,
    30,
    40,
    50,
    60,
    80,
    100,
    150,
    200,
  ]),

  /// Niveaux longs.
  slow(Duration(minutes: 20), [
    1,
    1.5,
    2,
    3,
    4,
    5,
    6,
    8,
    10,
    15,
    20,
    25,
    30,
    40,
    50,
    60,
    80,
    100,
    150,
    200,
  ]);

  const BlindPreset(this.levelDuration, this.multipliers);

  /// Durée d'un niveau proposée par défaut.
  final Duration levelDuration;

  /// Grosse blind de chaque niveau, en multiple de celle du premier.
  final List<num> multipliers;

  /// Structure partant de [smallBlind]/[bigBlind] au premier niveau.
  ///
  /// Les grosses blinds suivantes sont arrondies au multiple supérieur de
  /// `2 × unit` (la petite blind, moitié de la grosse, reste un multiple de
  /// l'unité de jeton) et augmentent toujours strictement.
  BlindStructure build({
    required int smallBlind,
    required int bigBlind,
    required int unit,
  }) {
    final step = 2 * unit;
    final levels = <BlindLevel>[BlindLevel(smallBlind, bigBlind)];
    var previous = bigBlind;
    for (final m in multipliers.skip(1)) {
      var bb = ((bigBlind * m) / step).ceil() * step;
      if (bb <= previous) bb = previous + step;
      levels.add(BlindLevel(bb ~/ 2, bb));
      previous = bb;
    }
    return BlindStructure(levels);
  }
}
