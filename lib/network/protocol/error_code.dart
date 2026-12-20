/// Codes d'erreur du protocole, avec leur message par défaut en français.
enum ErrorCode {
  /// Versions de protocole incompatibles (la session ne peut pas continuer).
  versionIncompatible(
    'VERSION_INCOMPATIBLE',
    'Cette table utilise une autre version de Poker Local. Mettez à jour '
        "l'application sur tous les téléphones.",
    endsSession: true,
  ),

  /// Trame illisible ou message mal formé.
  trameInvalide('TRAME_INVALIDE', 'Message illisible reçu.'),

  /// Table inconnue ou fermée.
  tableInconnue(
    'TABLE_INCONNUE',
    "Cette table n'existe pas ou a été fermée.",
    endsSession: true,
  ),

  /// Échec de déchiffrement ou d'authentification d'une trame.
  dechiffrementImpossible(
    'DECHIFFREMENT_IMPOSSIBLE',
    'Message chiffré invalide : connexion refusée.',
  ),

  /// Numéro de séquence rejoué ou incohérent, ou clé déjà utilisée.
  rejeuDetecte('REJEU_DETECTE', 'Message rejoué détecté : connexion refusée.'),

  /// Plus de place dans le salon.
  tablePleine('TABLE_PLEINE', 'La table est complète.', endsSession: true),

  /// La partie a déjà commencé : seuls les joueurs inscrits peuvent revenir.
  partieDejaLancee(
    'PARTIE_DEJA_LANCEE',
    'La partie a déjà commencé.',
    endsSession: true,
  ),

  /// Pseudo déjà utilisé à cette table.
  pseudoPris(
    'PSEUDO_PRIS',
    'Ce pseudo est déjà pris à cette table.',
    endsSession: true,
  ),

  /// Pseudo vide, trop long ou avec des caractères interdits.
  pseudoInvalide(
    'PSEUDO_INVALIDE',
    'Le pseudo doit faire de 1 à 12 caractères.',
    endsSession: true,
  ),

  /// Jeton de reconnexion inconnu.
  jetonJoueurInvalide(
    'JETON_JOUEUR_INVALIDE',
    'Impossible de reprendre cette place : jeton inconnu.',
    endsSession: true,
  ),

  /// Le joueur a été exclu par l'hôte.
  excluParHote(
    'EXCLU_PAR_HOTE',
    "L'hôte vous a retiré de la table.",
    endsSession: true,
  ),

  /// Action envoyée hors de son tour.
  pasVotreTour('PAS_VOTRE_TOUR', "Ce n'est pas votre tour."),

  /// Action qui ne correspond plus à la demande en cours (déjà jouée,
  /// main suivante…).
  actionPerimee(
    'ACTION_PERIMEE',
    'Cette action ne correspond plus à la situation.',
  ),

  /// Action non autorisée dans la situation.
  actionInterdite(
    'ACTION_INTERDITE',
    "Cette action n'est pas autorisée maintenant.",
  ),

  /// Montant hors bornes ou non multiple de l'unité de jeton.
  montantInvalide('MONTANT_INVALIDE', 'Montant invalide.'),

  /// Action arrivée après l'échéance.
  tempsEcoule('TEMPS_ECOULE', 'Temps écoulé.'),

  /// Partie en pause : les actions sont refusées.
  partieEnPause('PARTIE_EN_PAUSE', 'La partie est en pause.'),

  /// Erreur imprévue de l'hôte.
  erreurInterne('ERREUR_INTERNE', "Erreur interne de l'hôte.");

  const ErrorCode(this.wire, this.messageFr, {this.endsSession = false});

  /// Code sur le réseau.
  final String wire;

  /// Message par défaut, en français.
  final String messageFr;

  /// Vrai si le client ne doit pas tenter de se reconnecter après cette
  /// erreur.
  final bool endsSession;

  static final Map<String, ErrorCode> _byWire = {
    for (final c in values) c.wire: c,
  };

  /// Code correspondant à [wire] ; [erreurInterne] s'il est inconnu (un hôte
  /// plus récent peut avoir ajouté des codes).
  static ErrorCode fromWire(String wire) => _byWire[wire] ?? erreurInterne;
}
