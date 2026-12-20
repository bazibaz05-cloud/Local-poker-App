import 'dart:math' as math;
import 'dart:ui';

/// Place d'un siège autour de la table.
final class SeatSlot {
  /// Crée la place.
  const SeatSlot({
    required this.seat,
    required this.position,
    required this.bet,
  });

  /// Numéro du siège.
  final int seat;

  /// Centre du siège, en coordonnées relatives (0..1) du rectangle de la
  /// table.
  final Offset position;

  /// Emplacement de sa mise, entre le siège et le centre (0..1).
  final Offset bet;

  @override
  String toString() => 'SeatSlot($seat, $position)';
}

/// Ordonne les sièges dans le sens des aiguilles d'une montre en commençant
/// par [anchor] (mon siège), qui sera en bas au centre.
List<int> rotateSeats(Iterable<int> seats, int? anchor) {
  final sorted = seats.toSet().toList()..sort();
  if (sorted.isEmpty || anchor == null) return sorted;
  final start = sorted.indexOf(anchor);
  if (start < 0) return sorted;
  return [...sorted.sublist(start), ...sorted.sublist(0, start)];
}

/// Places possibles autour d'une table en portrait (centres relatifs).
///
/// Le tableau occupe le milieu (environ x ∈ [0,2 ; 0,8], y ∈ [0,42 ; 0,62]) :
/// les colonnes de gauche et de droite ont donc une place au-dessus et une
/// au-dessous de lui, jamais à sa hauteur.
abstract final class SeatSpots {
  /// Moi, en bas au centre.
  static const me = Offset(0.5, 0.9);

  /// Gauche, sous le tableau.
  static const leftLow = Offset(0.12, 0.72);

  /// Gauche, au-dessus du tableau.
  static const leftHigh = Offset(0.12, 0.33);

  /// Haut, à gauche.
  static const topLeft = Offset(0.27, 0.1);

  /// Haut, au centre.
  static const top = Offset(0.5, 0.1);

  /// Haut, à droite.
  static const topRight = Offset(0.73, 0.1);

  /// Droite, au-dessus du tableau.
  static const rightHigh = Offset(0.88, 0.33);

  /// Droite, sous le tableau.
  static const rightLow = Offset(0.88, 0.72);

  /// Places des autres joueurs selon leur nombre, dans le sens des aiguilles
  /// d'une montre en partant de ma gauche.
  static const others = <List<Offset>>[
    [],
    [top],
    [leftHigh, rightHigh],
    [leftHigh, top, rightHigh],
    [leftLow, leftHigh, rightHigh, rightLow],
    [leftLow, leftHigh, top, rightHigh, rightLow],
    [leftLow, leftHigh, topLeft, topRight, rightHigh, rightLow],
    [leftLow, leftHigh, topLeft, top, topRight, rightHigh, rightLow],
  ];
}

/// Positions des sièges autour de la table (fonction pure, testée).
///
/// Le premier siège de [ordered] (moi) est en bas au centre ; les suivants
/// tournent dans le sens des aiguilles d'une montre : colonne de gauche de
/// bas en haut, haut de gauche à droite, colonne de droite de haut en bas.
/// Au-delà de 8 joueurs (jamais en pratique), répartition sur une ellipse.
List<SeatSlot> layoutSeats(List<int> ordered, {double betRatio = 0.42}) {
  final n = ordered.length;
  if (n == 0) return const [];
  const center = Offset(0.5, 0.5);
  final List<Offset> spots;
  if (n <= SeatSpots.others.length) {
    spots = [SeatSpots.me, ...SeatSpots.others[n - 1]];
  } else {
    spots = [
      for (var i = 0; i < n; i++)
        Offset(
          0.5 + 0.38 * math.cos(math.pi / 2 + i * 2 * math.pi / n),
          0.5 + 0.4 * math.sin(math.pi / 2 + i * 2 * math.pi / n),
        ),
    ];
  }
  return [
    for (var i = 0; i < n; i++)
      SeatSlot(
        seat: ordered[i],
        position: _round(spots[i]),
        bet: _round(Offset.lerp(spots[i], center, betRatio)!),
      ),
  ];
}

Offset _round(Offset p) => Offset(
  (p.dx * 1e6).roundToDouble() / 1e6,
  (p.dy * 1e6).roundToDouble() / 1e6,
);
