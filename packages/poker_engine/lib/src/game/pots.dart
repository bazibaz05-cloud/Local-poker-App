/// Calcul des pots (principal et secondaires) et partage des gains.
library;

/// Un pot et les sièges qui peuvent le gagner.
final class Pot {
  /// Crée un pot.
  const Pot({required this.amount, required this.eligibleSeats});

  /// Montant du pot.
  final int amount;

  /// Sièges ayant droit à ce pot (joueurs non couchés ayant assez misé),
  /// triés par numéro de siège.
  final List<int> eligibleSeats;

  @override
  bool operator ==(Object other) {
    if (other is! Pot ||
        other.amount != amount ||
        other.eligibleSeats.length != eligibleSeats.length) {
      return false;
    }
    for (var i = 0; i < eligibleSeats.length; i++) {
      if (other.eligibleSeats[i] != eligibleSeats[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(amount, Object.hashAll(eligibleSeats));

  @override
  String toString() => 'Pot($amount, $eligibleSeats)';
}

/// Ce qu'un joueur a mis au total dans la main.
final class PotContribution {
  /// Crée une contribution.
  const PotContribution({
    required this.seat,
    required this.amount,
    required this.folded,
  });

  /// Siège du joueur.
  final int seat;

  /// Total misé dans la main.
  final int amount;

  /// Vrai si le joueur s'est couché : son argent reste dans les pots qu'il
  /// a atteints (« argent mort ») mais il ne peut rien gagner.
  final bool folded;
}

/// Part d'un pot gagnée par un siège.
final class PotShare {
  /// Crée une part.
  const PotShare(this.seat, this.amount);

  /// Siège gagnant.
  final int seat;

  /// Montant gagné.
  final int amount;

  @override
  bool operator ==(Object other) =>
      other is PotShare && other.seat == seat && other.amount == amount;

  @override
  int get hashCode => Object.hash(seat, amount);

  @override
  String toString() => 'PotShare(siège $seat : $amount)';
}

/// Fonctions pures de calcul des pots.
abstract final class PotCalculator {
  /// Découpe les contributions en pot principal et pots secondaires.
  ///
  /// Principe : on prend les montants distincts misés par les joueurs encore
  /// en lice (non couchés), triés par ordre croissant ; chacun forme un
  /// « palier ». Le pot d'un palier reçoit, de chaque joueur (couché ou non),
  /// la part de sa contribution comprise entre le palier précédent et ce
  /// palier. Y ont droit les joueurs en lice qui ont misé au moins ce palier.
  ///
  /// L'éventuel argent mort au-dessus du dernier palier (impossible si les
  /// mises non suivies ont été rendues, mais géré par sécurité) est ajouté au
  /// dernier pot. L'index 0 est le pot principal.
  static List<Pot> computePots(List<PotContribution> contributions) {
    final live = contributions.where((c) => !c.folded && c.amount > 0);
    final levels = live.map((c) => c.amount).toSet().toList()..sort();
    if (levels.isEmpty) {
      final total = contributions.fold(0, (sum, c) => sum + c.amount);
      return total > 0 ? [Pot(amount: total, eligibleSeats: const [])] : [];
    }
    final pots = <Pot>[];
    var previous = 0;
    for (final level in levels) {
      var amount = 0;
      for (final c in contributions) {
        amount += _clamp(c.amount, previous, level) - previous;
      }
      final eligible = [
        for (final c in live)
          if (c.amount >= level) c.seat,
      ]..sort();
      pots.add(Pot(amount: amount, eligibleSeats: List.unmodifiable(eligible)));
      previous = level;
    }
    var extra = 0;
    for (final c in contributions) {
      if (c.amount > previous) extra += c.amount - previous;
    }
    if (extra > 0) {
      final last = pots.removeLast();
      pots.add(
        Pot(amount: last.amount + extra, eligibleSeats: last.eligibleSeats),
      );
    }
    return pots;
  }

  /// Partage [amount] entre les gagnants [winnersInOrder], en unités de
  /// jeton indivisibles.
  ///
  /// Chaque gagnant reçoit le même nombre d'unités ; les unités restantes
  /// (« jetons indivisibles ») sont données une par une aux premiers gagnants
  /// de la liste. L'appelant doit fournir les gagnants dans l'ordre des
  /// sièges en partant du premier à gauche du bouton : c'est la règle
  /// standard.
  static List<PotShare> split({
    required int amount,
    required List<int> winnersInOrder,
    required int unit,
  }) {
    if (winnersInOrder.isEmpty) {
      throw ArgumentError('Aucun gagnant pour le pot.');
    }
    if (unit <= 0) throw ArgumentError.value(unit, 'unit');
    final units = amount ~/ unit;
    // Reste plus petit qu'une unité : impossible si tous les montants sont
    // des multiples de l'unité, mais on le donne au premier gagnant.
    final leftover = amount - units * unit;
    final n = winnersInOrder.length;
    final base = units ~/ n;
    final oddUnits = units % n;
    return [
      for (var i = 0; i < n; i++)
        PotShare(
          winnersInOrder[i],
          (base + (i < oddUnits ? 1 : 0)) * unit + (i == 0 ? leftover : 0),
        ),
    ];
  }

  static int _clamp(int value, int low, int high) =>
      value < low ? low : (value > high ? high : value);
}

/// Sièges [seats] triés dans le sens des aiguilles d'une montre en partant
/// du siège qui suit [from] (le siège [from] lui-même, s'il est présent, est
/// le dernier). [seatCount] est le nombre de places autour de la table.
List<int> clockwiseFrom(int from, Iterable<int> seats, int seatCount) {
  int distance(int s) => ((s - from - 1) % seatCount + seatCount) % seatCount;
  return seats.toList()..sort((a, b) => distance(a) - distance(b));
}
