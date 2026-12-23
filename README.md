# Poker Local

Texas Hold'em No-Limit en réseau local, de 2 à 8 joueurs assis à la même table, chacun sur son
téléphone. Pas d'Internet, pas de serveur distant : un téléphone héberge la table, les autres le
rejoignent en scannant un QR code.

**Jetons fictifs uniquement.** L'appli ne gère aucune notion d'argent réel, de dépôt ou de gain.

- Android 10 (API 29) ou plus récent, iOS 16 ou plus récent, en portrait (la table tourne aussi en
  paysage avec les nouveaux designs).
- Interface entièrement en français.
- Identifiant d'appli : `fr.pokerlocal.app`, version 1.0.0.

## Sommaire

1. [Fonctionnalités](#fonctionnalités)
2. [Installation et compilation](#installation-et-compilation)
3. [Utilisation](#utilisation)
4. [Développement : commandes](#développement--commandes)
5. [Architecture](#architecture)
6. [Limites connues](#limites-connues)
7. [Avancement du projet](#avancement-du-projet)

## Fonctionnalités

- **Partie** : format tournoi de 2 à 8 joueurs (tapis de départ identiques, élimination,
  nouvelle chance si l'hôte l'accorde), blinds croissantes (préréglages « Rapide », « Normale », « Lente » ou niveaux sur
  mesure), valeurs de jetons réglables, pots secondaires et partages. À l'abattage, le
  gagnant montre ses cartes ; les autres ont 5 secondes pour choisir de montrer les leurs.
- **Designs** : six présentations de la table, au choix de chaque joueur sur son téléphone (voir
  [Designs de la table](#designs-de-la-table)).
- **Réseau de la table**, au choix de l'hôte :
  - « Créer un point d'accès » (Android) : le téléphone crée son propre Wi-Fi et le met dans le
    QR code ;
  - « Partage de connexion de l'iPhone » (iOS) : guide pas à pas, nom et mot de passe à saisir
    si l'on veut les mettre dans le QR code ;
  - « Tout le monde est sur le même Wi-Fi » : box, routeur ou point d'accès déjà en place.
- **Rejoindre** : scan du QR code (connexion Wi-Fi automatique sur Android et iOS, puis entrée
  dans le salon), ou « Saisir l'adresse » (IP, port et code de vérification à 8 caractères).
- **Sécurité** : échange de clés X25519, dérivation HKDF-SHA256, chiffrement AES-256-GCM de
  chaque message, empreinte de la clé de l'hôte dans le QR code ou dans le code de vérification
  (détails dans [`docs/PROTOCOLE.md`](docs/PROTOCOLE.md)).
- **Minuteurs** : anneau de temps autour du joueur actif, banque de temps, bip et vibration
  pendant les 5 dernières secondes, joueur marqué « Absent » après deux temps dépassés.
- **Hôte** : salon avec QR code, exclusion d'un joueur (aussi en pleine partie), lancement, pause et reprise, fermeture
  de la table, nouvelle partie avec les mêmes joueurs. L'hôte peut jouer lui aussi (« Je joue aussi ») ou seulement arbitrer.
- **Robustesse** : battement toutes les 3 secondes, connexion déclarée perdue après 10 secondes
  de silence, reconnexion automatique avec le jeton du joueur (même siège, mêmes cartes),
  reconnexion immédiate au retour de l'appli au premier plan, « Reprendre la partie en cours »
  après un redémarrage de l'appli, bandeaux d'alerte si le point d'accès s'arrête ou si le Wi-Fi
  de la table est perdu.
- **Présentation** : cartes et jetons dessinés (CustomPainter), animations de distribution, de
  mises, de ramassage et de gains, retournement des cartes du tableau, halo des joueurs à
  tapis. Les animations peuvent être réduites dans les réglages (ou suivent le réglage système).
- **Sons et vibrations** : bips de remplacement générés (aucun fichier téléchargé), répartis
  entre les téléphones pour éviter l'écho, réglés par le volume « média » ; vibrations au tour du
  joueur et pendant le décompte.
- **Historique des mains** : les 100 dernières mains jouées sur ce téléphone, avec ses cartes, le
  tableau, les actions et le gain. Les cartes d'un autre joueur n'y sont que s'il les a montrées.
- **Accessibilité** : libellés pour TalkBack et VoiceOver (cartes, sièges, montants, actions),
  texte agrandi pris en charge (plafonné à 130 % à la table pour garder la disposition).
- **Partie de démonstration** : vous contre 5 bots sur ce seul téléphone, pour découvrir l'appli.
- **Réglages mémorisés** : sons (par famille) et volume, vibrations, animations réduites, « Tous les sons sur
  ce téléphone », dernier pseudo, nom et mot de passe du partage de connexion iPhone.

## Installation et compilation

### Prérequis

| Outil | Version utilisée pour le développement |
|---|---|
| Flutter | 3.50.3 (Dart 3.14.3) |
| Android SDK | plateforme 36, build-tools 36.0.0, NDK et CMake fournis par Flutter |
| Xcode (Mac uniquement) | une version récente qui accepte la cible iOS 16 |

```sh
flutter pub get
```

Les dépendances : `flutter_riverpod`, `web_socket_channel`, `cryptography`, `qr_flutter`,
`mobile_scanner`, `audioplayers`, `shared_preferences`, `material_ui` (et, pour les tests,
`flutter_lints`, `integration_test`). Le moteur de jeu `packages/poker_engine` est en Dart pur,
sans dépendance d'exécution.

### Android

```sh
flutter run --release            # téléphone branché en USB, débogage USB activé
flutter build apk --release      # APK dans build/app/outputs/flutter-apk/
```

La version « release » est signée avec la clé de débogage du modèle Flutter : c'est suffisant
pour installer l'APK sur vos propres téléphones. Pour une diffusion sur le Play Store, il faut
ajouter votre propre clé de signature dans `android/app/build.gradle.kts`.

### iOS

Sur un Mac :

1. Ouvrir `ios/Runner.xcworkspace` dans Xcode.
2. Cible Runner > Signing & Capabilities : choisir votre équipe. Changer l'identifiant
   `fr.pokerlocal.app` si Xcode le refuse (il doit être unique sur votre compte).
3. `flutter run --release` avec l'iPhone branché.

**Compte Apple Developer payant** : la capacité « Hotspot Configuration » (connexion
automatique au Wi-Fi de la table) est déjà déclarée dans `ios/Runner/Runner.entitlements`.
Activez-la sur l'identifiant d'appli dans votre compte si Xcode le demande.

**Compte gratuit (« Personal Team »)** : cette capacité n'est pas disponible et bloque la
signature. Supprimez la clé `com.apple.developer.networking.HotspotConfiguration` de
`ios/Runner/Runner.entitlements` (ou la ligne `CODE_SIGN_ENTITLEMENTS` des trois configurations
de la cible Runner). L'appli fonctionne quand même : l'iPhone joueur rejoint alors le Wi-Fi de
la table à la main, dans les Réglages, puis appuie sur « J'ai rejoint le Wi-Fi ».

### Windows

L'appli tourne sur un PC (Windows 10 ou 11, 64 bits) et joue avec les téléphones du même réseau
local : le PC peut héberger la table ou en rejoindre une.

Une appli Windows ne se compile que sur Windows. Le workflow
[`windows.yml`](.github/workflows/windows.yml) s'en charge sur GitHub : il lance les tests, compile,
vérifie que l'appli démarre et fournit deux fichiers (onglet Actions > dernière exécution
« Windows » > Artifacts) :

- `poker-local-installation` : l'installateur. Il demande les droits d'administrateur pour
  autoriser l'appli dans le pare-feu, pour le réseau local seulement ;
- `poker-local-windows-sans-installation` : un dossier à décompresser. Au premier hébergement
  d'une table, Windows demande d'autoriser l'accès au réseau : il faut accepter.

L'appli n'est pas signée : au premier lancement, SmartScreen peut afficher « Windows a protégé
votre ordinateur ». Choisir « Informations complémentaires », puis « Exécuter quand même ».

Sur un PC avec Visual Studio (charge « Développement Desktop en C++ ») :

```sh
flutter build windows --release   # build/windows/x64/runner/Release/
flutter test integration_test/desktop_test.dart -d windows
```

Différences avec le téléphone : pas de lecture de QR code (on saisit l'adresse et le code de
vérification affichés chez l'hôte) et pas de point d'accès créé par l'appli. Pour jouer sans box,
activer le « Point d'accès sans fil mobile » de Windows, y connecter les téléphones, puis choisir
l'adresse 192.168.137.1.

### Linux

Mêmes possibilités que sous Windows : le PC peut héberger la table ou en rejoindre une. L'appli
est livrée en un seul fichier, `Poker_Local-x86_64.AppImage`, sans installation. Il faut un PC
64 bits avec un bureau et GTK 3, sur Ubuntu 22.04, Debian 12, Fedora 36 ou plus récent (glibc
2.35). Les lecteurs de sons (GStreamer) sont dans le fichier. Si l'appli s'arrête avec
« libGLESv2.so.2 », installer `libgles2` (Debian, Ubuntu) ou `libglvnd-gles` (Fedora).

```sh
chmod +x Poker_Local-x86_64.AppImage   # ou Propriétés > Autoriser l'exécution
./Poker_Local-x86_64.AppImage
```

Si un pare-feu est actif, ouvrir les ports TCP 8765 à 8770 pour héberger une table
(`sudo ufw allow 8765:8770/tcp` sur Ubuntu).

Pour refaire le fichier, avec Docker et sur n'importe quelle distribution :

```sh
docker run --rm -v "$PWD:/src" -w /src ubuntu:22.04 linux/packaging/build.sh
```

Le workflow [`linux.yml`](.github/workflows/linux.yml) fait de même sur GitHub, après les tests.
Pour le développement : `flutter run -d linux`.

### Navigateur (iPhone sans installation)

Un joueur sans l'appli joue dans son navigateur : Safari sur iPhone, ou tout navigateur récent. C'est
la même appli, avec les mêmes designs, compilée pour le web. **L'appareil hôte sert lui-même la
page**, sur le port de la table : rien ne passe par Internet, et une page `http` du réseau local a le
droit d'ouvrir la connexion `ws://` vers l'hôte, ce qu'une page `https` n'a pas.

La page est embarquée dans l'appli hôte (4,4 Mo). Il faut la fabriquer **avant** de compiler
l'appli Android, Windows ou Linux :

```sh
dart run tool/build_web.dart      # compile le web et le range dans assets/web/ (non versionné)
flutter build apk --release       # puis l'appli hôte
```

Sans cette étape, l'appli marche normalement mais le salon ne propose pas le mode « Navigateur ».
`flutter run -d chrome` sert au développement.

Limites du navigateur : il ne peut pas héberger de table, il n'a pas de vibreur sur iPhone, et le
son et le maintien de l'écran allumé commencent au premier appui. La page n'est pas protégée par le
chiffrement de la partie : quelqu'un du même Wi-Fi capable d'intercepter le trafic pourrait la
modifier. Les messages de jeu, eux, restent chiffrés.

## Utilisation

### Créer une table (hôte)

1. Accueil > « Créer une table » : jetons de départ, blinds, structure, temps par action, banque
   de temps, nombre de joueurs maximum, « Je joue aussi » et pseudo. « Avancé » donne accès aux
   valeurs des jetons et à l'éditeur de niveaux.
2. « Continuer », puis choisir le réseau de la table :

| Mode | Plateforme de l'hôte | Ce qui se passe |
|---|---|---|
| « Créer un point d'accès » | Android | Android crée un Wi-Fi local (nom, mot de passe et bande choisis par le système, différents à chaque table). Il demande « Appareils à proximité » (Android 13+) ou la localisation activée (Android 10 à 12). Le QR code contient le Wi-Fi. |
| « Partage de connexion de l'iPhone » | iOS | Activez Réglages > Partage de connexion > « Autoriser d'autres utilisateurs ». Saisissez le nom et le mot de passe si vous voulez qu'ils soient dans le QR code (ils sont mémorisés). Gardez l'appli au premier plan. |
| « Tout le monde est sur le même Wi-Fi » | Android, iOS et Windows | Choisissez l'adresse de cet appareil dans la liste. Le QR code ne contient pas de Wi-Fi : chacun doit déjà être connecté au même réseau. |

3. Le salon affiche le QR code, l'adresse, le port (8765, ou 8766 à 8770 s'il est occupé) et le
   code de vérification. Les joueurs arrivent dans la liste ; « Exclure » retire un joueur.
4. « Lancer la partie » dès qu'il y a au moins 2 joueurs. L'écran reste allumé pendant le salon
   et la partie.

### Rejoindre une table (joueur)

- **Avec le QR code** : Accueil > « Rejoindre une table » > « Scanner le QR code ». Si le QR
  code contient un Wi-Fi, le téléphone propose de s'y connecter (boîte système, toujours
  affichée sur Android et iOS), puis entre dans le salon. Sur Android, l'appli garde le trafic de
  la table sur ce Wi-Fi même si les données mobiles sont actives.
- **Sans QR code** : « Saisie manuelle » avec l'adresse IP de l'hôte, le port et le code de
  vérification affichés sur son écran. Le code protège contre une usurpation de l'hôte : il est
  vérifié avant tout envoi de données.
- **Sans l'appli (iPhone, ordinateur)** : dans le salon, l'hôte touche « Navigateur ». Le joueur
  scanne avec l'appareil photo de son téléphone le QR code du Wi-Fi (si l'hôte a créé un point
  d'accès), puis celui du jeu, et saisit son pseudo. On peut aussi taper l'adresse affichée, puis le
  code de vérification. Après une fermeture de l'onglet, rouvrir la page propose de reprendre.
- **Si la connexion Wi-Fi automatique échoue** : rejoindre le Wi-Fi dans les réglages du
  téléphone, puis « J'ai rejoint le Wi-Fi ».

### Pendant la partie

- Appui long sur vos cartes pour les voir ; boutons « Se coucher », « Parole », « Suivre »,
  « Relancer » avec un curseur et des raccourcis de mise, « Tapis ». Le curseur est
  logarithmique : fin sur les petites mises, rapide vers les grosses.
- L'anneau autour d'un joueur montre son temps restant ; « Banque de temps » s'affiche sous vos
  cartes quand elle est disponible ou en cours.
- Après deux temps dépassés, un joueur est « Absent » : ses actions sont jouées
  automatiquement jusqu'à « Je suis de retour ».
- L'hôte dispose de « Pause » et « Reprendre » (minuteurs et niveaux de blinds gelés), et ferme
  la table depuis le menu. Un joueur peut « Quitter la table ».
- Couché, on garde ses cartes en main et on peut toujours les regarder.
- Menu > « Exclure un joueur » (hôte) : le joueur se couche, et ses jetons sont partagés entre les
  autres à la fin de la main.
- Sans jetons, « Nouvelle chance » envoie une demande à l'hôte. S'il accepte, on repart avec le
  tapis de départ à la main suivante, même si la partie venait de finir.
- Menu ou accueil > « Historique des mains ».
- Si un téléphone passe en arrière-plan ou perd le réseau, il se reconnecte seul à son retour.
  Si l'appli est fermée, l'accueil propose « Reprendre la partie en cours ».

### Designs de la table

Accueil, salon, menu de la table ou réglages > « Design de la table ». Le choix ne change que
son propre téléphone : des joueurs avec des designs différents jouent à la même table.

| Design | Pour qui |
|---|---|
| Classique | la table vue de dessus, avec tapis ovale |
| Minimaliste | l'essentiel, sans animations ; quatre jeux de couleurs |
| Console de poche | le minimaliste en pixel art ; palettes Prairie, Bonbon, Océan et Nuit |
| Débutant | vos chances de gagner et de finir avec chaque combinaison, calculées sur ce que vous voyez |
| Débutant light | cartes du combo allumées, aide sur les combinaisons, intuition de Pif, sans pourcentage |
| Réaliste | un salon en pixel art vu de votre chaise, animé, avec objets à toucher, gestes, whisky, radio, tableau noir des statistiques et créatures qui emportent les éliminés |

Dans ces designs, on maintient ses cartes pour les voir ; les autres voient alors un œil près du
pseudo. Les options de chaque design (couleurs, montants en jetons ou en grosses blinds, cartes à
quatre couleurs…) sont sur le même écran. Les objets du décor du réaliste et ses statistiques
restent sur le téléphone du joueur.

Les gestes faits dans le réaliste (pouce, salut, tambouriner, jeton, applaudir, poing, cigare,
whisky) sont vus par toute la table : dessinés dans le réaliste, écrits près du pseudo dans les
autres designs. À la création de la table, l'hôte peut interdire les designs Débutant et Débutant
light à tout le monde ; ceux qui les avaient choisis passent en Minimaliste. Ces deux points
demandent la même version de l'appli sur tous les téléphones.

### Mon personnage

Accueil, salon ou réglages > « Mon personnage ». Chaque joueur compose, en pixel art, son
personnage (peau, coiffure, barbe, chapeau, accessoire, tenue et couleurs), le dos de ses cartes et
le motif de ses jetons. Toute la table les voit, et on peut en changer pendant la partie. La couleur
d'un jeton indique toujours sa valeur : seuls son motif et ses marques changent.

Les visages apparaissent dans le salon et dans les designs Classique, Console de poche, Débutant
light et Réaliste ; les dos de cartes dans tous ; les jetons dans Classique et Réaliste. Sans choix,
rien ne change. Un hôte resté à une version plus ancienne ne transmet pas les apparences.

### Réglages

Sons et volume (avec un bouton d'essai), vibrations, « Animations réduites », « Tous les sons sur
cet appareil ». « Choisir les sons » coupe une famille à la fois : radio, musique des créatures,
jetons et cartes, alerte du minuteur, gestes des joueurs, décor du saloon. Le téléphone vibre quand
c'est à vous de jouer ; Safari sur iPhone ne permet pas aux pages web de vibrer. Sur Android, l'appli s'entend aussi en mode silencieux ou vibreur, sauf si « Suivre
le mode silencieux » est activé. Par défaut, chaque téléphone ne joue que ses propres sons (ses mises, son minuteur) et l'hôte joue
les sons de la table (distribution, tableau, gains), pour éviter l'écho de 8 téléphones posés
côte à côte.

## Développement : commandes

```sh
# Qualité
dart format lib test tool integration_test packages
flutter analyze                                  # zéro avertissement attendu

# Tests
flutter test                                     # appli : protocole, crypto, hôte, client, écrans
(cd packages/poker_engine && dart analyze && dart test)   # moteur de jeu

# Simulation : bots, coupures réseau (« chaos »), vérification des invariants à chaque message
dart run tool/simulate.dart --bots 8 --hands 1000 --seeds 1,2,3 --chaos --scale 0.005
dart run tool/simulate.dart --help               # affiche les options

# Captures d'écran des écrans principaux (dans build/screenshots/, ou SCREENSHOT_DIR)
flutter test tool/screenshots/screenshots_test.dart

# Test d'intégration (partie de démonstration de bout en bout)
flutter test integration_test/demo_test.dart -d <identifiant-du-téléphone>
flutter test integration_test/demo_test.dart -d linux
xvfb-run -a flutter test integration_test/demo_test.dart -d linux   # sans écran

# Captures des designs (dans build/screenshots/designs/ ; DESIGN=console pour un seul)
flutter test tool/screenshots/designs_test.dart

# Refaire les sons du design réaliste (Playwright et ffmpeg)
node tool/sounds/render.mjs

# Régénérer les sons de remplacement (assets/sounds/, WAV 16 bits mono)
dart run tool/generate_placeholder_sounds.dart
```

Les sons de `assets/sounds/` sont des bips synthétisés. Remplacez-les librement par de vrais
enregistrements WAV de même nom.

**Vérifications sur appareils réels** : le code natif (Kotlin, Swift) et le comportement réseau
réel ne se testent qu'en partie automatiquement. La liste à suivre, mode par mode, est dans
[`docs/TESTS_APPAREILS.md`](docs/TESTS_APPAREILS.md).

## Architecture

```
packages/poker_engine/      moteur de jeu en Dart pur, sans entrée-sortie
  lib/src/cards/            cartes, paquet mélangé par un générateur sûr
  lib/src/evaluator/        évaluation des mains (testée sur les 2 598 960 mains de 5 cartes)
  lib/src/config/           jetons, structure de blinds, configuration de table
  lib/src/game/             main en cours, pots secondaires, positions, partie complète
  lib/src/views/            vues filtrées (chaque joueur ne voit que ses cartes)
lib/
  network/protocol/         messages JSON versionnés, enveloppe, erreurs, QR code
  network/crypto/           X25519, HKDF, AES-GCM, empreinte et code de vérification
  network/server/           TableHost (arbitre de la partie, minuteurs) et PokerServer (HTTP + WebSocket)
  network/client/           PokerClient (synchro d'horloge, battement, reconnexion), modèle de table
  network/simulation/       bots, chaos réseau, vérification des invariants
  platform/                 canaux natifs : point d'accès, Wi-Fi, écran allumé, mode sonnerie
  app/                      thème, textes, réglages, session (Riverpod), sons
  features/                 écrans : accueil, création, salon, rejoindre, connexion, design, table
  features/table/designs/   designs de la table : modèle commun (DesignModel, DesignHost) et un
                            fichier par design ; help/ (chances, combinaisons, Pif) et
                            realistic/ (scène en pixels, mise en scène, créatures, statistiques)
android/app/src/main/kotlin/fr/pokerlocal/app/   HotspotHandler, WifiHandler, DeviceHandler
ios/Runner/AppDelegate.swift                     canaux Wi-Fi (NEHotspotConfiguration) et écran
docs/PLAN.md                plan détaillé, contraintes et décisions
docs/PROTOCOLE.md           protocole réseau et chiffrement
docs/TESTS_APPAREILS.md     vérifications sur appareils réels
```

Principes :

- **L'hôte fait autorité** : lui seul mélange, distribue et applique les règles. Chaque client
  reçoit une vue filtrée (jamais les cartes des autres avant l'abattage).
- **L'interface de l'hôte est un client comme les autres**, connecté en boucle locale
  `127.0.0.1` avec le même protocole ; seules les commandes d'administration sont des appels
  directs.
- **Animations dérivées de l'état** : l'état reçu est appliqué tout de suite, et un planificateur
  pur compare deux états successifs pour décider des animations et des sons. Un nouvel état
  termine les animations en cours, donc l'affichage ne prend jamais de retard.

## Limites connues

Elles viennent des systèmes, pas de choix de l'appli. Le détail et les solutions retenues sont
dans [`docs/PLAN.md`](docs/PLAN.md), section des contraintes (C1 à C13).

- **Hôte iPhone** : iOS ne permet ni de créer un point d'accès par programme ni de lire le nom
  et le mot de passe du partage de connexion (d'où la saisie facultative). Si l'appli de l'hôte
  passe en arrière-plan, iOS la suspend et la table s'arrête : il faut la garder au premier
  plan. Le partage de connexion iPhone peut être limité à environ 5 appareils selon le modèle et
  l'opérateur : au-delà, préférez le mode « même Wi-Fi » ou un hôte Android.
- **Point d'accès Android** : nom, mot de passe, bande (2,4 ou 5 GHz) et sécurité (WPA2 ou WPA3)
  sont imposés par le système et changent à chaque table. Un téléphone limité au 2,4 GHz peut ne
  pas voir un point d'accès en 5 GHz : passez alors au mode « même Wi-Fi ». Le partage de
  connexion classique doit être coupé.
- **Connexion Wi-Fi automatique** : Android et iOS affichent toujours leur propre boîte de
  confirmation. Sur iOS, elle exige un compte Apple Developer payant (voir l'installation).
- **Transport** : `ws://` sans TLS (aucun certificat possible sans infrastructure). La
  confidentialité et l'intégrité viennent du chiffrement AES-GCM de chaque message.
- **Sons** : WAV et MP3 (iOS ne lit pas l'OGG). Sur Android, le mode silencieux ou vibreur
  ne coupe les sons que si le joueur l'a demandé (petit canal natif). Sur iPhone, le bouton
  silencieux les coupe toujours.
- **Plantage de l'hôte** : la partie est gardée en mémoire sur le téléphone de l'hôte. Si son
  appli est tuée, la partie est perdue (une sauvegarde entre deux mains est une évolution
  possible).
- **Scanner QR** : le modèle de lecture est embarqué dans l'appli, aucun téléchargement à
  l'exécution.
- **iOS non compilé pendant le développement** : le code Swift, l'`Info.plist` et le projet Xcode
  ont été écrits sans Mac. La première compilation sur Mac, puis la liste
  [`docs/TESTS_APPAREILS.md`](docs/TESTS_APPAREILS.md), restent à faire.

## Avancement du projet

| Phase | Contenu | État |
|---|---|---|
| 1 | Plan détaillé ([`docs/PLAN.md`](docs/PLAN.md)) | terminée |
| 2 | Moteur de jeu `packages/poker_engine` et ses tests | terminée |
| 3 | Protocole chiffré, hôte WebSocket, client, simulation ([`docs/PROTOCOLE.md`](docs/PROTOCOLE.md)) | terminée |
| 4a | Écrans : accueil, création, salon, connexion, table | terminée |
| 4b | Animations, sons générés, vibrations | terminée |
| 5 | Canaux natifs Android (Kotlin) et iOS (Swift), manifeste, `Info.plist` | terminée (Android compilé, iOS à compiler sur Mac) |
| 6 | Reconnexion et alertes réseau, cycle de vie, banque de temps, accessibilité, test d'intégration, documentation | terminée |
| 7 | Designs de la table au choix du joueur, regards et cartes montrées par choix | terminée (à essayer sur de vrais téléphones) |
