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
  static const demoHint = 'Vous contre 5 bots, sur cet appareil';
  static const browserCreateHint =
      'Pour créer une table, il faut l’appli (Android, Windows ou Linux). '
      'Ici, dans le navigateur, vous rejoignez celle d’un ami.';
  static const browserJoinHint =
      'Pour rejoindre une table, scannez avec l’appareil photo le QR code '
      '« Navigateur » affiché sur l’appareil de l’hôte.';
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
      'Les joueurs utilisent le Wi-Fi auquel cet appareil est connecté.';
  static const iosHotspotOption = 'Partage de connexion de l’iPhone';
  static const iosHotspotGuide =
      '1. Ouvrez Réglages > Partage de connexion.\n'
      '2. Activez « Autoriser d’autres utilisateurs ».\n'
      '3. Revenez ici ; vous pouvez saisir le nom et le mot de passe du '
      'partage pour les mettre dans le QR code (facultatif).';
  static const wifiName = 'Nom du Wi-Fi (facultatif)';
  static const wifiPassword = 'Mot de passe (facultatif)';
  static const chooseAddress = 'Adresse de cet appareil';
  static const noAddress =
      'Aucune adresse Wi-Fi trouvée. Vérifiez que le Wi-Fi est activé et '
      'connecté.';
  static const windowsHostHint =
      'Si Windows demande d’autoriser Poker Local sur le réseau, acceptez : '
      'sans cela, les téléphones ne peuvent pas rejoindre la table. Le PC et '
      'les téléphones doivent être sur le même réseau.';
  static const refresh = 'Actualiser';
  static const openTable = 'Ouvrir la table';
  static const startingHotspot = 'Création du point d’accès…';

  // Salon
  static const lobbyTitle = 'Salon';
  static const scanToJoin = 'Scannez ce QR code pour rejoindre';
  static const joinWithApp = 'Appli';
  static const joinWithBrowser = 'Navigateur';
  static const browserLobbyHint =
      'iPhone, ou appareil sans l’appli : scannez avec l’appareil photo du '
      'téléphone. Rien à installer.';
  static String browserWifiStep(String ssid) =>
      '1. Rejoindre le Wi-Fi « $ssid »';
  static const browserPageStep = '2. Ouvrir le jeu';
  static const browserSameWifi =
      'Le téléphone doit être sur le même Wi-Fi que cet appareil.';
  static const browserTypeAddress =
      'Ou tapez cette adresse dans le navigateur, puis le code de '
      'vérification :';
  static const manualFallback =
      'Sans QR code : adresse et code de vérification';
  static const address = 'Adresse';
  static const port = 'Port';
  static const verificationCode = 'Code de vérification';
  static const players = 'Joueurs';
  static const kick = 'Exclure';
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
  static String linkTable(String id) => 'Table $id';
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

  // Nouvelle chance
  static const askRebuy = 'Nouvelle chance';
  static const youAreOut = 'Vous n’avez plus de jetons.';
  static const rebuyAsked = 'Demande envoyée à l’hôte…';
  static const rebuyRefused = 'L’hôte a refusé la nouvelle chance.';
  static String rebuyRequest(String pseudo, String amount) =>
      '$pseudo demande une nouvelle chance ($amount jetons).';
  static String rebuyBack(String pseudo, String amount) =>
      '$pseudo revient avec $amount jetons.';
  static String rebuyMine(String amount) =>
      'Nouvelle chance : vous repartez avec $amount jetons.';
  static const accept = 'Accepter';
  static const refuse = 'Refuser';

  // Exclusion pendant la partie
  static const kickPlayer = 'Exclure un joueur';
  static String kickConfirm(String pseudo) =>
      'Exclure $pseudo ? Ses jetons seront partagés entre les autres joueurs.';
  static const noOneToKick = 'Aucun autre joueur à la table.';
  static const leftTable = 'A quitté la table';
  static String chipsShared(String pseudo) =>
      '$pseudo est exclu. Ses jetons sont partagés.';
  static String chipsSharedMine(String pseudo, String amount) =>
      '$pseudo est exclu. Vous recevez $amount jetons.';

  // Historique
  static const history = 'Historique des mains';
  static const historyEmpty =
      'Aucune main pour l’instant. Elles s’ajoutent ici dès qu’elles sont '
      'terminées.';
  static const historyClear = 'Effacer l’historique';
  static const historyClearConfirm =
      'Effacer toutes les mains de l’historique sur cet appareil ?';
  static String historyGame(String date) => 'Partie du $date';
  static const historyMyCards = 'Mes cartes';
  static const historyBoard = 'Table';
  static const historyShownCards = 'Cartes montrées';
  static const historyPartial =
      'Connexion perdue pendant cette main : une partie manque.';

  // Réglages
  static const settingsTitle = 'Réglages';
  static const sound = 'Sons';
  static const volume = 'Volume';
  static const vibrations = 'Vibrations';
  static const vibrationsHint =
      'Le téléphone vibre quand c’est à vous de jouer.';
  static const vibrationsWebHint =
      'Quand c’est à vous de jouer. Safari sur iPhone ne permet pas aux pages '
      'web de vibrer.';
  static const soundKinds = 'Choisir les sons';
  static const soundRadio = 'Radio';
  static const soundRadioHint = 'La radio du design réaliste';
  static const soundCreatures = 'Musique des créatures';
  static const soundCreaturesHint =
      'Quand un joueur éliminé est emporté, dans le design réaliste';
  static const soundTable = 'Jetons et cartes';
  static const soundTableHint = 'Mises, distribution, parole, pots gagnés';
  static const soundTimer = 'Alerte du minuteur';
  static const soundTimerHint = 'Les cinq dernières secondes pour jouer';
  static const soundGestures = 'Gestes des joueurs';
  static const soundGesturesHint = 'Verre, cigare, applaudissements, poing';
  static const soundRoom = 'Décor du saloon';
  static const soundRoomHint = 'Chat, coucou, fenêtre, bouteilles, lustre';
  static const radioMuted = 'Radio coupée : voir Réglages';
  static const reducedMotion = 'Animations réduites';
  static const reducedMotionHint = 'Moins de mouvement à l’écran';
  static const tryOutSound = 'Essayer le son';
  static const muteWithRinger = 'Suivre le mode silencieux';
  static const muteWithRingerHint =
      'Coupe les sons du jeu quand le téléphone est en silencieux ou en vibreur.';
  static const allSoundsHere = 'Tous les sons sur cet appareil';
  static const allSoundsHereHint =
      'Sinon, chaque appareil ne joue que ses propres sons, et l’hôte les '
      'sons de la table (évite l’écho).';
  static const about = 'À propos';
  static const aboutText =
      'Poker Local fonctionne uniquement en réseau local, sans Internet ni '
      'serveur. Les jetons sont fictifs : aucune mise d’argent réel.';

  // Mon personnage

  /// Titre de la personnalisation.
  static const styleTitle = 'Mon personnage';

  /// Explication de la personnalisation.
  static const styleHint = 'Visage, dos des cartes et jetons, vus par tous';

  /// Bouton qui tire une apparence au hasard.
  static const styleRandom = 'Au hasard';

  /// Bouton qui oublie les choix.
  static const styleReset = 'Revenir à l’apparence d’origine';

  /// Description de l'aperçu.
  static const stylePreview =
      'Aperçu de votre personnage, de vos cartes et de vos jetons';

  /// Onglets de la personnalisation.
  static const styleTabPerson = 'Personnage';

  /// Voir [styleTabPerson].
  static const styleTabCards = 'Cartes';

  /// Voir [styleTabPerson].
  static const styleTabChips = 'Jetons';

  // Designs de la table

  /// Titre du choix du design.
  static const designTitle = 'Design de la table';

  /// Bouton du choix du design.
  static const chooseDesign = 'Changer de design';

  /// Menu du design réaliste.
  static const gestures = 'Gestes et objets';

  /// Ferme un panneau.
  static const close = 'Fermer';

  /// Explication du choix du design.
  static const designHint =
      'Votre choix ne change que votre écran : chacun peut avoir le sien '
      'à la même table.';

  /// Bouton qui choisit un design.
  static const useDesign = 'Choisir';

  /// Design en cours.
  static const designInUse = 'Choisi';

  /// Design interdit par l'hôte.
  static const designBlocked = 'Désactivé par l’hôte de cette table';

  /// Réglage de l'hôte.
  static const beginnerDesigns = 'Autoriser les designs débutant';

  /// Explication de [beginnerDesigns].
  static const beginnerDesignsHint =
      'Débutant affiche les chances de gagner, Débutant light donne des '
      'indices. Sans cette option, personne ne peut les utiliser à cette '
      'table.';

  /// Nom court de [beginnerDesigns], dans le salon.
  static const beginnerDesignsShort = 'Designs débutant';

  /// Nom et description de chaque design.
  static const designClassic = 'Classique';

  /// Voir [designClassic].
  static const designClassicHint = 'La table verte vue de dessus.';

  /// Voir [designClassic].
  static const designMinimal = 'Minimaliste';

  /// Voir [designClassic].
  static const designMinimalHint = 'L’essentiel pour suivre la partie.';

  /// Voir [designClassic].
  static const designConsole = 'Console de poche';

  /// Voir [designClassic].
  static const designConsoleHint = 'Le minimaliste en pixel art, en couleurs.';

  /// Voir [designClassic].
  static const designBeginner = 'Débutant';

  /// Voir [designClassic].
  static const designBeginnerHint =
      'Vos chances de gagner et les combinaisons possibles.';

  /// Voir [designClassic].
  static const designLight = 'Débutant light';

  /// Voir [designClassic].
  static const designLightHint =
      'Combos allumés, aide-mémoire et intuition de Pif, sans chiffres.';

  /// Voir [designClassic].
  static const designRealistic = 'Réaliste';

  /// Voir [designClassic].
  static const designRealisticHint = 'Un saloon en pixel art, vu par vos yeux.';

  /// Réglages des designs.
  static const optionColors = 'Couleurs';

  /// Voir [optionColors].
  static const optionPalette = 'Palette';

  /// Voir [optionColors].
  static const optionOdds = 'Affichage des chances';

  /// Voir [optionColors].
  static const optionDraws = 'Signaler les tirages';

  /// Voir [optionColors].
  static const optionAmounts = 'Montants';

  /// Voir [optionColors].
  static const optionSuits = 'Cartes';

  /// Voir [optionColors].
  static const optionFelt = 'Tapis';

  /// Voir [optionColors].
  static const optionMood = 'Ambiance';

  /// Voir [optionColors].
  static const optionMusic = 'Musique des créatures';

  /// Voir [optionColors].
  static const optionWhisky = 'Effets du whisky';

  /// Choix « non » (par défaut) ou « oui ».
  static const noYes = ['Non', 'Oui'];

  /// Choix « oui » (par défaut) ou « non ».
  static const yesNo = ['Oui', 'Non'];

  // Montrer ses cartes

  /// Montre mes cartes après la main.
  static const showCards = 'Montrer';

  /// Garde mes cartes cachées.
  static const keepHidden = 'Garder cachées';

  /// Question posée entre deux mains.
  static const showCardsAsk = 'Montrer vos cartes ?';

  /// Même question, avec le temps restant.
  static String showCardsAskIn(int seconds) =>
      'Montrer vos cartes ? $seconds s';

  /// Un joueur regarde ses cartes.
  static const looksAtCards = 'regarde ses cartes';

  /// Mes cartes ont été montrées.
  static const cardsShown = 'Cartes montrées';

  /// Des cartes sont restées cachées à l'abattage.
  static const cardsHidden = 'Cartes cachées';
}
