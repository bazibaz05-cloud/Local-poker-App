/// Placement du bouton et des blinds d'une main à l'autre.
library;

/// Positions du bouton et des blinds pour une main.
final class BlindPositions {
  /// Crée les positions.
  const BlindPositions({
    required this.button,
    required this.smallBlindPosition,
    required this.smallBlind,
    required this.bigBlind,
  });

  /// Siège du bouton. Avec la règle du bouton mort, ce siège peut être celui
  /// d'un joueur éliminé.
  final int button;

  /// Position de la petite blind (le siège, même s'il est vide).
  final int smallBlindPosition;

  /// Siège qui paie la petite blind, ou `null` si la petite blind est
  /// « morte » (sa position est occupée par un joueur éliminé).
  final int? smallBlind;

  /// Siège qui paie la grosse blind (toujours un joueur actif).
  final int bigBlind;

  @override
  bool operator ==(Object other) =>
      other is BlindPositions &&
      other.button == button &&
      other.smallBlindPosition == smallBlindPosition &&
      other.smallBlind == smallBlind &&
      other.bigBlind == bigBlind;

  @override
  int get hashCode =>
      Object.hash(button, smallBlindPosition, smallBlind, bigBlind);

  @override
  String toString() =>
      'BlindPositions(bouton $button, PB $smallBlind@$smallBlindPosition, '
      'GB $bigBlind)';
}

/// Règle du **bouton mort** (standard des tournois) :
/// - la grosse blind avance toujours au joueur actif suivant ;
/// - la petite blind est la position de la grosse blind précédente ; si ce
///   joueur a été éliminé, il n'y a pas de petite blind (« petite blind
///   morte ») ;
/// - le bouton est la position de la petite blind précédente, même si ce
///   joueur a été éliminé (« bouton mort »).
///
/// Ainsi, personne ne saute sa grosse blind quand un joueur est éliminé.
/// En tête-à-tête, le bouton paie la petite blind et la grosse blind continue
/// d'avancer, si bien qu'aucun joueur ne paie deux grosses blinds de suite au
/// passage à deux joueurs.
abstract final class PositionRules {
  /// Positions de la toute première main, le bouton ayant été tiré au sort.
  ///
  /// [active] indique, pour chaque siège, si le joueur a encore des jetons.
  static BlindPositions firstHand({
    required int button,
    required List<bool> active,
  }) {
    _checkActiveCount(active);
    if (!active[button]) {
      throw ArgumentError('Le bouton initial doit être un joueur actif.');
    }
    if (_activeCount(active) == 2) {
      final bb = nextActive(button, active);
      return BlindPositions(
        button: button,
        smallBlindPosition: button,
        smallBlind: button,
        bigBlind: bb,
      );
    }
    final sb = nextActive(button, active);
    final bb = nextActive(sb, active);
    return BlindPositions(
      button: button,
      smallBlindPosition: sb,
      smallBlind: sb,
      bigBlind: bb,
    );
  }

  /// Positions de la main suivante, d'après celles de la main [previous].
  static BlindPositions nextHand({
    required BlindPositions previous,
    required List<bool> active,
  }) {
    _checkActiveCount(active);
    final bb = nextActive(previous.bigBlind, active);
    if (_activeCount(active) == 2) {
      // Tête-à-tête : l'autre joueur a le bouton et paie la petite blind.
      final sb = nextActive(bb, active);
      return BlindPositions(
        button: sb,
        smallBlindPosition: sb,
        smallBlind: sb,
        bigBlind: bb,
      );
    }
    final sbPosition = previous.bigBlind;
    var button = previous.smallBlindPosition;
    // Des joueurs revenus entre-temps peuvent placer la grosse blind avant ce
    // siège : le bouton passe alors juste avant la petite blind.
    final n = active.length;
    if ((button - sbPosition) % n <= (bb - sbPosition) % n) {
      do {
        button = (button - 1) % n;
      } while (!active[button] || button == bb || button == sbPosition);
    }
    return BlindPositions(
      button: button,
      smallBlindPosition: sbPosition,
      smallBlind: active[sbPosition] ? sbPosition : null,
      bigBlind: bb,
    );
  }

  /// Premier siège actif après [from], dans le sens des aiguilles d'une montre.
  static int nextActive(int from, List<bool> active) {
    final n = active.length;
    for (var i = 1; i <= n; i++) {
      final seat = (from + i) % n;
      if (active[seat]) return seat;
    }
    throw StateError('Aucun joueur actif.');
  }

  static int _activeCount(List<bool> active) => active.where((a) => a).length;

  static void _checkActiveCount(List<bool> active) {
    if (_activeCount(active) < 2) {
      throw StateError('Il faut au moins deux joueurs actifs.');
    }
  }
}
