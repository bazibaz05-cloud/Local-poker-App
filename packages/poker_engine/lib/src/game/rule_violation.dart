/// Raison pour laquelle une action est refusée par le moteur.
enum RuleViolation {
  /// Aucune action n'est attendue (main terminée, entre deux tours…).
  handNotBetting("Aucune action n'est attendue pour le moment."),

  /// Ce n'est pas au tour de ce joueur.
  notYourTurn("Ce n'est pas votre tour."),

  /// Siège qui ne participe pas à la main.
  unknownSeat('Ce siège ne participe pas à la main.'),

  /// Parole impossible : il y a une mise à suivre.
  cannotCheck('Impossible de checker : il y a une mise à suivre.'),

  /// Suivre impossible : il n'y a rien à suivre.
  nothingToCall('Rien à suivre : vous pouvez checker.'),

  /// Relance interdite (all-in incomplet qui ne rouvre pas les enchères, ou
  /// plus aucun adversaire ne peut répondre).
  raiseNotAllowed(
    'Relance impossible : vous pouvez seulement suivre ou vous coucher.',
  ),

  /// « Miser » alors qu'une mise est déjà en cours.
  useRaise('Une mise est déjà en cours : il faut relancer.'),

  /// « Relancer » alors qu'aucune mise n'est en cours.
  useBet('Aucune mise en cours : il faut miser.'),

  /// Montant absent pour une mise ou une relance.
  amountMissing('Montant manquant.'),

  /// Montant sous le minimum autorisé.
  amountTooSmall('Montant inférieur au minimum autorisé.'),

  /// Montant au-dessus du tapis.
  amountTooLarge('Montant supérieur à votre tapis.'),

  /// Montant qui n'est pas un multiple du plus petit jeton.
  amountNotMultipleOfUnit(
    'Le montant doit être un multiple du plus petit jeton.',
  );

  const RuleViolation(this.messageFr);

  /// Message en français, affichable au joueur.
  final String messageFr;
}

/// Exception levée quand une action enfreint les règles.
final class PokerRuleException implements Exception {
  /// Crée l'exception.
  PokerRuleException(this.violation);

  /// Règle enfreinte.
  final RuleViolation violation;

  /// Message en français.
  String get message => violation.messageFr;

  @override
  String toString() => 'PokerRuleException(${violation.name}): $message';
}
