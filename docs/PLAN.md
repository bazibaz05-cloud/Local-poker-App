# Poker Local — Plan détaillé (phase 1)

> **Statut : proposition à valider.** Aucun code n'est écrit avant votre accord.
> Rédigé le 20 décembre 2026.

## 0. En bref

- Application Flutter (Android 10+ / iOS 16+) de Texas Hold'em No-Limit, 2 à 8 joueurs,
  jetons fictifs, **sans internet ni serveur distant**.
- Un téléphone **hôte** fait tourner un serveur WebSocket local qui fait autorité ; les autres
  téléphones sont des **clients** qui affichent l'état et envoient des intentions.
- Toute la logique de jeu est en Dart pur dans `packages/poker_engine`.
- Protocole JSON chiffré de bout en bout : X25519 + HKDF-SHA256 + AES-256-GCM.
- Un **mode simulation** (hôte + N bots sur de vrais WebSockets locaux) permet de jouer des
  milliers de mains sans téléphone.
- Travail en 6 phases, avec une validation de votre part à la fin de chaque phase.
- **Section 2** : les contraintes techniques qui m'obligent à adapter certains points.
  **Section 14** : les décisions que je vous demande de valider.

---

## 1. Versions et environnement

| Élément | Version visée | Remarque |
|---|---|---|
| Flutter | **3.50.3** (stable du 10/12/2026) | vérifiée sur le canal officiel |
| Dart | 3.14.3 | fourni avec Flutter |
| `flutter_riverpod` | ^3.5.0 | imposé |
| `web_socket_channel` | ^3.0.3 | imposé |
| `cryptography` | ^2.9.0 | imposé (X25519, HKDF, AES-GCM, SHA-256) |
| `qr_flutter` | ^4.1.0 | imposé |
| `mobile_scanner` | ^7.5.1 | imposé |
| `audioplayers` | ^6.8.1 | imposé (je ne propose pas mieux, voir §9.7) |
| Android | minSdk 29 (Android 10), targetSdk = dernière stable | |
| iOS | deployment target 16.0 | |

**Ce que je peux faire dans ce conteneur (Linux) :** `flutter analyze`, `flutter test`,
`dart test`, le mode simulation, et éventuellement lancer l'appli en version Linux desktop
pour faire des captures d'écran du mode démo.

**Ce que je ne peux pas faire ici :**
- Compiler le code Kotlin : le SDK Android se télécharge depuis `dl.google.com`, que le réseau
  de cet environnement bloque. Je demanderai l'autorisation d'accéder à cet hôte au début de la
  phase 5.
- Compiler le code Swift : il faut macOS et Xcode, donc votre Mac ou une CI GitHub sur un
  runner macOS.
- Tester sur de vrais téléphones (Wi-Fi, point d'accès, caméra, son, vibrations). Je fournirai
  des procédures de test précises, et la simulation couvre toute la logique réseau sur de vrais
  sockets locaux.

---

## 2. Contraintes techniques et alternatives proposées

Vous m'avez demandé de signaler ce qui ne peut pas être fait exactement comme demandé.

| # | Contrainte | Ce que je propose |
|---|---|---|
| C1 | **Hôte iOS** : en plus de l'absence de point d'accès par programme, iOS **ne permet pas de lire** le nom ni le mot de passe du partage de connexion. | L'hôte iOS peut saisir le nom et le mot de passe (affichés dans Réglages > Partage de connexion) pour les inclure dans le QR, et l'appli les mémorise. S'il ne les saisit pas, le QR ne contient pas de bloc Wi-Fi et les joueurs rejoignent le réseau à la main. |
| C2 | **Hôte iOS en arrière-plan** : iOS suspend l'appli, donc le serveur s'arrête. Le partage de connexion iPhone peut aussi être limité à environ 5 appareils selon le modèle et l'opérateur (à vérifier), ce qui ne suffirait pas pour 8 joueurs. Il exige aussi un forfait mobile qui l'autorise. | Écran allumé et appli au premier plan, avec un avertissement clair. Au-delà de 5 joueurs avec un hôte iPhone, on recommande le mode « même Wi-Fi » ou un hôte Android. |
| C3 | **Point d'accès Android (`LocalOnlyHotspot`)** : le système choisit lui-même le SSID, le mot de passe, la bande (2,4 ou 5 GHz) et la sécurité (WPA2 ou WPA3). Ils changent à chaque démarrage et un appareil limité au 2,4 GHz peut ne pas voir le réseau. Il faut aussi la permission de localisation **et** la localisation activée sur Android 10 à 12, ou `NEARBY_WIFI_DEVICES` sur Android 13+. Enfin, le partage de connexion classique ne doit pas être actif. | Le QR est régénéré à chaque démarrage. J'ajoute au QR un champ **`sec`** (type de sécurité), indispensable au client Android pour choisir entre `setWpa2Passphrase` et `setWpa3Passphrase`. Chaque échec reçoit un message précis (permission, localisation désactivée, mode incompatible…) et l'appli propose le mode « même Wi-Fi » en repli. |
| C4 | **Client Android (`WifiNetworkSpecifier`)** : le système affiche **toujours** une boîte de confirmation (impossible à contourner pour une appli normale). La connexion ne dure que tant que l'appli garde sa requête active. | On garde la requête active pendant toute la partie, puis on la libère à la sortie. En repli manuel, le joueur se connecte au Wi-Fi dans les Réglages et l'appli **lie quand même le processus** à ce réseau. Sinon, avec les données mobiles actives, Android peut envoyer le trafic par le réseau mobile parce que le Wi-Fi n'a pas internet. |
| C5 | **Client iOS (`NEHotspotConfiguration`)** : l'entitlement « Hotspot Configuration » exige, à ma connaissance, un compte **Apple Developer payant** (il n'est pas disponible avec une « Personal Team » gratuite), à vérifier sur votre compte. iOS affiche aussi sa propre confirmation et demande la permission « Réseau local » (iOS 14+) à la première connexion. | Si l'entitlement n'est pas disponible, le client iOS se replie sur la connexion manuelle au Wi-Fi, guidée à l'écran. Si la permission « Réseau local » est refusée, un écran explique comment la réactiver. |
| C6 | **Repli IP/port et chiffrement** : sans QR, le client ne connaît pas la clé publique de l'hôte, ce qui casse l'authentification de l'hôte prévue par le QR. | J'ajoute un message **`HELLO`** en clair, envoyé par l'hôte à l'ouverture de chaque connexion, qui contient sa clé publique, plus un **code de vérification** de 8 caractères affiché sur l'écran de l'hôte (empreinte SHA-256 de la clé et de l'identifiant de table). En saisie manuelle, le joueur tape IP, port et code, et le client vérifie l'empreinte avant d'envoyer quoi que ce soit. |
| C7 | **Transport** : `ws://` sans TLS, car on ne peut pas avoir de certificat sans infrastructure. | La confidentialité et l'intégrité sont assurées par la couche AES-GCM applicative. Seule l'enveloppe externe (version, table, numéro de séquence) circule en clair. |
| C8 | **Sons** : iOS ne lit pas nativement le format **OGG**. | Fichiers **WAV** uniquement. |
| C9 | **Mode silencieux** : sur iOS, la catégorie audio « ambient » le respecte toute seule. Sur Android, le mode silencieux ne coupe pas le volume « média » utilisé par `audioplayers`. | Un petit canal natif Android lit le mode sonnerie et suit ses changements. En mode silencieux ou vibreur, les sons sont coupés. **Modifié depuis** : seulement si le joueur active « Suivre le mode silencieux ». |
| C10 | **Écho** : 8 téléphones posés sur la même table qui jouent tous le même son forment un écho désagréable. | « Sons répartis » par défaut (décision D8). |
| C11 | **Arrière-plan et plantage** : une appli mise en arrière-plan perd ses sockets. Si l'appli de l'hôte est tuée, la partie, gardée en mémoire, est perdue en V1. | Les clients se reconnectent automatiquement au retour au premier plan grâce à leur jeton. Plus tard, l'hôte pourrait sauvegarder la partie entre deux mains (hors V1). |
| C12 | **Scanner QR hors ligne** : sur Android, `mobile_scanner` peut utiliser un modèle ML Kit téléchargé par les Play Services. | On garde le modèle **embarqué** (le comportement par défaut), donc aucun téléchargement à l'exécution. |
| C13 | **Ordre des phases** : la simulation de la phase 3 a besoin des minuteurs (temps dépassés) et de la reconnexion pour être réaliste. | Leurs **mécanismes protocolaires** passent en phase 3, et leur **interface** reste en phase 6. L'affichage et le scan du QR passent en phase 4, pour tester tout de suite sur le même Wi-Fi (décision D1). |

---

## 3. Architecture générale

```
┌──────────────────────── Téléphone hôte ─────────────────────────┐
│  UI Flutter du joueur hôte ── ws://127.0.0.1:8765 ──┐           │
│  Contrôles hôte (lancer, pause, exclure) ── appel direct ─┐     │
│                                                     ▼     ▼     │
│  PokerServer  (HttpServer + WebSocketTransformer, port 8765)    │
│     └─ SecureChannel par connexion (AES-GCM, anti-rejeu)        │
│  TableHost    (salon, sièges, minuteurs, pause, vues par joueur)│
│     └─ poker_engine (Dart pur : règles, pots, évaluateur)       │
│  Plateforme   (Kotlin : point d'accès / iOS : guide manuel)     │
└─────────────────────────────────────────────────────────────────┘
              ▲  Wi-Fi local : point d'accès de l'hôte ou Wi-Fi commun
              │  trames JSON, contenu chiffré
┌─────────────┴──────────── Téléphone client ─────────────────────┐
│  Widgets ← providers Riverpod ← ClientTableModel ← PokerClient  │
│  PokerClient : web_socket_channel, SecureChannel, heartbeat,    │
│                synchro d'horloge, reconnexion                   │
│  Plateforme : connexion Wi-Fi (Kotlin / Swift)                  │
└─────────────────────────────────────────────────────────────────┘
```

**Principes :**
1. **L'hôte fait autorité.** Le client ne calcule jamais rien qui compte : il affiche l'état et
   envoie des intentions, que l'hôte valide une par une.
2. **Couches strictes.** `poker_engine` (règles, sans temps ni réseau) ← `TableHost` (temps,
   joueurs, vues) ← `PokerServer` (transport). Côté client : `PokerClient` → `ClientTableModel`
   → providers → widgets.
3. **`lib/network` est en Dart pur** (aucun import Flutter), ce qui permet de le faire tourner
   en ligne de commande et dans les tests. Un test vérifie cette règle, ainsi que l'absence de
   Flutter et de réseau dans `poker_engine`.
4. **Le temps est injectable** (`Clock` et planificateur) : les tests des minuteurs sont
   déterministes et instantanés.
5. **L'hôte-joueur est un client comme les autres.** Son interface se connecte en boucle locale
   avec le même protocole et le même chiffrement : un seul chemin de code, et son UI ne voit que
   ce que voit n'importe quel joueur. Les commandes d'administration (lancer, pause, exclure)
   sont des appels directs en mémoire au `TableHost`, donc impossibles à usurper par le réseau.
6. **Les animations sont une couche décorative**, dérivée des événements reçus (§9.6).

---

## 4. Structure du projet

```
poker_local/
├── pubspec.yaml
├── analysis_options.yaml          flutter_lints + strict-casts / strict-inference / strict-raw-types
├── README.md                      (phase 6) installation, tests sur vrais appareils
├── docs/
│   ├── PLAN.md                    ce document
│   └── PROTOCOLE.md               (phase 3) spécification complète du protocole
├── assets/sounds/                 12 fichiers WAV de remplacement (§9.7)
├── tool/
│   ├── simulate.dart              mode simulation en ligne de commande
│   └── generate_placeholder_sounds.dart   génère les bips WAV (Dart pur)
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart               MaterialApp, ProviderScope, locale fr
│   │   ├── router.dart            routes nommées (Navigator, sans paquet externe)
│   │   ├── theme.dart             tapis vert, contrastes, gros boutons
│   │   ├── textes.dart            tous les textes FR centralisés
│   │   ├── settings/              AppSettings, persistance, écran Réglages
│   │   └── feedback/              SoundService, HapticsService
│   ├── network/                   ⚠ Dart pur, aucun import Flutter
│   │   ├── protocol/              version, types de messages, enveloppe, payloads, erreurs, QR
│   │   ├── crypto/                identité de l'hôte, dérivation des clés, SecureChannel
│   │   ├── server/                PokerServer, ClientConnection, TableHost, minuteurs, Clock
│   │   ├── client/                PokerClient, ClockSync, ReconnectPolicy, ClientTableModel
│   │   └── simulation/            BotClient, stratégies de bots, SimulationRunner
│   ├── features/
│   │   ├── home/                  accueil, « Reprendre la partie »
│   │   ├── lobby/                 création, réseau de l'hôte, QR, salon, rejoindre, scan, saisie manuelle
│   │   ├── table/
│   │   │   ├── table_screen.dart
│   │   │   ├── layout/            positions des sièges sur l'ovale (calcul pur, testé)
│   │   │   ├── widgets/           siège, cartes communes, mes cartes, pots, barre d'action, curseur…
│   │   │   ├── chips/             ChipPainter, ChipStack
│   │   │   ├── cards/             CardPainter (cartes dessinées en code)
│   │   │   └── animations/        TableAnimator, jetons et cartes en vol, flip 3D, halo all-in
│   │   ├── result/                fin de main, fin de partie (classement)
│   │   └── connection/            écrans de connexion, d'erreur et de reconnexion
│   └── platform/
│       ├── hotspot_channel.dart   point d'accès Android
│       ├── wifi_channel.dart      connexion Wi-Fi Android / iOS, liaison au réseau
│       ├── device_channel.dart    écran allumé, mode sonnerie
│       └── local_address.dart     détection de l'IP locale
├── packages/
│   └── poker_engine/              Dart pur, ses propres tests (§5)
├── test/                          tests Flutter : protocole, crypto, hôte, client, simulation, widgets
├── integration_test/              partie complète app + bots sur émulateur ou appareil
├── android/                       Kotlin : HotspotHandler, WifiConnector, DeviceHandler
├── ios/                           Swift : WifiConnector, DeviceHandler, Runner.entitlements
└── linux/                         (optionnel, développement uniquement) mode démo et captures
```

J'ajoute trois dossiers à ceux que vous aviez prévus dans `features/` : `result/` (fin de main
et de partie), `connection/` (erreur et reconnexion) et `settings/`, placé dans `app/` parce
qu'il est transversal.

---

## 5. `packages/poker_engine` : moteur de jeu

### 5.1 Contenu

| Module | Rôle |
|---|---|
| `cards/` | `Card` (rang, couleur), codage compact `"As"` = as de pique (`23456789TJQKA` + `shdc`), `Deck` mélangé par **Fisher-Yates** avec un `Random` injecté : `Random.secure()` en production, `Random(seed)` en test. |
| `evaluator/` | Évaluateur 5 à 7 cartes, `HandRank` comparable, libellés français (« Full aux Rois par les Dames »). |
| `config/` | `TableConfig` (jetons de départ, nombre maximum de joueurs), `BlindStructure` (niveaux PB/GB), `ChipSet` (valeurs et couleurs ARGB, découpage glouton), unité de jeton. |
| `game/` | `HandEngine` (machine à états d'une main), `Game` (suite de mains : bouton, blinds, éliminations, fin de partie), `LegalActions`, `PlayerAction`, `Pots`, `GameEvent` (classes scellées). |
| `views/` | Projection de l'état en **vue publique** (sans les cartes privées) et en **vue privée** par joueur. C'est ici que se joue la règle « un client ne reçoit jamais les cartes des autres » : elle est donc testée unitairement. |

Le moteur **ne connaît ni le temps ni le réseau**. Le dépassement de temps est une action
comme une autre (`timeout(siège)` : check si c'est possible, sinon fold). Le changement de
niveau de blinds est une commande prise en compte à la main suivante.

### 5.2 Règles implémentées

| Sujet | Règle |
|---|---|
| Bouton | Tirage au sort initial, puis **règle du bouton mort** (standard des tournois) : la grosse blind avance toujours d'un joueur, la petite blind et le bouton s'en déduisent, et personne ne saute sa grosse blind lors d'une élimination. Alternative plus simple possible (décision D4). |
| Tête-à-tête | Le bouton paie la petite blind et parle en premier préflop, en dernier après le flop. Le passage de 3 à 2 joueurs est géré. |
| Blind incomplète | Un joueur trop court pour sa blind est all-in pour ce qu'il a. Les autres doivent quand même suivre la grosse blind complète. |
| Mise minimale | Une grosse blind, sauf all-in. |
| Relance minimale | Incrément ≥ dernière relance complète (au départ, la grosse blind). Les montants sont des **« relance à »** (total de la mise sur le tour). |
| All-in incomplet | Il ne rouvre pas les enchères. Un joueur qui a déjà parlé ne peut que suivre ou se coucher, **sauf** s'il fait face à au moins une relance complète cumulée depuis sa dernière action (règle TDA, all-ins courts multiples compris). |
| Option de la grosse blind | Poster une blind ne compte pas comme avoir parlé : la grosse blind garde son option préflop. |
| Mise non suivie | Elle est rendue au miseur avant le calcul des pots. |
| Pots secondaires | Calculés par paliers de contribution totale. L'argent des joueurs couchés reste dans les pots qu'il a atteints (argent mort). Les pots consécutifs dont les ayants droit sont identiques sont fusionnés. |
| Abattage | Pots distribués du dernier pot secondaire au pot principal. Égalité : partage en unités de jeton, et les **jetons indivisibles** vont un par un aux gagnants dans l'ordre des sièges en partant de la gauche du bouton. |
| Tapis avant la fin | Quand toutes les enchères sont terminées et qu'au plus un joueur n'est pas all-in, les cartes sont retournées et le tableau est complété. |
| Unité de jeton | Égale à la plus petite valeur de jeton (1 par défaut). Jetons de départ, blinds et mises doivent en être des multiples. La création de table le vérifie. |
| Élimination et fin | Un joueur à 0 jeton en fin de main est éliminé et devient spectateur. En cas d'éliminations simultanées, le plus gros tapis au début de la main est mieux classé. La partie se termine quand il ne reste qu'un joueur. |

### 5.3 Évaluateur

- Évaluation directe de 7 cartes, sans tables précalculées : comptage par rang, masque binaire
  par couleur, détection de la quinte avec la roue A-2-3-4-5, de la couleur et de la quinte
  flush.
- Le résultat est codé en un entier comparable : catégorie, puis jusqu'à 5 rangs départageants.
- Les égalités sont exactes : deux mains au même entier se partagent le pot.

### 5.4 Tests (`dart test`)

| Fichier | Ce qu'il vérifie |
|---|---|
| `deck_test` | 52 cartes distinctes, mélange reproductible avec une graine, répartition statistique grossièrement uniforme. |
| `evaluator_categories_test` | Chaque catégorie, de la carte haute à la quinte flush royale, la roue, la quinte flush à l'as bas, couleur contre quinte, full contre couleur, etc. |
| `evaluator_kickers_test` | Kickers à chaque niveau, double paire avec kicker, brelan contre brelan, tableau qui joue (partage), cinquième carte ignorée. |
| `evaluator_exhaustive_test` | Les **2 598 960 mains de 5 cartes** : fréquences exactes par catégorie (40 quintes flush, 624 carrés, 3 744 fulls, …) et **7 462 classes** de valeur distinctes. |
| `evaluator_crosscheck_test` | 100 000 mains de 7 cartes tirées au hasard avec une graine : l'évaluateur 7 cartes est comparé au meilleur des 21 sous-ensembles de 5 cartes. |
| `betting_test` | Mise et relance minimales, relance trop petite refusée, all-in incomplet qui ne rouvre pas, all-ins courts cumulés qui rouvrent, option de la grosse blind, tour de checks, ordre de parole en tête-à-tête. |
| `side_pots_test` | 2, 3 et 4 all-ins de tailles différentes, argent mort des joueurs couchés, mise non suivie rendue, égalité dans un pot secondaire seulement, jetons indivisibles. |
| `button_test` | Rotation, bouton mort après élimination, passage au tête-à-tête, aucune grosse blind sautée. |
| `timeout_test` | Check automatique si possible, sinon fold. |
| `views_test` | Aucune vue publique ne contient de cartes privées avant l'abattage. |
| `fuzz_test` | 10 000 mains avec des actions légales aléatoires : conservation des jetons, aucun tapis négatif, chaque main se termine, la partie finit avec un seul joueur. |

---

## 6. Protocole

### 6.1 Contenu du QR code

```json
{ "v":1, "ssid":"AndroidShare_4821", "pwd":"x7k2m9q4", "sec":"wpa2",
  "ip":"192.168.43.1", "port":8765, "tableId":"K7Q2MX", "hostPubKey":"<base64url, 32 octets>" }
```

- Le champ `sec` est ajouté (`wpa2`, `wpa3` ou `wpa3t` pour le mode transition).
- `ssid`, `pwd` et `sec` peuvent valoir `null` : cela signifie qu'il n'y a pas de Wi-Fi à
  rejoindre (mode « même Wi-Fi », ou hôte iOS sans saisie).
- Port 8765 par défaut. S'il est occupé, l'hôte essaie 8766 à 8770, et le QR contient le port
  réellement utilisé.
- La paire de clés de l'hôte est générée à chaque nouvelle table : un QR ne sert que pour une
  table.

### 6.2 Trame

Chaque trame WebSocket est un objet JSON :

```json
{ "v":1, "tableId":"K7Q2MX", "seq":12, "ct":"<base64 : AES-GCM(message interne)>" }
```

Le message interne, une fois déchiffré, respecte le format demandé :

```json
{ "type":"PLAYER_ACTION", "seq":12, "tableId":"K7Q2MX", "payload":{ … } }
```

- `seq` et `tableId` doivent être identiques dans l'enveloppe et dans le message interne.
- Les seules trames en clair sont `HELLO` et un `ERROR` envoyé avant la fin de la poignée de
  main, sous la forme `{ "v", "tableId", "seq", "type", "payload" }`.
- La première trame d'un client contient en plus `cpk`, sa clé publique éphémère.
- Le format de l'enveloppe ne changera jamais d'une version à l'autre, pour qu'on puisse
  toujours lire `v` et refuser poliment.
- Taille maximale d'une trame : 64 Kio.

### 6.3 Poignée de main et chiffrement

```
Client                                              Hôte
  │  (connaît hostPubKey par le QR,                   │
  │   ou par le code de vérification)                 │
  │ ────────── ouverture WebSocket ─────────────────► │
  │ ◄────────── HELLO (clair) : v, tableId, hostPubKey│
  │  vérifie hostPubKey (QR) ou son empreinte (code)  │
  │  génère une paire X25519 éphémère                 │
  │  dérive ses clés                                  │
  │ ── {v, tableId, seq:1, cpk, ct: JOIN ou RECONNECT}│
  │                       refuse une cpk déjà vue     │
  │                       dérive les mêmes clés       │
  │                       déchiffre et valide         │
  │ ◄──────────── JOIN_ACK (chiffré)                  │
  │ ◄──────────── LOBBY_STATE ou TABLE_STATE …        │
```

- **Secret partagé** : `X25519(clé privée éphémère du client, clé publique de l'hôte)`. Un
  secret entièrement nul (point de petit ordre) est rejeté.
- **Dérivation** : HKDF-SHA256, avec pour sel `"poker-local/v1|" + tableId` et pour info
  `cpk ‖ hostPubKey`. On obtient 64 octets : `k_c2s` (client vers hôte) et `k_s2c` (hôte vers
  client).
- **AES-256-GCM** : le nonce de 12 octets est formé de la direction sur 4 octets et de `seq`
  sur 8 octets. Les données associées valent `v|tableId|seq|direction`, et l'étiquette fait
  16 octets.
- **Anti-rejeu** :
  - dans une connexion, `seq` doit augmenter de exactement 1 dans chaque direction ;
  - d'une connexion à l'autre, l'hôte refuse toute clé `cpk` déjà vue pour cette table. Rejouer
    une connexion enregistrée est donc impossible.
- **Ce que le chiffrement protège** : un voisin qui connaît le mot de passe Wi-Fi ne peut ni
  lire les cartes ni modifier les actions, et un faux hôte ne peut pas se faire passer pour le
  vrai.
- **Ce qu'il ne protège pas** :
  - un hôte malveillant (il est de confiance par hypothèse) ;
  - quelqu'un qui photographie le QR, qui peut rejoindre le salon (l'hôte peut l'exclure) ;
  - un regard par-dessus l'épaule (d'où l'appui long sur les cartes).

### 6.4 Messages

| Type | Sens | Contenu principal |
|---|---|---|
| `HELLO` *(ajouté)* | H → C, clair | `v`, `minV`, `maxV`, `tableId`, `hostPubKey` |
| `JOIN` | C → H | `pseudo`, `appVersion` |
| `RECONNECT` | C → H | `playerToken`, `lastStateVersion` |
| `JOIN_ACK` | H → C | `playerId`, `playerToken` (128 bits aléatoires), `reconnected`, `tableConfig`, `chipSet`, `hostTime` |
| `LOBBY_STATE` | H → tous | joueurs (id, pseudo, connecté), maximum, configuration, l'hôte joue ou non |
| `START_GAME` | H → tous | attribution des sièges, bouton initial, structure des blinds |
| `DEAL_PRIVATE` | H → 1 joueur | `handNumber`, `cards[2]` |
| `TABLE_STATE` | H → tous | instantané public complet (§6.5) et `events` depuis la version précédente |
| `ACTION_REQUEST` | H → 1 joueur | `requestId`, `handNumber`, actions légales (`fold`, `check`, `callAmount`, `minRaiseTo`, `maxRaiseTo`), `deadline` (heure de l'hôte), banque de temps restante, `usingTimeBank` |
| `PLAYER_ACTION` | C → H | `requestId`, `handNumber`, `kind` (`fold`, `check`, `call`, `bet`, `raise`, `allin`), `amount` (total « à ») |
| `SHOWDOWN` | H → tous | mains révélées : siège, cartes, catégorie, libellé |
| `HAND_RESULT` | H → tous | pots (montant, gagnants et parts, libellé de la main), tapis après la main, éliminés |
| `GAME_OVER` *(ajouté)* | H → tous | classement final |
| `LEAVE` *(ajouté)* | C → H | départ volontaire |
| `PING` / `PONG` | C ↔ H | `t0` / `t0` et `hostTime` |
| `ERROR` | H → C | `code`, `message` (en français), `details` |

L'instantané `TABLE_STATE` contient :
- `stateVersion`, le numéro de main et le tour d'enchères ;
- le tableau, le bouton, la petite et la grosse blind ;
- pour chaque siège : pseudo, tapis, mise du tour, statut (actif, couché, all-in, éliminé,
  déconnecté, absent), présence de cartes, banque de temps ;
- les pots et leurs ayants droit, la mise courante, le siège qui doit parler et son `deadline` ;
- la pause, le niveau de blinds actuel et le suivant, `levelEndsAt` (ou le temps restant si la
  partie est en pause).

Les **événements publics** (`BLINDS`, `DEAL`, `BET`, `FOLD`, `CHECK`, `COLLECT`, `BOARD`,
`AWARD`, `LEVEL_UP`, `PAUSE`, …) servent à déclencher les animations et les sons. Si le client
voit un trou dans `stateVersion`, par exemple après une reconnexion, il affiche directement
l'instantané, sans animation.

### 6.5 Déroulé d'une main (côté réseau)

1. Début de la main : `TABLE_STATE` (événement `BLINDS`), puis `DEAL_PRIVATE` à chaque joueur,
   puis `TABLE_STATE` (événement `DEAL`).
2. Pour chaque action : `ACTION_REQUEST` au joueur concerné, et `TABLE_STATE` à tous (avec le
   siège qui parle et son `deadline`).
3. Le joueur répond par `PLAYER_ACTION`. L'hôte valide, puis envoie un `TABLE_STATE`
   (événement `BET`, `CHECK`, …).
4. Fin d'un tour : `TABLE_STATE` (événement `COLLECT`, puis `BOARD`).
5. Fin de la main : `SHOWDOWN` s'il y a abattage, puis `HAND_RESULT` et `TABLE_STATE`
   (événements `AWARD`).
6. Pause entre les mains, puis main suivante, ou `GAME_OVER`.

### 6.6 Validation de chaque action par l'hôte

L'hôte vérifie, dans cet ordre :
1. la connexion est authentifiée et correspond à un joueur assis ;
2. la partie n'est pas en pause ;
3. `handNumber` correspond et `requestId` est la requête en cours ;
4. c'est bien le tour de ce joueur ;
5. `kind` fait partie des actions légales ;
6. `amount` est un entier, multiple de l'unité de jeton, compris entre `minRaiseTo` et
   `maxRaiseTo` (ou exactement le tapis) ;
7. l'action arrive avant `deadline` plus une tolérance invisible de 500 ms pour la latence.

En cas d'échec, l'hôte renvoie `ERROR` avec un code précis et un `ACTION_REQUEST` identique,
sans changer le `deadline`. Une action en double après une reconnexion porte un `requestId`
périmé : elle est ignorée.

### 6.7 Heartbeat et déconnexion

- Le client envoie `PING` toutes les 3 s, et l'hôte répond `PONG` immédiatement.
- L'hôte considère un joueur déconnecté s'il ne reçoit aucune trame pendant 10 s : il le marque
  « déconnecté » pour tous et ferme le socket. La partie continue, et son minuteur s'applique.
- Le client considère l'hôte perdu s'il ne reçoit aucune trame pendant 10 s. Il passe alors en
  reconnexion automatique.

### 6.8 Reconnexion

- Le `playerToken` est remis dans `JOIN_ACK`. Le client le garde en mémoire et sur le disque,
  avec l'IP, le port, la table et la clé de l'hôte.
- Au retour, le client génère une nouvelle paire éphémère et envoie `RECONNECT`. Si une
  ancienne connexion « zombie » existe encore, l'hôte la ferme.
- L'hôte renvoie `JOIN_ACK` (avec `reconnected` à vrai), puis `TABLE_STATE`, puis
  `DEAL_PRIVATE` si une main est en cours, puis `ACTION_REQUEST` (avec le `deadline` restant) si
  c'est son tour. Le joueur retrouve sa place, ses jetons et ses cartes.
- Côté client, les tentatives s'enchaînent à 0,5, 1, 2, 3 puis 5 s pendant 2 minutes, puis un
  écran d'erreur propose des choix (§9.2). Au retour au premier plan, la reconnexion est
  immédiate.
- Si l'appli a été tuée, l'accueil propose « Reprendre la partie en cours ».

### 6.9 Synchronisation d'horloge

- Chaque `PONG` donne un échantillon :
  - temps aller-retour `rtt = t1 − t0` ;
  - décalage `offset = hostTime − (t0 + t1) / 2`.
- Le client retient le décalage de l'échantillon au plus petit aller-retour parmi les 8
  derniers, ce qui filtre les pics de latence.
- Temps affiché : `deadline − (maintenant + offset)`. L'affichage n'est que cosmétique : seul
  l'hôte décide de l'expiration.

### 6.10 Versions

- L'hôte annonce `minV` et `maxV` dans `HELLO`. Le client vérifie aussi le `v` du QR avant même
  de se connecter.
- Version incompatible : `ERROR VERSION_INCOMPATIBLE` en clair, avec un message du type « Cette
  table utilise une autre version de Poker Local (v2). Mettez à jour l'application sur tous les
  téléphones. », puis fermeture avec le code WebSocket 4001.

### 6.11 Codes d'erreur

`VERSION_INCOMPATIBLE`, `TRAME_INVALIDE`, `TABLE_INCONNUE`, `DECHIFFREMENT_IMPOSSIBLE`,
`REJEU_DETECTE`, `TABLE_PLEINE`, `PARTIE_DEJA_LANCEE`, `PSEUDO_PRIS`, `PSEUDO_INVALIDE`,
`JETON_JOUEUR_INVALIDE`, `EXCLU_PAR_HOTE`, `PAS_VOTRE_TOUR`, `ACTION_PERIMEE`,
`ACTION_INTERDITE`, `MONTANT_INVALIDE`, `TEMPS_ECOULE`, `PARTIE_EN_PAUSE`, `ERREUR_INTERNE`.

---

## 7. Hôte : `TableHost`, minuteurs, pause, rythme

- **Salon :**
  - pseudos uniques (sans tenir compte des majuscules), 1 à 12 caractères ;
  - l'hôte peut exclure un joueur ;
  - le lancement exige au moins 2 joueurs ;
  - les sièges sont tirés au sort au lancement ;
  - après le lancement, seuls les `RECONNECT` sont acceptés (décision D5).
- **Minuteur d'action** (30 s par défaut, réglable de 10 à 120 s). À l'expiration :
  - si le joueur a une banque de temps, elle s'enclenche automatiquement (décision D7) : un
    nouveau `ACTION_REQUEST` part avec `usingTimeBank` à vrai et un nouveau `deadline`, et le
    temps consommé est décompté ;
  - sinon, le moteur applique `timeout` : check si c'est possible, sinon fold.
- **Joueur absent** (décision D6) : après 2 dépassements de temps consécutifs, le joueur passe
  « absent ». Ses actions automatiques deviennent immédiates et ses blinds continuent d'être
  payées. Il revient dès qu'il agit ou touche « Je suis de retour ».
- **Niveaux de blinds** (option à la création) : un minuteur sur l'hôte. Le nouveau niveau
  s'applique à la main suivante, avec un événement `LEVEL_UP`. Plusieurs préréglages et une
  structure modifiable.
- **Pause** (hôte uniquement) :
  - elle fige le minuteur d'action (le temps restant est mémorisé), le minuteur de niveaux et
    la pause entre les mains ;
  - les actions sont refusées (`PARTIE_EN_PAUSE`), mais les heartbeats continuent ;
  - à la reprise, l'échéance devient « maintenant + temps restant ».
- **Rythme**, décidé par l'hôte et identique pour tous :
  - 4 s entre deux mains, plus 1 s par pot secondaire ;
  - 1,5 s entre les tours lors d'un tapis avant la fin.

  Les animations des clients se calent dans ces délais, mais ne les conditionnent **jamais**.
- **Vues** : `TableHost` construit un `TABLE_STATE` public (le même pour tous) et un
  `DEAL_PRIVATE` par joueur, à partir des projections du moteur.

---

## 8. Mode simulation

- **`SimulationRunner`** démarre `PokerServer` et `TableHost` sur `127.0.0.1`, sur un port
  aléatoire, puis N `BotClient` (2 à 8).
- Chaque bot utilise le vrai `PokerClient`, avec un vrai WebSocket et le vrai chiffrement.
- **Stratégies de bots** : aléatoire légal, prudent, agressif, et « tapis fréquent » pour
  multiplier les pots secondaires.
- **Mode chaos** :
  - déconnexions et reconnexions aléatoires ;
  - actions invalides et actions en double ;
  - réponses trop lentes, qui provoquent des dépassements de temps ;
  - tentatives de rejeu de trames.
- **Horloge accélérée** : les minuteurs sont réduits (par exemple 200 ms pour l'action).
- **Invariants vérifiés en continu :**
  - conservation totale des jetons ;
  - aucun bot ne reçoit les cartes d'un autre avant `SHOWDOWN`, et `SHOWDOWN` ne contient que
    les joueurs encore en lice ;
  - chaque main se termine ;
  - chaque erreur reçue est une erreur attendue ;
  - la partie finit avec un vainqueur.
- **Rapport** : mains jouées, abattages, pots secondaires, partages, dépassements de temps,
  reconnexions, durée.
- **Trois façons de la lancer :**
  1. `dart run tool/simulate.dart --bots 6 --hands 500 --seed 42 --chaos`
  2. `flutter test test/simulation/`
  3. « Partie de démonstration » dans l'appli (version de debug) : vous jouez contre des bots,
     sur desktop ou sur téléphone. Très utile pour mettre au point l'interface.

---

## 9. Interface

### 9.1 Navigation et état

- **Navigation** : `Navigator` avec routes nommées, sans paquet de routage. Les changements de
  phase de connexion (salon, partie, reconnexion) déclenchent les transitions.
- **Riverpod 3, sans génération de code** (`Notifier` et `AsyncNotifier`) :

  | Provider | Rôle |
  |---|---|
  | `settingsProvider` | réglages, persistés |
  | `soundServiceProvider`, `hapticsProvider` | sons et vibrations |
  | `hostSessionProvider` | côté hôte : point d'accès, serveur, `TableHost`, commandes d'administration |
  | `connectionProvider` | étapes Wi-Fi → socket → poignée de main → salon ou partie → reconnexion ou échec |
  | `lobbyProvider`, `tableProvider` | état du salon et de la table (`ClientTableModel`) |
  | `myCardsProvider`, `actionRequestProvider` | mes cartes et la requête d'action en cours |
  | `clockOffsetProvider` | décalage d'horloge avec l'hôte |

### 9.2 Écrans

1. **Accueil** :
   - « Créer une table » et « Rejoindre une table » ;
   - « Reprendre la partie », si un jeton récent existe ;
   - Réglages ;
   - en debug : « Partie de démonstration ».
2. **Création** :
   - jetons de départ, petite et grosse blind ;
   - niveaux de blinds (activés ou non, durée, structure modifiable, préréglages Rapide,
     Normal et Lent) ;
   - minuteur d'action, banque de temps, nombre maximum de joueurs ;
   - « Je joue aussi » et pseudo ;
   - section « Avancé » : valeurs et couleurs des jetons.
3. **Réseau de l'hôte** :
   - sur Android : « Créer un point d'accès » (automatique) ou « Tout le monde est sur le même
     Wi-Fi » ;
   - sur iOS : guide illustré pour activer le partage de connexion, champs facultatifs nom et
     mot de passe, ou « même Wi-Fi » ;
   - dans tous les cas, l'état est affiché, avec des messages d'erreur précis.
4. **Salon de l'hôte** :
   - grand QR code, **code de vérification** et IP:port lisibles pour le repli manuel ;
   - liste des joueurs, avec un bouton pour exclure ;
   - « Lancer la partie ».
5. **Rejoindre** :
   - scan du QR (avec la permission caméra) ;
   - « Saisie manuelle » : IP, port (8765 par défaut) et code de vérification ;
   - pseudo, mémorisé.
6. **Connexion** : étapes cochées une à une (« Connexion au Wi-Fi “…” », « Connexion à la
   table », « Sécurisation », « Entrée dans le salon »), puis le salon d'attente.
7. **Table** (§9.3).
8. **Fin de main** : panneau avec les mains révélées, le libellé de chaque main, le ou les
   gagnants et la répartition de chaque pot. Il se ferme au début de la main suivante.
9. **Fin de partie** : classement.
10. **Erreur et reconnexion** :
    - un bandeau « Connexion perdue — reconnexion… » pendant les tentatives automatiques ;
    - puis un écran qui explique la cause et propose « Réessayer », « Se reconnecter au Wi-Fi »,
      « Saisir l'adresse » ou « Quitter ».
11. **Réglages** (§9.9).

### 9.3 Table (portrait)

Cette section décrit le design « Classique ». Les cinq autres designs, au choix de chaque joueur,
viennent des maquettes et sont décrits dans le README (« Designs de la table »).

- **Ovale** : les sièges sont répartis sur une ellipse plus haute que large, et je suis
  toujours en bas, au centre. Les positions sont précalculées pour 2 à 8 joueurs, par un calcul
  pur et testé.
- **Chaque siège** affiche l'avatar (initiales), le pseudo, le tapis, le badge D, PB ou GB, le
  statut (couché, absent, déconnecté), l'anneau du minuteur et le halo all-in.
- **Zone de mise** : entre le siège et le centre, avec la pile de jetons et le montant exact.
- **Centre** : les 5 cartes communes, le pot principal et les pots secondaires (piles et
  montants).
- **Mes cartes** :
  - face cachée par défaut, **appui long pour les dévoiler**, cachées dès qu'on relâche ;
  - libellé de ma meilleure main actuelle visible seulement pendant l'appui.
- **Barre d'action**, avec des boutons d'au moins 56 dp :
  - « Se coucher », « Parole » ou « Suivre 200 », « Miser » ou « Relancer à … » ;
  - un panneau de mise avec un curseur calé sur l'unité de jeton, des boutons − et +, et les
    raccourcis ½ pot, ¾ pot, pot et Tapis.
- **En haut** : le niveau de blinds et le temps restant avant le niveau suivant. L'hôte y a
  aussi un menu (pause, terminer).
- **Pause** : un voile « Partie en pause » couvre la table. Chez l'hôte, il porte le bouton
  « Reprendre ».

### 9.4 Jetons

- **`ChipPainter`** dessine un disque avec un dégradé léger, un liseré intérieur, 6 rayures
  claires sur le bord et la valeur au centre quand la taille le permet. Pas d'image bitmap.
- **`ChipStack`** :
  - découpage **glouton**, du plus gros jeton au plus petit ;
  - piles légèrement décalées (petit décalage horizontal déterministe) ;
  - 10 jetons au maximum par pile, plusieurs piles côte à côte, nombre de piles plafonné ;
  - le montant exact toujours affiché.
- **Valeurs par défaut** : 1 blanc, 5 rouge, 25 vert, 100 noir, 500 violet, 1000 jaune. Elles
  sont réglables à la création et transmises à tous dans `JOIN_ACK`.
- **Remarque** : le glouton donne le minimum de jetons pour les séries « canoniques » comme
  celle par défaut, mais pas forcément pour n'importe quelle série personnalisée. Je garde le
  glouton comme demandé et le documente.

### 9.5 Cartes

- Dessinées en code (`CardPainter`) : rang, symbole de couleur et dos à motif. Elles restent
  nettes à toutes les tailles.
- Libellés d'accessibilité (« As de pique »).

### 9.6 Animations (Flutter natif)

**Principe** : l'état logique (montants, boutons, minuteur) est appliqué **immédiatement**. Une
couche de superposition (`TableAnimator`) rejoue les événements reçus. Seuls les objets « en
vol » sont différés visuellement, de 0,5 s au plus. Un nouvel état **termine instantanément**
les animations en cours, et une animation ne bloque ni ne retarde jamais la logique.

| Événement | Animation |
|---|---|
| `BET` | Les jetons glissent du joueur vers sa zone de mise en 350 ms, courbe `easeOutCubic`, 35 ms de décalage entre chaque jeton. |
| `COLLECT` | Toutes les mises glissent ensemble vers le pot en 400 ms. |
| `AWARD` | Chaque pot, du principal aux secondaires, l'un après l'autre, glisse vers son ou ses gagnants en 500 ms, avec 250 ms d'écart entre deux pots. Un pot partagé se divise en plusieurs trajectoires. |
| `DEAL` | Les cartes partent du centre vers chaque siège, une par une, en deux tours (90 ms d'écart, 250 ms par trajet). |
| `BOARD` | Flip 3D avec `Transform` : `Matrix4.rotationY` et perspective, la face changeant à 90°, en 350 ms, avec 120 ms de décalage pour le flop. |
| all-in | Halo pulsé autour du siège, en boucle tant que la main dure. |

**« Animations réduites »** : durées nulles ou simples fondus, halo remplacé par une bordure
fixe.

### 9.7 Sons et vibrations

- **`audioplayers`** en mode faible latence, avec des `AudioPool` **préchargés au lancement**.
  Je ne propose pas d'autre paquet : pour des sons courts, il suffit et il est imposé.
- **Variété** : 3 variantes du son de jeton tirées au hasard, plus une petite variation de
  volume. Je n'utilise pas de variation de vitesse, mal prise en charge en mode faible latence
  sur Android.
- **iOS** : catégorie audio `ambient`, qui respecte le bouton silencieux et se mélange à la
  musique.
- **Android** : sons coupés en mode silencieux ou vibreur (canal natif, C9), seulement si le
  joueur l'a demandé dans les réglages.
- **Sons répartis** (décision D8) :
  - les sons d'un joueur (ses mises, check, fold, all-in, gain) sortent sur **son**
    téléphone ;
  - les sons de table (distribution, cartes retournées, ramassage, changement de niveau)
    sortent sur le téléphone de l'**hôte** ;
  - le réglage « Tous les sons sur ce téléphone » permet de tout entendre.
- **Vibrations** (`HapticFeedback`) : quand c'est mon tour, quand je mise, et à chaque seconde
  des 5 dernières secondes de **mon** minuteur.

**Fichiers attendus dans `assets/sounds/`** (WAV PCM 16 bits, mono, 44,1 kHz ; durées
indicatives) :

| Fichier | Usage | Durée |
|---|---|---|
| `chip_place_1.wav` | jeton posé (variante 1) | ≤ 0,3 s |
| `chip_place_2.wav` | jeton posé (variante 2) | ≤ 0,3 s |
| `chip_place_3.wav` | jeton posé (variante 3) | ≤ 0,3 s |
| `chips_stack.wav` | pile de jetons (mises ramassées vers le pot) | ≤ 0,6 s |
| `card_deal.wav` | carte distribuée | ≤ 0,2 s |
| `card_flip.wav` | carte retournée | ≤ 0,3 s |
| `check_knock.wav` | check (toc sur la table) | ≤ 0,3 s |
| `fold.wav` | se coucher | ≤ 0,4 s |
| `all_in.wav` | tapis | ≤ 0,8 s |
| `pot_win.wav` | pot gagné | ≤ 1,2 s |
| `timer_alert.wav` | alerte des 5 dernières secondes (bip court) | ≤ 0,2 s |
| `level_up.wav` | changement de niveau de blinds | ≤ 1,0 s |

Les sons de remplacement sont générés par `tool/generate_placeholder_sounds.dart`, en Dart pur,
sans téléchargement : bips et bruits brefs avec enveloppe, et un timbre différent pour chaque
son.

### 9.8 Minuteurs à l'écran

- **Anneau de compte à rebours** autour de l'avatar du joueur qui doit parler, visible par
  tous :
  - il passe du vert à l'orange puis au rouge (interpolation continue) ;
  - il est bleu quand la banque de temps est en cours ;
  - son animation est fluide, grâce à un `Ticker` local recalé sur le `deadline` de l'hôte.
- **Bandeau de niveau** : « Niveau 3 · 50/100 · prochain 75/150 dans 04:12 ». À chaque
  changement de niveau, une annonce visuelle et `level_up.wav`.
- **Pause** : tous les minuteurs affichés sont figés.

### 9.9 Réglages (persistés localement)

- Son activé ou coupé, volume.
- Vibrations activées ou coupées.
- Animations réduites.
- « Tous les sons sur ce téléphone ».
- Dernier pseudo utilisé.
- Dernier SSID et mot de passe saisis (hôte iOS).

### 9.10 Thème et confort

- Portrait verrouillé, Material 3, tapis vert sombre, texte très contrasté.
- Polices système (aucun fichier de police à embarquer).
- Écran maintenu allumé pendant le salon et la partie (canal natif).
- Taille de texte du système respectée, dans des limites qui ne cassent pas la table.

---

## 10. Platform channels

| Canal | Méthodes | Android (Kotlin) | iOS (Swift) |
|---|---|---|---|
| `poker_local/hotspot` | `start` → {ssid, pwd, sec, ip} ; `stop` ; événement `stopped` | `WifiManager.startLocalOnlyHotspot`. `SoftApConfiguration` (API 30+) ou `WifiConfiguration` (API 29). IP lue sur l'interface du point d'accès (`ap0`, `swlan0`, `wlan1`…). Permissions demandées à l'exécution, localisation vérifiée. | — (impossible ; écran guide) |
| `poker_local/wifi` | `connect(ssid, pwd, sec)` ; `bindToCurrentWifi` (repli manuel) ; `release` ; événement `lost` | `WifiNetworkSpecifier` + `NetworkRequest` sans `NET_CAPABILITY_INTERNET`, `requestNetwork`, puis `bindProcessToNetwork` dans `onAvailable`. | `NEHotspotConfiguration` (`joinOnce = false`, configuration supprimée en fin de partie). `alreadyAssociated` compte comme un succès. Vérification en ouvrant le socket, avec plusieurs essais pendant 15 s. |
| `poker_local/device` | `keepScreenOn(bool)` ; `ringerMode` ; événement de changement | `FLAG_KEEP_SCREEN_ON`, `AudioManager.ringerMode` et `RINGER_MODE_CHANGED_ACTION` | `isIdleTimerDisabled` (mode sonnerie inutile, géré par la catégorie audio) |

L'IP locale est lue avec `NetworkInterface.list()` de `dart:io` (iOS et même Wi-Fi), ou fournie
par le code natif pour le point d'accès Android. Si plusieurs IP sont candidates, l'hôte choisit
dans une liste.

### Android : manifeste

- Permissions : `INTERNET`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_STATE`, `ACCESS_NETWORK_STATE`,
  `CHANGE_NETWORK_STATE`, `CAMERA`.
- `ACCESS_FINE_LOCATION` avec `maxSdkVersion=32`, et `NEARBY_WIFI_DEVICES` avec
  `neverForLocation`.
- Orientation portrait ; la table tourne en paysage avec les nouveaux designs.

### iOS : configuration

- `Info.plist` : `NSLocalNetworkUsageDescription`, `NSCameraUsageDescription`, orientation
  portrait, et paysage à la table avec les nouveaux designs.
- `Runner.entitlements` : `com.apple.developer.networking.HotspotConfiguration`.

---

## 11. Dépendances

**Imposées** (aucune question) : `flutter_riverpod`, `web_socket_channel`, `cryptography`,
`qr_flutter`, `mobile_scanner`, `audioplayers`.

**Que je vous demande d'approuver :**

| Paquet | Pourquoi | Alternative sans dépendance |
|---|---|---|
| `shared_preferences` (paquet officiel flutter.dev) | Persister les réglages et le jeton de reconnexion, pour « Reprendre la partie » après un plantage. | Un canal natif clé-valeur (SharedPreferences / UserDefaults), environ 60 lignes Kotlin et Swift de plus. |
| `flutter_localizations` (fourni avec le SDK Flutter) | Afficher en français les textes des widgets Material (menus, copier-coller, sélecteurs). | Aucune propre. |
| Dev : `flutter_lints`, `lints`, `test`, `integration_test` (SDK) | Outils standard des modèles `flutter create` et `dart create`, nécessaires pour l'analyse et les tests. | — |

**Volontairement évitées** :
- `go_router` : on utilise `Navigator`.
- `wakelock_plus` et `permission_handler` : remplacés par du code natif.
- `network_info_plus` : `dart:io` suffit.
- `riverpod_generator` et `build_runner` : pas de génération de code.

---

## 12. Qualité et tests

- **Analyse** :
  - `flutter analyze` et `dart analyze packages/poker_engine` doivent afficher « No issues
    found! » ;
  - les options `strict-casts`, `strict-inference` et `strict-raw-types` sont activées.
- **Code** commenté en français. Les identifiants restent en anglais, selon la convention Dart.
- **Tests par couche** :

| Couche | Exemples de tests |
|---|---|
| Moteur | §5.4 |
| Protocole | Aller-retour JSON de chaque message ; enveloppe malformée ; `seq` incohérent ; trame trop grande ; QR invalide ou de version inconnue. |
| Crypto | Chiffrement aller-retour ; texte chiffré altéré, données associées altérées ou mauvaise clé rejetés ; nonce correct ; `seq` rejoué rejeté ; `cpk` réutilisée rejetée ; point de petit ordre rejeté ; empreinte et code de vérification. |
| Hôte (horloge factice) | Rejet de chaque type d'action invalide (mauvais tour, montant, `requestId` périmé, pause, hors délai) ; dépassement de temps → check ou fold ; banque de temps ; joueur absent ; changement de niveau ; pause et reprise ; déconnexion après 10 s ; reconnexion avec les cartes. |
| Client | Calcul du décalage d'horloge ; enchaînement des tentatives de reconnexion ; application d'un instantané en cas de trou de version. |
| Simulation | §8, avec plusieurs graines et le mode chaos. |
| Widgets | Disposition des sièges de 2 à 8 joueurs ; découpage des jetons et piles ; barre d'action (bornes du curseur) ; appui long sur les cartes ; anneau du minuteur. |
| Intégration (appareil ou émulateur) | Partie complète de l'appli contre des bots. |
| Architecture | Aucun import Flutter dans `lib/network`, ni Flutter ni réseau dans `poker_engine`. |

---

## 13. Phases

### Phase 2 : `poker_engine` et ses tests
- **Contenu** : §5 en entier, y compris `ChipSet` et le découpage glouton.
- **Critères de fin** :
  - `dart analyze` sans aucun problème ;
  - `dart test` au vert, y compris le test exhaustif des 5 cartes et le fuzz de 10 000 mains.
- **Je vous livre** : un résumé et la sortie des tests.

### Phase 3 : protocole, chiffrement, serveur, client, simulation
- **Contenu** :
  - §6 et §7 en entier, y compris heartbeat, reconnexion protocolaire, `deadline`, banque de
    temps, niveaux et pause côté hôte ;
  - §8 ;
  - `docs/PROTOCOLE.md`.
- **Critères de fin** :
  - tests au vert ;
  - simulation de 8 bots sur 1 000 mains en mode chaos, sur plusieurs graines, sans violation
    d'invariant ;
  - `flutter analyze` sans aucun problème.

### Phase 4a : écrans et table, branchés sur le réseau
- **Contenu** :
  - accueil, création, salon avec QR (affichage et scan), rejoindre (QR et saisie manuelle),
    connexion, table statique ;
  - jetons (`CustomPainter`), cartes, barre d'action, anneau du minuteur ;
  - fin de main et de partie, réglages ;
  - mode « même Wi-Fi » uniquement, mode démo.
- **Tests** : widgets, mode démo, et vous sur vos téléphones, sur le même Wi-Fi.

### Phase 4b : animations, sons, vibrations
- **Contenu** : §9.6 et §9.7, sons de remplacement générés, « Animations réduites ».

### Phase 5 : platform channels
- **Contenu** :
  - point d'accès Android ;
  - connexion Wi-Fi Android (avec liaison au réseau) et iOS ;
  - guide pour l'hôte iOS ;
  - écran allumé, mode sonnerie, permissions ;
  - manifeste, `Info.plist`, entitlements.
- **Prérequis** : accès à `dl.google.com` pour compiler Android ici, et un Mac ou une CI macOS
  pour iOS.
- **Tests** : unitaires côté Dart (canaux simulés) et liste de vérifications sur appareils.

### Phase 6 : reconnexion, minuteurs et finitions
- **Contenu** :
  - interface de reconnexion et d'erreur, cycle de vie de l'appli (arrière-plan, premier
    plan) ;
  - « Reprendre la partie » ;
  - interface de la banque de temps, du bandeau de niveaux, de la pause et du joueur absent ;
  - accessibilité ;
  - README avec la procédure de test sur de vrais appareils (Android et iOS, chaque mode
    réseau).
- **Critères de fin** : tous les tests au vert, analyse propre, simulation complète.

À chaque fin de phase : tests lancés, résumé, et j'attends votre validation. Je propose aussi un
commit git local par phase.

---

## 14. Décisions à valider

Chaque point indique ma recommandation. Un simple « OK pour tout » me suffit, ou dites-moi ce
que vous voulez changer.

| # | Sujet | Ma recommandation |
|---|---|---|
| D1 | Ordre des phases | Mécanismes de minuteurs et de reconnexion en phase 3 (interface en phase 6) ; QR (affichage et scan) en phase 4 ; phase 4 découpée en 4a et 4b. |
| D2 | Dépendances supplémentaires | `shared_preferences`, `flutter_localizations` (SDK), et les outils de dev standard (§11). Rien d'autre. |
| D3 | Format du QR et repli manuel | Champ `sec` ajouté ; `ssid`, `pwd` et `sec` peuvent valoir `null` ; messages `HELLO`, `GAME_OVER` et `LEAVE` ajoutés ; code de vérification de 8 caractères pour la saisie manuelle. |
| D4 | Règle du bouton | **Bouton mort** (standard des tournois, personne ne saute sa grosse blind). L'autre option est un bouton qui avance simplement au joueur suivant : plus simple, mais un joueur peut parfois éviter une grosse blind lors d'une élimination. |
| D5 | Format de partie | Type tournoi : tapis de départ fixe, élimination, pas de recave, pas d'ante, aucune arrivée en cours de partie (seulement la reconnexion). À l'abattage, seuls les gagnants montrent leurs cartes ; les autres joueurs non couchés ont 5 secondes pour choisir de les montrer (règle du 21/12/2026 ; avant : toutes les mains en lice étaient révélées). |
| D6 | Joueur « absent » | Après 2 dépassements de temps consécutifs, actions automatiques immédiates, et bouton « Je suis de retour ». |
| D7 | Banque de temps | Automatique à la fin du minuteur (60 s par défaut pour toute la partie, désactivable). |
| D8 | Sons à plusieurs téléphones | Sons répartis (les sons de chaque joueur sur son téléphone, les sons de table sur celui de l'hôte), avec le réglage « Tous les sons sur ce téléphone ». L'alerte des 5 dernières secondes ne sonne et ne vibre que chez le joueur concerné. |
| D9 | Format des sons | WAV ; 3 variantes de jeton plutôt qu'une variation de vitesse. |
| D10 | Hôte-joueur | L'interface de l'hôte passe par la boucle locale `127.0.0.1` avec le même protocole ; ses commandes d'administration sont des appels directs. |
| D11 | Nommage | Paquet `poker_local`, appli « Poker Local », identifiant `fr.pokerlocal.app`. Donnez-moi le vôtre si vous en avez un. |
| D12 | Dépôt | Dépôt git local avec un commit par phase. Avez-vous un dépôt GitHub où pousser ? Il permettrait aussi une CI qui compile l'APK et l'appli iOS (sans signature) sur un runner macOS. |
| D13 | Compte Apple | Avez-vous un compte Apple Developer **payant** ? Il est nécessaire, à ma connaissance, pour l'entitlement Hotspot Configuration (C5). |
| D14 | Cible Linux desktop | Ajouter `linux/` pour le développement uniquement : mode démo et captures d'écran depuis ce conteneur. |
