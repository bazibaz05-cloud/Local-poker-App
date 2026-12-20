/// Type d'action d'un joueur.
enum ActionKind {
  /// Se coucher.
  fold('Se coucher'),

  /// Parole (passer sans miser, possible seulement sans mise à suivre).
  check('Parole'),

  /// Suivre la mise en cours.
  call('Suivre'),

  /// Ouvrir les enchères d'un tour (aucune mise en cours).
  bet('Miser'),

  /// Relancer une mise en cours.
  raise('Relancer'),

  /// Tapis : miser tout son tapis (devient un suivi ou une relance).
  allIn('Tapis');

  const ActionKind(this.nameFr);

  /// Nom français affiché sur les boutons.
  final String nameFr;

  /// Retrouve un type d'action à partir de son nom technique (`fold`…).
  static ActionKind fromName(String name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    throw FormatException('Action inconnue : "$name"');
  }
}

/// Action demandée par un joueur.
///
/// Pour [ActionKind.bet] et [ActionKind.raise], [amount] est le **total**
/// de la mise du joueur sur ce tour d'enchères (« relance à »), et non le
/// supplément ajouté. Les autres actions n'ont pas de montant.
final class PlayerAction {
  const PlayerAction._(this.kind, this.amount);

  /// Construit une action à partir de son type et d'un montant facultatif.
  const PlayerAction.of(this.kind, [this.amount]);

  /// Se coucher.
  const PlayerAction.fold() : this._(ActionKind.fold, null);

  /// Parole.
  const PlayerAction.check() : this._(ActionKind.check, null);

  /// Suivre.
  const PlayerAction.call() : this._(ActionKind.call, null);

  /// Miser jusqu'à un total de [to].
  const PlayerAction.bet(int to) : this._(ActionKind.bet, to);

  /// Relancer jusqu'à un total de [to].
  const PlayerAction.raise(int to) : this._(ActionKind.raise, to);

  /// Tapis.
  const PlayerAction.allIn() : this._(ActionKind.allIn, null);

  /// Type d'action.
  final ActionKind kind;

  /// Total visé pour une mise ou une relance.
  final int? amount;

  @override
  bool operator ==(Object other) =>
      other is PlayerAction && other.kind == kind && other.amount == amount;

  @override
  int get hashCode => Object.hash(kind, amount);

  @override
  String toString() => amount == null ? kind.name : '${kind.name} $amount';
}

/// Actions légales pour le joueur qui doit parler, avec les bornes des
/// montants. Sert à construire `ACTION_REQUEST` et le curseur de mise.
final class LegalActions {
  /// Crée la description des actions légales.
  const LegalActions({
    required this.seat,
    required this.canCheck,
    required this.callAmount,
    required this.canBet,
    required this.canRaise,
    required this.minRaiseTo,
    required this.maxRaiseTo,
    required this.canAllIn,
    required this.allInTo,
    required this.currentBet,
    required this.committed,
    required this.stack,
    required this.potTotal,
    required this.chipUnit,
  });

  /// Siège du joueur concerné.
  final int seat;

  /// Se coucher est toujours possible.
  bool get canFold => true;

  /// Parole possible (rien à suivre).
  final bool canCheck;

  /// Supplément à payer pour suivre (0 si [canCheck]). S'il est égal au
  /// tapis, suivre met le joueur all-in.
  final int callAmount;

  /// Peut ouvrir les enchères (aucune mise en cours sur ce tour).
  final bool canBet;

  /// Peut relancer la mise en cours.
  final bool canRaise;

  /// Total minimal d'une mise ou d'une relance (0 si impossible). Si
  /// `minRaiseTo == maxRaiseTo`, seul le tapis est possible.
  final int minRaiseTo;

  /// Total maximal d'une mise ou d'une relance, c'est-à-dire le tapis
  /// (0 si impossible).
  final int maxRaiseTo;

  /// Peut faire tapis (en suivant ou en relançant).
  final bool canAllIn;

  /// Total de la mise du joueur s'il fait tapis.
  final int allInTo;

  /// Mise la plus haute à suivre sur ce tour.
  final int currentBet;

  /// Ce que le joueur a déjà misé sur ce tour.
  final int committed;

  /// Tapis restant du joueur (hors mise du tour).
  final int stack;

  /// Total de tous les pots et de toutes les mises du tour, pour les
  /// raccourcis « ½ pot », « pot »…
  final int potTotal;

  /// Unité de jeton : les montants doivent en être des multiples.
  final int chipUnit;

  /// Vrai si suivre met le joueur all-in.
  bool get callIsAllIn => callAmount > 0 && callAmount == stack;

  /// Vrai si une mise ou une relance (complète ou tapis) est possible.
  bool get canBetOrRaise => canBet || canRaise;
}
