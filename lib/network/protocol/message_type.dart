/// Sens de circulation d'un message.
enum MessageDirection {
  /// Du client vers l'hôte.
  toHost,

  /// De l'hôte vers le client.
  toClient,
}

/// Types de messages du protocole (champ `type`).
enum MessageType {
  /// Présentation de l'hôte, en clair, dès l'ouverture du WebSocket.
  hello('HELLO', MessageDirection.toClient),

  /// Demande d'entrée dans le salon.
  join('JOIN', MessageDirection.toHost),

  /// Retour d'un joueur déjà inscrit, avec son `playerToken`.
  reconnect('RECONNECT', MessageDirection.toHost),

  /// Accueil d'un joueur (nouveau ou de retour).
  joinAck('JOIN_ACK', MessageDirection.toClient),

  /// État du salon.
  lobbyState('LOBBY_STATE', MessageDirection.toClient),

  /// Début d'une partie : attribution des sièges.
  startGame('START_GAME', MessageDirection.toClient),

  /// Cartes privées d'un joueur.
  dealPrivate('DEAL_PRIVATE', MessageDirection.toClient),

  /// Instantané public de la table et événements depuis le précédent.
  tableState('TABLE_STATE', MessageDirection.toClient),

  /// C'est au joueur de parler : actions légales et échéance.
  actionRequest('ACTION_REQUEST', MessageDirection.toClient),

  /// Action choisie par le joueur.
  playerAction('PLAYER_ACTION', MessageDirection.toHost),

  /// Mains montrées à l'abattage.
  showdown('SHOWDOWN', MessageDirection.toClient),

  /// Résultat d'une main.
  handResult('HAND_RESULT', MessageDirection.toClient),

  /// Fin de partie et classement.
  gameOver('GAME_OVER', MessageDirection.toClient),

  /// Départ volontaire du joueur.
  leave('LEAVE', MessageDirection.toHost),

  /// « Je suis de retour » : le joueur absent reprend la main.
  sitBack('SIT_BACK', MessageDirection.toHost),

  /// Le joueur regarde ses cartes, ou arrête de les regarder.
  look('LOOK', MessageDirection.toHost),

  /// Le joueur montre ses cartes après la main.
  showHand('SHOW_HAND', MessageDirection.toHost),

  /// Sièges des joueurs en train de regarder leurs cartes.
  looking('LOOKING', MessageDirection.toClient),

  /// Le joueur fait un geste (pouce levé, cigare…).
  gesture('GESTURE', MessageDirection.toHost),

  /// Geste d'un joueur, pour toute la table.
  gestured('GESTURED', MessageDirection.toClient),

  /// Le joueur éliminé demande une nouvelle chance à l'hôte.
  askRebuy('ASK_REBUY', MessageDirection.toHost),

  /// Le joueur choisit son personnage, ses cartes et ses jetons.
  setStyle('SET_STYLE', MessageDirection.toHost),

  /// Battement de cœur du client.
  ping('PING', MessageDirection.toHost),

  /// Réponse de l'hôte au battement de cœur, avec son heure.
  pong('PONG', MessageDirection.toClient),

  /// Erreur signalée par l'hôte.
  error('ERROR', MessageDirection.toClient);

  const MessageType(this.wire, this.direction);

  /// Nom sur le réseau.
  final String wire;

  /// Sens autorisé.
  final MessageDirection direction;

  static final Map<String, MessageType> _byWire = {
    for (final t in values) t.wire: t,
  };

  /// Type correspondant à [wire] ; lève une [FormatException] s'il est
  /// inconnu.
  static MessageType fromWire(String wire) {
    final type = _byWire[wire];
    if (type == null) throw FormatException('Type de message inconnu : $wire');
    return type;
  }
}
