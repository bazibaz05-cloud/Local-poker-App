// Tous les textes de l'interface, en français, au même endroit.
//
// Les messages d'erreur du protocole viennent de l'hôte (champ `message`)
// ou de `ErrorCode.messageFr` ; ceux du moteur de `RuleViolation.messageFr`.

/// Textes de l'interface.
abstract final class Textes {
  // Appli
  static const appName = 'Poker Local';
  static const fakeChips = 'Jetons fictifs uniquement';

  // Accueil
  static const createTable = 'Créer une table';
  static const joinTable = 'Rejoindre une table';
  static const resumeGame = 'Reprendre la partie en cours';
  static const settings = 'Réglages';
  static const demoGame = 'Partie de démonstration';
  static String demoHint(int bots) =>
      'Vous contre $bots bot${bots > 1 ? 's' : ''}, sur ce téléphone';
  static const homeTagline = "Texas Hold'em No-Limit entre amis, sans Internet";

  // Création
  static const createTitle = 'Nouvelle table';
  static const startingStack = 'Jetons de départ';
  static const smallBlind = 'Petite blind';
  static const bigBlind = 'Grosse blind';
  static const blindLevels = 'Augmenter les blinds';
  static const levelDuration = 'Durée d’un niveau';
  static const structure = 'Structure';
  static const presetFast = 'Rapide';
  static const presetNormal = 'Normale';
  static const presetSlow = 'Lente';
  static const actionTimer = 'Temps par action';
  static const timeBank = 'Banque de temps';
  static const timeBankOff = 'Désactivée';
  static const maxPlayers = 'Joueurs maximum';
  static const iPlayToo = 'Je joue aussi';
  static const pseudo = 'Pseudo';
  static const pseudoHint = '1 à 12 caractères';
  static const advanced = 'Avancé';
  static const chipValues = 'Valeurs des jetons';
  static const next = 'Continuer';
  static const editLevels = 'Modifier les niveaux';
  static const addLevel = 'Ajouter un niveau';
  static const level = 'Niveau';

  // Réseau de l'hôte
  static const networkTitle = 'Réseau de la table';
  static const hotspotOption = 'Créer un point d’accès';
  static const hotspotHint =
      'Ce téléphone crée son propre Wi-Fi ; le QR code permet de le rejoindre.';
  static const sameWifiOption = 'Tout le monde est sur le même Wi-Fi';
  static const sameWifiHint =
      'Les joueurs utilisent le Wi-Fi auquel ce téléphone est connecté.';
  static const iosHotspotOption = 'Partage de connexion de l’iPhone';
  static const iosHotspotGuide =
      '1. Ouvrez Réglages > Partage de connexion.\n'
      '2. Activez « Autoriser d’autres utilisateurs ».\n'
      '3. Revenez ici ; vous pouvez saisir le nom et le mot de passe du '
      'partage pour les mettre dans le QR code (facultatif).';
  static const wifiName = 'Nom du Wi-Fi (facultatif)';
  static const wifiPassword = 'Mot de passe (facultatif)';
  static const chooseAddress = 'Adresse de ce téléphone';
  static const noAddress =
      'Aucune adresse Wi-Fi trouvée. Vérifiez que le Wi-Fi est activé et '
      'connecté.';
  static const refresh = 'Actualiser';
  static const openTable = 'Ouvrir la table';
  static const startingHotspot = 'Création du point d’accès…';

  // Salon
  static const lobbyTitle = 'Salon';
  static const scanToJoin = 'Scannez ce QR code pour rejoindre';
  static const manualFallback =
      'Sans QR code : adresse et code de vérification';
  static const address = 'Adresse';
  static const port = 'Port';
  static const verificationCode = 'Code de vérification';
  static const players = 'Joueurs';
  static const kick = 'Exclure';
  static const addBot = 'Ajouter un bot';
  static const botPrefix = 'Bot';
  static const startGame = 'Lancer la partie';
  static const needTwoPlayers = 'Il faut au moins 2 joueurs.';
  static const waitingForHost = 'En attente du lancement par l’hôte…';
  static const hostBadge = 'Hôte';
  static const disconnected = 'Déconnecté';
  static const closeTable = 'Fermer la table';
  static const closeTableConfirm =
      'Fermer la table ? La partie s’arrête pour tous les joueurs.';
  static const leaveTable = 'Quitter la table';
  static const leaveTableConfirm =
      'Quitter la table ? Vous ne pourrez plus revenir dans cette partie.';
  static const cancel = 'Annuler';
  static const confirm = 'Confirmer';
  static const wifiInQr = 'Wi-Fi dans le QR code';

  // Rejoindre
  static const joinTitle = 'Rejoindre une table';
  static const scanQr = 'Scanner le QR code';
  static const manualEntry = 'Saisie manuelle';
  static const manualTitle = 'Saisie manuelle';
  static const ipAddress = 'Adresse IP de l’hôte';
  static const ipHint = 'ex. 192.168.43.1';
  static const verificationHint = 'ex. ABCD-EFGH';
  static const join = 'Rejoindre';
  static const scanTitle = 'Scanner';
  static const scanHelp =
      'Visez le QR code affiché sur le téléphone de l’hôte.';
  static const cameraDenied =
      'L’accès à la caméra est refusé. Autorisez-le dans les réglages du '
      'téléphone, ou utilisez la saisie manuelle.';
  static const cameraUnavailable =
      'Caméra indisponible sur cet appareil. Utilisez la saisie manuelle.';
  static const invalidQr =
      'Ce QR code n’est pas celui d’une table Poker Local.';
  static const invalidIp = 'Adresse IP invalide.';
  static const invalidPort = 'Port invalide (1 à 65535).';
  static const invalidCode = 'Le code fait 8 caractères.';
  static const invalidPseudo = 'Le pseudo doit faire de 1 à 12 caractères.';

  // Connexion
  static const connectingTitle = 'Connexion';
  static String stepWifi(String ssid) => 'Connexion au Wi-Fi « $ssid »';
  static const stepTable = 'Connexion à la table';
  static const stepSecure = 'Sécurisation';
  static const stepLobby = 'Entrée dans le salon';
  static const connectionLost = 'Connexion perdue — reconnexion…';
  static const reconnecting = 'Reconnexion…';
  static const connectionFailed = 'Connexion impossible';
  static const retry = 'Réessayer';
  static const reconnectWifi = 'Se reconnecter au Wi-Fi';
  static const wifiLost = 'Wi-Fi de la table perdu.';
  static const hotspotStopped =
      'Le point d’accès de ce téléphone s’est arrêté : les joueurs ne '
      'peuvent plus se connecter. Fermez la table et créez-en une nouvelle.';
  static const enterAddress = 'Saisir l’adresse';
  static const quit = 'Quitter';
  static const backHome = 'Retour à l’accueil';

  // Table
  static const fold = 'Se coucher';
  static const check = 'Parole';
  static String call(String amount) => 'Suivre $amount';
  static String callAllIn(String amount) => 'Tapis $amount';
  static const bet = 'Miser';
  static const raise = 'Relancer';
  static String betTo(String amount) => 'Miser $amount';
  static String raiseTo(String amount) => 'Relancer à $amount';
  static String allIn(String amount) => 'Tapis ($amount)';
  static const halfPot = '½ pot';
  static const threeQuarterPot = '¾ pot';
  static const pot = 'Pot';
  static const allInShort = 'Tapis';
  static const confirmBet = 'Valider';
  static const holdToSee = 'Appuyez longuement pour voir vos cartes';
  static const pause = 'Pause';
  static const resume = 'Reprendre';
  static const paused = 'Partie en pause';
  static const pausedByHost = 'L’hôte a mis la partie en pause.';
  static const imBack = 'Je suis de retour';
  static const youAreAway =
      'Vous êtes absent : vos actions sont jouées automatiquement.';
  static const folded = 'Couché';
  static const allInStatus = 'Tapis';
  static const eliminated = 'Éliminé';
  static const away = 'Absent';
  static const offline = 'Déconnecté';
  static const dealer = 'D';
  static const smallBlindBadge = 'PB';
  static const bigBlindBadge = 'GB';
  static const spectator = 'Vous ne jouez pas : vue de la table';
  static const yourTurn = 'À vous de jouer';
  static String waitingFor(String pseudo) => 'Au tour de $pseudo';
  static const nextHandSoon = 'Main suivante…';
  static const timeBankRunning = 'Banque de temps';
  static String timeBankLeft(String time) => 'Banque de temps : $time';
  static const timeBankInUse = 'Banque de temps en cours';
  static const timeBankEmpty = 'Banque de temps épuisée';
  static String levelBanner(int level, String blinds) =>
      'Niveau $level · $blinds';
  static String nextLevel(String blinds, String time) =>
      'prochain $blinds dans $time';
  static String nextLevelPending(String blinds) =>
      'prochain $blinds à la main suivante';
  static String levelUp(int level, String blinds) =>
      'Niveau $level : blinds $blinds';
  static const mainPot = 'Pot principal';
  static String sidePot(int index) => 'Pot secondaire $index';
  static String handNumber(int n) => 'Main n° $n';
  static const menu = 'Menu';

  // Résultats
  static const handResult = 'Fin de la main';
  static String wins(String pseudo, String amount) => '$pseudo gagne $amount';
  static String splitPot(String amount) => 'Pot partagé ($amount)';
  static const noShowdown = 'Sans abattage';
  static const gameOver = 'Fin de la partie';
  static String place(int place) => place == 1 ? '1er' : '${place}e';
  static const winner = 'Vainqueur';
  static const newGame = 'Nouvelle partie';
  static const waitingNewGame = 'L’hôte peut lancer une nouvelle partie.';

  // Réglages
  static const settingsTitle = 'Réglages';
  static const sound = 'Sons';
  static const volume = 'Volume';
  static const vibrations = 'Vibrations';
  static const reducedMotion = 'Animations réduites';
  static const reducedMotionHint = 'Moins de mouvement à l’écran';
  static const allSoundsHere = 'Tous les sons sur ce téléphone';
  static const allSoundsHereHint =
      'Sinon, chaque téléphone ne joue que ses propres sons, et l’hôte les '
      'sons de la table (évite l’écho).';
  static const developer = 'Développeur';
  static const developerMode = 'Mode développeur';
  static const developerModeHint =
      'Affiche la partie de démonstration sur l’accueil et le bouton '
      '« Ajouter un bot » dans le salon, pour tester avec peu de '
      'téléphones.';
  static const fastBots = 'Bots rapides';
  static const fastBotsHint =
      'Les bots jouent presque sans attendre (sinon jusqu’à 2,5 s).';
  static const demoBots = 'Bots de la démonstration';
  static String botCount(int bots) => '$bots bot${bots > 1 ? 's' : ''}';
  static const about = 'À propos';
  static const aboutText =
      'Poker Local fonctionne uniquement en réseau local, sans Internet ni '
      'serveur. Les jetons sont fictifs : aucune mise d’argent réel.';
}
