# Poker Local — Protocole réseau (version 1)

> Référence du protocole entre l'hôte et les clients, tel qu'implémenté en phase 3
> (`lib/network/`). Ce document fait foi pour le code ; les écarts avec le plan (docs/PLAN.md,
> §6) sont signalés par **(écart)** et récapitulés au §12.
>
> Les jetons sont **fictifs** : aucun montant du protocole ne représente de l'argent réel.

## Sommaire

1. Vue d'ensemble
2. Contenu du QR code et code de vérification
3. Trames
4. Poignée de main et chiffrement
5. Messages
6. Instantané `TABLE_STATE` et événements
7. Déroulé d'une partie
8. Validation des actions
9. Minuteurs : action, banque de temps, absence, niveaux, pause
10. Connexion : heartbeat, reconnexion, départ, exclusion
11. Erreurs et codes de fermeture
12. Écarts et précisions par rapport au plan
13. Tests et simulation

---

## 1. Vue d'ensemble

- Un téléphone **hôte** fait autorité : il exécute le moteur (`packages/poker_engine`), tient
  les minuteurs et valide chaque action. Les **clients** n'affichent que ce que l'hôte leur
  envoie.
- Transport : WebSocket (texte) sur `ws://<ip>:<port>/poker`. Port 8765 par défaut ; s'il est
  occupé, 8766 à 8770. Sur le même port, l'hôte sert en HTTP les
  fichiers de la version navigateur, s'ils sont embarqués (`GET /`, `/main.dart.js`…). Toute autre
  requête HTTP reçoit `404` avec le corps `Poker Local`, sans
  autre information.
- Aucune connexion à Internet, aucun serveur distant.
- Tous les messages, sauf `HELLO` et un `ERROR` d'avant la poignée de main, sont chiffrés
  (X25519 + HKDF-SHA256 + AES-256-GCM).
- Heures : toutes les heures du protocole (`deadline`, `endsAt`, `nextHandAt`, `hostTime`)
  sont en **millisecondes sur l'horloge monotone de l'hôte** (0 = création de la table). Le
  client les convertit grâce à la synchronisation d'horloge (§10.3).
- Encodage binaire : **base64url sans remplissage** (`=`) partout (clés, chiffré, jetons).

Versions : `v = 1`, `minV = maxV = 1`. Constantes dans `lib/network/protocol/constants.dart`.

## 2. Contenu du QR code et code de vérification

### 2.1 QR code

Le QR contient un objet JSON (`JoinInfo`) :

```json
{ "v":1, "ssid":"AndroidShare_4821", "pwd":"x7k2m9q4", "sec":"wpa2",
  "ip":"192.168.43.1", "port":8765, "tableId":"K7Q2MX",
  "hostPubKey":"<base64url, 32 octets>" }
```

| Champ | Contrainte |
|---|---|
| `v` | version du QR ; une valeur inconnue donne un message « mettez à jour l'application » |
| `ssid` | 1 à 32 octets UTF-8, ou `null` (pas de Wi-Fi à rejoindre : même Wi-Fi, ou hôte iOS) |
| `pwd` | 8 à 63 caractères, ou `null` ; présent seulement avec `ssid` |
| `sec` | `wpa2`, `wpa3` ou `wpa3t` (WPA3 en mode transition), ou `null` ; présent seulement avec `ssid` |
| `ip` | IPv4 en notation décimale |
| `port` | 1 à 65535 (le port réellement ouvert) |
| `tableId` | 6 caractères parmi `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (sans 0/O, 1/I/L) |
| `hostPubKey` | clé publique X25519 de l'hôte, 32 octets |

La paire de clés de l'hôte est tirée à chaque nouvelle table : un QR ne vaut que pour une
table.

Version navigateur : un second QR code contient l'adresse
`http://<ip>:<port>/#<tableId>.<hostPubKey>` (`JoinInfo.webUri`). Le navigateur n'envoie pas la partie
après `#`. Avec un Wi-Fi à rejoindre, un QR code au format `WIFI:` le précède. La page elle-même
arrive en HTTP, sans chiffrement ni signature ; une fois ouverte, elle suit ce protocole comme
l'appli.

### 2.2 Code de vérification (saisie manuelle)

Quand le QR est inutilisable, le joueur saisit l'IP, le port et un **code de vérification**
affiché par l'hôte :

- `code = Crockford-base32( SHA-256(hostPubKey ‖ tableId)[0..5] )`, soit 40 bits, 8 caractères,
  affichés `ABCD-EFGH` ;
- alphabet `0123456789ABCDEFGHJKMNPQRSTVWXYZ` ;
- la saisie est normalisée : majuscules, espaces et tirets ignorés, `O` → `0`, `I`/`L` → `1`.

Le client compare ce code à l'empreinte de la clé reçue dans `HELLO`. Un faux hôte devrait
trouver une clé dont l'empreinte tombe sur ces 40 bits pendant la minute de saisie, ce qui est
hors de portée d'un téléphone. Une fois connecté, le client retient la vraie clé pour les
reconnexions.

## 3. Trames

### 3.1 Trame chiffrée (cas normal)

```json
{ "v":1, "tableId":"K7Q2MX", "seq":12, "ct":"<base64url>" }
```

- `ct` = chiffré AES-GCM suivi de l'étiquette de 16 octets (donc au moins 16 octets).
- La **première** trame d'un client porte en plus `"cpk"` : sa clé publique X25519 éphémère
  (32 octets).
- Une fois déchiffré, `ct` contient le message interne :

```json
{ "type":"PLAYER_ACTION", "seq":12, "tableId":"K7Q2MX", "payload":{ … } }
```

`seq` et `tableId` du message interne doivent être identiques à ceux de l'enveloppe.

### 3.2 Trame en clair

```json
{ "v":1, "tableId":"K7Q2MX", "seq":0, "type":"HELLO", "payload":{ … } }
```

Seuls `HELLO` (hôte → client, à l'ouverture) et `ERROR` (hôte → client, avant la fin de la
poignée de main) peuvent circuler en clair, toujours avec `seq = 0`. Tout autre type en clair
est refusé (`TRAME_INVALIDE`).

### 3.3 Règles de lecture (dans cet ordre)

1. La trame est du texte (pas de binaire).
2. Taille ≤ 64 Kio (65 536 caractères).
3. JSON valide, objet.
4. `v` : un entier. Si `v ≠ 1` → `VERSION_INCOMPATIBLE` (la version reçue est citée dans le
   message). **Le format de l'enveloppe ne changera jamais**, pour qu'on puisse toujours lire
   `v` et refuser poliment.
5. Champs obligatoires et types (`tableId` ≤ 16 caractères, `seq` ≥ 0, `ct` en base64url
   valide d'au moins 16 octets, `cpk` de 32 octets).
6. Trame en clair : type `HELLO` ou `ERROR` uniquement.

Les champs inconnus sont ignorés (compatibilité ascendante au sein d'une même version).

## 4. Poignée de main et chiffrement

```
Client                                                   Hôte
  │  connaît hostPubKey (QR) ou le code de vérification     │
  │ ──────────── ouverture WebSocket /poker ─────────────► │
  │ ◄──────── HELLO (clair) : minV, maxV, tableId, hostPubKey│
  │  vérifie version, tableId, clé (ou son empreinte)       │
  │  tire une paire X25519 éphémère, dérive les clés        │
  │ ── {v, tableId, seq:1, cpk, ct: JOIN ou RECONNECT} ──► │
  │                        refuse une cpk déjà vue          │
  │                        dérive les mêmes clés, déchiffre │
  │ ◄──────────────── JOIN_ACK (chiffré, seq 1) ─────────── │
  │ ◄──────────────── LOBBY_STATE, … ────────────────────── │
```

### 4.1 `HELLO`

```json
{ "minV":1, "maxV":1, "tableId":"K7Q2MX", "hostPubKey":"<base64url>" }
```

Le client refuse et **ne se reconnecte pas** si :
- sa version n'est pas dans `[minV, maxV]` (message « Cette table utilise une autre version de
  Poker Local (v2). Mettez à jour l'application sur tous les téléphones. ») ;
- `tableId` diffère de celui du QR ou de la session enregistrée ;
- `hostPubKey` diffère de la clé du QR / de la session, ou ne correspond pas au code de
  vérification.

Dans ces cas, rien n'est envoyé à l'hôte.

### 4.2 Dérivation

- Secret partagé : `X25519(clé privée éphémère du client, hostPubKey)`. Un secret entièrement
  nul (point de petit ordre) est rejeté des deux côtés.
- HKDF-SHA256 (RFC 5869) :
  - sel = UTF-8 de `"poker-local/v1|" + tableId` ;
  - info = `cpk ‖ hostPubKey` (64 octets) ;
  - longueur = 64 octets : les 32 premiers sont `k_c2s` (client → hôte), les 32 suivants
    `k_s2c` (hôte → client).

### 4.3 AES-256-GCM

| Élément | Valeur |
|---|---|
| Clé | `k_c2s` ou `k_s2c` selon le sens |
| Nonce (12 octets) | sens sur 4 octets (`1` = client → hôte, `2` = hôte → client) puis `seq` sur 8 octets, gros-boutiste |
| Données associées | UTF-8 de `"v|tableId|seq|sens"`, par exemple `1|K7Q2MX|12|1` |
| Étiquette | 16 octets, à la fin de `ct` |

Le nonce ne se répète jamais : `seq` est unique par sens et par connexion, et chaque connexion
a ses propres clés (nouvelle `cpk`).

### 4.4 Anti-rejeu

- Dans une connexion, `seq` commence à 1 et augmente de **exactement 1** dans chaque sens. Un
  `seq` répété ou un trou donne `REJEU_DETECTE`, puis la fermeture.
- D'une connexion à l'autre, l'hôte refuse toute `cpk` déjà vue pour la table
  (`REJEU_DETECTE`). Rejouer une connexion enregistrée est donc impossible.
- Ordre des contrôles à l'ouverture d'une trame : version et `tableId` de l'enveloppe →
  `seq` attendu → déchiffrement (`DECHIFFREMENT_IMPOSSIBLE`) → JSON interne → `seq`/`tableId`
  internes → sens du type. Le compteur de réception n'avance qu'après tous ces contrôles.
- Toute trame refusée après la poignée de main ferme la connexion (`4002`) ; le client se
  reconnecte alors avec une nouvelle paire de clés.

### 4.5 Ce que le chiffrement protège, et ce qu'il ne protège pas

- Protégé : un voisin qui connaît le mot de passe Wi-Fi ne peut ni lire les cartes, ni
  modifier ou rejouer une action ; un faux hôte ne peut pas se faire passer pour le vrai.
- Non protégé : un hôte malveillant (de confiance par hypothèse) ; quelqu'un qui photographie
  le QR et rejoint le salon (l'hôte peut l'exclure) ; un regard par-dessus l'épaule.

## 5. Messages

Le sens est noté H → C (hôte vers client) ou C → H. Un type envoyé dans le mauvais sens est
refusé.

| Type | Sens | Contenu (`payload`) |
|---|---|---|
| `HELLO` | H → C, clair | `minV`, `maxV`, `tableId`, `hostPubKey` |
| `JOIN` | C → H | `pseudo` (1 à 12 caractères), `appVersion`, `signals`, `gestures` |
| `RECONNECT` | C → H | `playerToken`, `lastStateVersion`, `signals`, `gestures` |
| `JOIN_ACK` | H → C | `playerId`, `playerToken`, `reconnected`, `config`, `hostTime`, `signals`, `gestures`, `rebuys`, `styles` |
| `LOBBY_STATE` | H → tous | `phase`, `players[]`, `maxPlayers`, `config`, `canStart`, `hostPlays` |
| `START_GAME` | H → tous | `gameNumber`, `config`, `seats[]` |
| `DEAL_PRIVATE` | H → 1 joueur | `handNumber`, `cards` (2 cartes) |
| `TABLE_STATE` | H → tous | instantané public complet et événements (§6) |
| `ACTION_REQUEST` | H → 1 joueur | `requestId`, `handNumber`, `seat`, `legal`, `deadline`, `remainingMs`, `timeBankMs`, `usingTimeBank` |
| `PLAYER_ACTION` | C → H | `requestId`, `handNumber`, `kind`, `amount` |
| `SHOWDOWN` | H → tous | `handNumber`, `board`, `hands[]` |
| `HAND_RESULT` | H → tous | `handNumber`, `showdown`, `pots[]`, `stacks`, `eliminated[]`, `nextHandAt` |
| `GAME_OVER` | H → tous | `gameNumber`, `standings[]` |
| `SIT_BACK` **(ajout)** | C → H | vide : « Je suis de retour » après une absence |
| `LOOK` **(ajout)** | C → H | `looking` : je lève ou je repose mes cartes (§5.11) |
| `LOOKING` **(ajout)** | H → tous | `handNumber`, `seats[]` : joueurs qui regardent leurs cartes (§5.11) |
| `SHOW_HAND` **(ajout)** | C → H | `handNumber` : je montre mes cartes après la main (§5.11) |
| `GESTURE` **(ajout)** | C → H | `gesture` : je fais un geste (§5.12) |
| `GESTURED` **(ajout)** | H → tous | `seat`, `gesture` : geste d'un joueur (§5.12) |
| `ASK_REBUY` **(ajout)** | C → H | vide : éliminé, je demande une nouvelle chance (§5.14) |
| `SET_STYLE` **(ajout)** | C → H | `style` : mon personnage, mes cartes et mes jetons (§5.13) |
| `LEAVE` | C → H | vide : départ volontaire |
| `PING` | C → H | `t0` (heure locale du client) |
| `PONG` | H → C | `t0`, `hostTime` |
| `ERROR` | H → C | `code`, `message`, `fatal`, `details`, `requestId` |

### 5.1 Valeurs communes

- **Carte** : 2 caractères, rang `23456789TJQKA` puis couleur `shdc` (ex. `As`, `Td`). Une
  liste de cartes ne contient jamais de doublon.
- **Tour** (`street`) : `preflop`, `flop`, `turn`, `river`.
- **Phase de la main** (`phase`) : `betting`, `waiting` (pause de mise en scène avant les
  cartes suivantes), `complete`.
- **Statut d'un siège** : `active`, `folded`, `allIn`, `eliminated`. Les états « déconnecté »
  et « absent » sont des booléens à part (`connected`, `absent`).
- **Catégorie de main** : `highCard`, `pair`, `twoPair`, `trips`, `straight`, `flush`,
  `fullHouse`, `quads`, `straightFlush`. Le libellé français (`label`) est fourni par l'hôte.
- **Action** (`kind`) : `fold`, `check`, `call`, `bet`, `raise`, `allin`. `amount` est le
  total « à » (mise totale du joueur dans le tour) pour `bet` et `raise` ; il est ignoré pour
  les autres.
- **Pot** : `{ "amount": 300, "eligible": [0, 2, 5] }` (sièges ayant droit).

### 5.2 `JOIN_ACK`

```json
{ "playerId":"p1", "playerToken":"<base64url, 16 octets>", "reconnected":false,
  "config":{ … }, "hostTime":123456, "signals":true, "gestures":true,
  "rebuys":true, "styles":true }
```

- `playerId` : `p1`, `p2`, … dans l'ordre d'arrivée, jamais réutilisé dans une table.
- `playerToken` : 128 bits tirés d'une source sûre. C'est un **secret** : il permet de
  reprendre la place. Le client l'enregistre avec l'IP, le port, `tableId` et `hostPubKey`.
- `signals` : cet hôte comprend `LOOK` et `SHOW_HAND`. Dans `JOIN` et `RECONNECT`, le même champ
  dit que le client comprend `LOOKING`. Il vaut faux s'il est absent (versions 1.0 et 1.1) : ces
  messages ne sont alors pas envoyés, et les deux versions jouent ensemble.
- `gestures` : même principe, pour `GESTURE` et `GESTURED`.
- `rebuys` : cet hôte comprend `ASK_REBUY`. Faux s'il est absent : le client ne propose alors pas
  de nouvelle chance.
- `styles` : cet hôte comprend `SET_STYLE`.
- `config` : configuration de la table. `beginnerDesigns` (vrai s'il est absent) dit si les designs
  Débutant et Débutant light sont permis ; chaque appli applique ce choix à son écran :

```json
{ "startingStack":2000, "maxPlayers":8, "beginnerDesigns":true,
  "blinds":{ "levels":[ {"sb":10,"bb":20}, {"sb":15,"bb":30}, … ] },
  "levelDurationMs":900000, "actionTimeoutMs":30000, "timeBankMs":60000,
  "chips":{ "denominations":[ {"value":1,"color":4294309365,"name":"blanc"}, … ] } }
```

`levelDurationMs` vaut `null` si les blinds n'augmentent pas. `color` est un ARGB 32 bits.

### 5.3 `LOBBY_STATE`

```json
{ "phase":"lobby", "maxPlayers":8, "canStart":true, "hostPlays":true, "config":{ … },
  "players":[ {"id":"p1","pseudo":"Alice","connected":true,"host":true}, … ] }
```

- `phase` : `lobby` (salon), `playing` (partie en cours) ou `over` (partie terminée, une
  nouvelle peut être lancée).
- `host` : ce joueur est le téléphone hôte (s'il joue).
- `style` : apparence choisie par le joueur (§5.13), absente s'il n'a rien choisi.
- `canStart` : au moins 2 joueurs et pas de partie en cours.
- Les joueurs partis en cours de partie n'y figurent plus.

### 5.4 `START_GAME`

```json
{ "gameNumber":1, "config":{ … },
  "seats":[ {"seat":0,"playerId":"p1","pseudo":"Alice","stack":2000}, … ] }
```

Les sièges sont numérotés de 0 à 7, dans l'ordre du tour de table.

### 5.5 `ACTION_REQUEST`

```json
{ "requestId":42, "handNumber":7, "seat":3, "deadline":184500, "remainingMs":30000,
  "timeBankMs":60000, "usingTimeBank":false,
  "legal":{ "canCheck":false, "callAmount":40, "callIsAllIn":false,
            "canBet":false, "canRaise":true, "minRaiseTo":120, "maxRaiseTo":1960,
            "canAllIn":true, "allInTo":1960, "currentBet":80, "committed":40,
            "stack":1920, "pot":220, "unit":5 } }
```

- `requestId` : unique dans la table, croissant. Une demande répétée (erreur, reconnexion,
  reprise après pause, début de la banque de temps) garde le **même** `requestId`.
- `deadline` : heure de l'hôte. `remainingMs` : temps restant au moment de l'envoi (utile tant
  que l'horloge n'est pas synchronisée).
- `legal` : `callAmount` est le complément à payer ; `minRaiseTo`/`maxRaiseTo` et `allInTo`
  sont des totaux « à » ; `unit` est la plus petite valeur de jeton.

### 5.6 `PLAYER_ACTION`

```json
{ "requestId":42, "handNumber":7, "kind":"raise", "amount":240 }
```

Un `amount` qui n'est pas un entier positif (chaîne, décimal, négatif) est signalé
`MONTANT_INVALIDE`, sans couper la connexion.

### 5.7 `SHOWDOWN`

```json
{ "handNumber":7, "board":["Ah","Kd","7c","7s","2h"],
  "hands":[ {"seat":0,"playerId":"p1","cards":["As","Ks"],"category":"twoPair",
             "label":"Deux paires, As et Sept"}, … ] }
```

À l'abattage, l'hôte ne montre que les mains **gagnantes** d'au moins un pot, et celles déjà
rendues publiques par un tapis (§7.3). Un perdant encore en lice garde ses cartes cachées, sauf
s'il choisit de les montrer (`SHOW_HAND`, §5.11) : le message est alors renvoyé, complété. Une
main couchée n'est jamais révélée.

### 5.8 `HAND_RESULT`

```json
{ "handNumber":7, "showdown":true, "nextHandAt":190500,
  "pots":[ {"index":0,"amount":600,"shares":[{"seat":0,"amount":600}],
            "label":"Deux paires, As et Sept"} ],
  "stacks":{ "0":2600, "3":1400 },
  "eliminated":[ {"seat":5,"playerId":"p6","place":6} ] }
```

`stacks` est indexé par numéro de siège (en chaîne, contrainte de JSON). `nextHandAt` est
absent si la partie est terminée. `stacks` donne les tapis à la fin de la main, avant l'éventuel
partage des jetons d'un joueur exclu (§10.4) ; le `TABLE_STATE` qui suit donne les tapis après.

### 5.9 `GAME_OVER`

```json
{ "gameNumber":1,
  "standings":[ {"playerId":"p2","pseudo":"Bob","seat":1,"stack":8000,"place":1}, … ] }
```

### 5.10 `ERROR`

```json
{ "code":"MONTANT_INVALIDE", "message":"Montant invalide.", "fatal":false,
  "details":"La relance minimale est de 120.", "requestId":42 }
```

- `message` : texte français à montrer à l'utilisateur.
- `fatal` : l'hôte ferme la connexion juste après.
- `requestId` : présent pour les erreurs liées à une action.

### 5.11 `LOOK`, `LOOKING` et `SHOW_HAND` **(ajout)**

Ils servent aux designs de la table, et ne changent rien au jeu.

- `LOOK { "looking":true }` : le joueur maintient ses cartes levées. L'hôte ne le retient que
  pour un joueur qui a encore des cartes, puis diffuse `LOOKING` avec tous les sièges concernés.
  Une main couchée, une déconnexion ou une nouvelle main efface le regard.
- `SHOW_HAND { "handNumber":7 }` : après la main, un joueur non couché montre ses cartes. L'hôte
  renvoie `SHOWDOWN` complété, puis un `TABLE_STATE` avec l'événement `SHOW`. Une demande
  arrivée trop tard, ou sans objet, est ignorée sans erreur. L'écran du joueur laisse 5 secondes
  pour choisir.

### 5.12 `GESTURE` et `GESTURED` **(ajout)**

Gestes du design réaliste, sans effet sur le jeu : `thumb`, `wave`, `drum`, `chip`, `clap`,
`fist`, `smoke`, `drink`, `burp`.

- `GESTURE { "gesture":"smoke" }` : l'hôte l'accepte d'un joueur assis et non éliminé, pendant la
  partie, au plus un toutes les 1,2 s. Un geste inconnu ou trop rapproché est ignoré sans erreur.
- `GESTURED { "seat":2, "gesture":"smoke" }` : envoyé à tous, auteur compris. Rien n'est renvoyé à
  une reconnexion : un geste manqué est perdu.

### 5.13 `SET_STYLE` **(ajout)**

Apparence d'un joueur, sans effet sur le jeu. `SET_STYLE { "style":{ "hat":3, "back":6 } }` : le
client l'envoie après `JOIN_ACK`, puis à chaque changement, si l'hôte a annoncé `styles`. L'hôte la
garde et la rediffuse dans `LOBBY_STATE`, y compris pendant la partie. Sans champ `style`, le joueur
reprend l'apparence de son siège.

- Clés : `skin`, `hair`, `hairColor`, `beard`, `accessory`, `hat`, `outfit`, `outfitColor`, `back`,
  `backColor`, `chip`, `chipColor` (`StylePart`, `lib/network/protocol/player_style.dart`).
- Chaque valeur est le rang d'un choix. Un choix absent, inconnu ou hors limites vaut 0 : une version
  plus récente peut en ajouter à la fin sans gêner les anciennes.

### 5.14 `ASK_REBUY` **(ajout)**

Un joueur éliminé demande une nouvelle chance. L'hôte l'accepte d'un joueur présent, éliminé et non
exclu, tant que la partie est en cours ou qu'elle vient de finir ; sinon il l'ignore.

- La demande en attente est visible de tous dans `TABLE_STATE.rebuyAsks` (sièges).
- Acceptée : événement `REBUY`. Le joueur reçoit le tapis de départ, `totalChips` augmente d'autant,
  et il joue dès la main suivante. Les joueurs éliminés aussi bien ou mieux classés que lui
  reculent d'une place. Il n'y a pas de limite au nombre de nouvelles chances.
- Refusée : événement `REBUY_REFUSED`. Une nouvelle demande pendant la même main est refusée
  d'office.
- L'hôte-joueur éliminé se l'accorde lui-même.
- Si la partie était finie, elle reprend : `TABLE_STATE` (`over` faux), `LOBBY_STATE` (`playing`).
  Il faut qu'un autre joueur ayant des jetons soit encore là.

## 6. Instantané `TABLE_STATE` et événements

### 6.1 Contenu

```json
{ "stateVersion":118, "gameNumber":1, "handNumber":7, "street":"flop", "phase":"betting",
  "board":["Ah","Kd","7c"], "pots":[{"amount":300,"eligible":[0,1,3]}], "potTotal":380,
  "currentBet":80, "button":1, "sb":2, "bb":3,
  "level":{ "index":2, "sb":25, "bb":50, "nextSb":50, "nextBb":100, "pending":2,
            "endsAt":905000 },
  "paused":false, "over":false,
  "turn":{ "seat":0, "deadline":184500, "remainingMs":29000, "usingTimeBank":false },
  "nextHandAt":null, "totalChips":8000,
  "seats":[ {"seat":0,"id":"p1","pseudo":"Alice","stack":1920,"bet":80,"status":"active",
             "hasCards":true,"connected":true,"absent":false,"timeBankMs":60000}, … ],
  "events":[ {"t":"RAISE","seat":3,"added":80,"to":80}, … ] }
```

- `stateVersion` augmente de 1 à chaque instantané, **y compris d'une partie à l'autre**.
- `potTotal` comprend les mises du tour en cours ; la somme des tapis plus `potTotal` vaut
  toujours `totalChips`.
- `level.endsAt` : fin du niveau (heure de l'hôte). En pause, `endsAt` est absent et
  `remainingMs` donne le temps restant. `pending` est le niveau qui s'appliquera à la
  prochaine main (§9.4).
- `turn` : siège qui doit parler et son échéance, absent sinon. En pause, `remainingMs` est
  figé.
- `nextHandAt` : début de la main suivante, entre deux mains.
- `rebuyAsks` : sièges qui attendent la réponse de l'hôte pour une nouvelle chance (§5.14), absent
  s'il n'y en a pas.
- `seat.cards` : cartes d'un siège **rendues publiques** par le moteur (tapis avant la
  rivière, §7.3), absent sinon.

Le client anime si `stateVersion` vaut exactement la précédente + 1. Sinon (trou, première
réception, reconnexion), il affiche l'instantané directement, sans animation.

### 6.2 Événements

Chaque événement est un objet `{ "t": "<TYPE>", … }`. Un client ignore les types qu'il ne
connaît pas.

| `t` | Données | Sens |
|---|---|---|
| `HAND_START` | `hand`, `button`, `sb`, `bb`, `sbAmount`, `bbAmount`, `seats` | nouvelle main |
| `LEVEL_NEXT` | `level`, `sb`, `bb` | le minuteur de niveau est échu : niveau annoncé pour la prochaine main |
| `LEVEL_UP` | `level`, `sb`, `bb` | le nouveau niveau s'applique (début de main) |
| `BLINDS` | `seat`, `blind` (`small`/`big`), `amount`, `allIn` | blind payée |
| `DEAL` | `seats` (ordre de distribution) | cartes distribuées |
| `FOLD`, `CHECK` | `seat`, `auto` | se couche, parole |
| `CALL`, `BET`, `RAISE` | `seat`, `added`, `to`, `allIn`, `auto` | `added` : jetons ajoutés ; `to` : mise totale du tour ; le tapis est un `CALL`/`BET`/`RAISE` avec `allIn` |
| `RETURN` | `seat`, `amount` | mise non suivie rendue |
| `COLLECT` | `street`, `amount`, `pots` | mises ramassées au centre |
| `REVEAL` | `hands[{seat, cards}]` | cartes retournées avant la fin (tapis) |
| `SHOW` **(ajout)** | `seat`, `cards` | cartes montrées par choix, après la main |
| `BOARD` | `street`, `cards`, `board` | nouvelles cartes communes |
| `SHOWDOWN` | `results[{seat, category, label}]` | abattage |
| `AWARD` | `pot`, `amount`, `shares[{seat, amount}]`, `label` | pot attribué |
| `HAND_END` | `hand`, `showdown` | fin de main |
| `ELIMINATED` | `seat`, `playerId`, `place` | joueur éliminé |
| `GAME_OVER` | — | fin de partie |
| `CHIPS_SHARED` **(ajout)** | `seat`, `shares[{seat, amount}]` | jetons d'un joueur exclu partagés entre les autres |
| `REBUY` **(ajout)** | `seat`, `amount` | nouvelle chance accordée |
| `REBUY_REFUSED` **(ajout)** | `seat` | nouvelle chance refusée |
| `PAUSE`, `RESUME` | — | pause et reprise par l'hôte |
| `TIMEOUT` | `seat` | temps écoulé (action automatique : parole si possible, sinon couché) |
| `TIME_BANK` | `seat`, `bankMs` | début de la banque de temps |
| `ABSENT`, `BACK` | `seat` | joueur absent / de retour |
| `DISCONNECTED`, `RECONNECTED` | `seat` | connexion perdue / retrouvée |

`auto` (vrai) marque une action jouée par l'hôte à la place du joueur (temps écoulé, absent,
déconnecté).

## 7. Déroulé d'une partie

### 7.1 Salon

1. Chaque client se connecte et envoie `JOIN`. L'hôte répond `JOIN_ACK` puis diffuse
   `LOBBY_STATE`.
2. L'hôte lance la partie (2 joueurs au moins) : `START_GAME`, `LOBBY_STATE` (`playing`),
   `TABLE_STATE` ; la première main commence 2 s plus tard.
3. Pendant une partie, un nouveau `JOIN` est refusé (`PARTIE_DEJA_LANCEE`).

### 7.2 Une main

1. `TABLE_STATE` : `HAND_START`, éventuel `LEVEL_UP`, `BLINDS` ; `hasCards` est encore faux.
2. `DEAL_PRIVATE` à chaque joueur, avec **ses seules** cartes.
3. `TABLE_STATE` : `DEAL`, avec `turn`.
4. `ACTION_REQUEST` au joueur qui doit parler.
5. À chaque action acceptée : `TABLE_STATE` (`BET`, `CHECK`, …) puis la demande suivante.
6. Fin d'un tour : `TABLE_STATE` (`COLLECT`), pause de 800 ms, puis `TABLE_STATE` (`BOARD`).
7. Fin de la main : `SHOWDOWN` s'il y a abattage, puis `HAND_RESULT`, puis `TABLE_STATE`
   (`AWARD`, `HAND_END`, `ELIMINATED`…).
8. Pause (§9.6), puis main suivante ; ou `GAME_OVER` (§7.4).

### 7.3 Tapis avant la rivière **(précision)**

Quand plus personne ne peut miser, les cartes des joueurs encore en lice sont retournées
**tout de suite** (`REVEAL`, et `seat.cards` dans les instantanés suivants), puis le tableau
se complète à raison d'une étape toutes les 1,5 s, puis `SHOWDOWN`. L'invariant de
confidentialité est donc : *aucune carte d'un autre joueur n'est envoyée avant que le moteur
ne la rende publique*.

### 7.4 Fin de partie et nouvelle partie

- Ordre : `SHOWDOWN` (le cas échéant) → `HAND_RESULT` → `TABLE_STATE` (`over` vrai,
  `GAME_OVER`) → `GAME_OVER` → `LOBBY_STATE` (`phase` = `over`).
- En phase `over`, de nouveaux joueurs peuvent rejoindre et l'hôte peut relancer une partie
  (`gameNumber` + 1). Les joueurs partis pendant la partie précédente sont retirés au
  lancement de la suivante.
- Un client qui se reconnecte en phase `over` reçoit le `GAME_OVER`.

## 8. Validation des actions

L'hôte vérifie un `PLAYER_ACTION` dans cet ordre :

| # | Contrôle | Erreur |
|---|---|---|
| 1 | connexion authentifiée, joueur assis, partie en cours | `ACTION_INTERDITE` ; mais `ACTION_PERIMEE` (ou `TEMPS_ECOULE`, voir 3) si l'action vise une demande passée, par exemple une réponse tardive arrivée après la fin de la partie |
| 2 | partie pas en pause | `PARTIE_EN_PAUSE` |
| — | un minuteur échu mais pas encore exécuté est exécuté d'abord | — |
| 3 | `handNumber` et `requestId` = demande en cours | `ACTION_PERIMEE`, ou `TEMPS_ECOULE` si c'est la dernière demande expirée de ce joueur **(précision)** |
| 4 | c'est le tour de ce joueur | `PAS_VOTRE_TOUR` |
| 5 | `kind` fait partie des actions légales | `ACTION_INTERDITE` |
| 6 | `amount` entier, multiple de l'unité, entre `minRaiseTo` et `maxRaiseTo` (ou le tapis) | `MONTANT_INVALIDE` |
| 7 | reçue avant `deadline` + 500 ms de tolérance (invisible pour le joueur) | `TEMPS_ECOULE` |

- Échec aux contrôles 5 ou 6 : `ERROR` (avec `details`) puis le **même** `ACTION_REQUEST`
  (même `requestId`, même `deadline`, `remainingMs` à jour).
- Échec aux autres contrôles : `ERROR` seul ; la connexion reste ouverte.
- Une action en double (par exemple après une reconnexion) porte un `requestId` périmé : elle
  est refusée sans effet sur la partie.

## 9. Minuteurs : action, banque de temps, absence, niveaux, pause

### 9.1 Minuteur d'action

- `deadline = maintenant + actionTimeout` (30 s par défaut).
- L'hôte déclenche l'expiration à `deadline + 500 ms` (tolérance de latence).
- À l'expiration, sans banque de temps : `TIMEOUT`, puis action automatique (parole si
  possible, sinon couché) marquée `auto`.

### 9.2 Banque de temps

- Si le joueur est connecté, présent et qu'il lui reste de la banque, elle démarre
  automatiquement : `TIME_BANK`, puis `ACTION_REQUEST` avec le même `requestId`,
  `usingTimeBank` vrai et `deadline` = ancienne échéance + banque restante.
- Le temps consommé est décompté à partir de l'ancienne échéance (la tolérance de 500 ms est
  offerte). Banque épuisée : `TIMEOUT` et banque à 0.
- **(précision)** Un joueur déconnecté ou absent n'utilise pas sa banque de temps.

### 9.3 Absence

- Après **2 expirations consécutives**, le joueur est marqué absent (`ABSENT`). Ses demandes
  suivantes ont une échéance de **1 s**, sans tolérance ni banque **(précision)**, et sont
  jouées automatiquement.
- Il redevient présent en envoyant `SIT_BACK` (« Je suis de retour ») ou en jouant une action
  valide : `BACK`. S'il revient pendant sa propre demande automatique, il reçoit une nouvelle
  demande avec un minuteur complet (nouveau `requestId`).
- Ses blinds continuent d'être payées.

### 9.4 Niveaux de blinds

- Le minuteur de niveau démarre avec la partie. À son échéance : `LEVEL_NEXT` (annonce), et le
  minuteur repart pour le niveau suivant.
- Le nouveau niveau s'applique **au début de la main suivante** (`LEVEL_UP`), jamais en
  pleine main.

### 9.5 Pause de l'hôte

- `PAUSE` : tous les minuteurs (action, étapes, niveau, main suivante) sont figés. Toute
  action reçoit `PARTIE_EN_PAUSE`.
- `RESUME` : toutes les échéances sont décalées de la durée de la pause, et le joueur qui
  devait parler reçoit à nouveau sa demande (même `requestId`, nouvelle `deadline`, même
  temps restant).

### 9.6 Durées par défaut (`HostTimings`)

| Délai | Valeur |
|---|---|
| Silence avant fermeture | 10 s (contrôle toutes les secondes) |
| Poignée de main | 10 s |
| Tolérance d'action | 500 ms |
| Avant la première main | 2 s |
| Entre deux tours | 800 ms |
| Entre deux étapes d'un tapis | 1,5 s |
| Entre deux mains | 4 s + 1 s par pot annexe, + 2 s si un joueur peut montrer ses cartes, + 2 s s'il y a un éliminé |
| Action d'un absent | 1 s |

## 10. Connexion : heartbeat, reconnexion, départ, exclusion

### 10.1 Heartbeat

- Le client envoie `PING` toutes les 3 s ; l'hôte répond `PONG` immédiatement.
- L'hôte ferme (code `4005`) une connexion dont il n'a rien reçu depuis 10 s, et marque le
  joueur déconnecté pour tous (`DISCONNECTED`). La partie continue : son minuteur
  s'applique, sans banque de temps.
- Le client considère l'hôte perdu s'il n'a rien reçu depuis 10 s, et passe en reconnexion.

### 10.2 Reconnexion

- Le client ouvre une nouvelle connexion, tire une **nouvelle** paire éphémère, vérifie la
  clé de l'hôte enregistrée et envoie `RECONNECT` (`playerToken`, `lastStateVersion`).
- Si une ancienne connexion « zombie » est encore ouverte, l'hôte la ferme avec le code
  `4004` ; le téléphone concerné ne se reconnecte pas (« Votre place a été reprise depuis une
  autre connexion »).
- L'hôte renvoie, dans l'ordre : `JOIN_ACK` (`reconnected` vrai), `LOBBY_STATE`, puis en
  partie `START_GAME`, `TABLE_STATE`, `DEAL_PRIVATE` (si le joueur a des cartes),
  `ACTION_REQUEST` (si c'est son tour, avec l'échéance restante) ; en phase `over`,
  `GAME_OVER`. Les autres joueurs voient `RECONNECTED`.
- Tentatives du client : 0,5, 1, 2, 3 puis toutes les 5 s, pendant 2 minutes au plus, puis
  échec affiché. Le client ne retente pas après une erreur qui met fin à la session (§11.1),
  ni après une fermeture `4001`, `4003` ou `4004`.
- Après un redémarrage de l'appli, la session enregistrée (IP, port, `tableId`,
  `hostPubKey`, `playerId`, `playerToken`, pseudo) permet de reprendre.

### 10.3 Synchronisation d'horloge

- Chaque `PONG` donne un échantillon : `rtt = t1 − t0` et
  `offset = hostTime − (t0 + t1) / 2` (`t1` : réception).
- Le client garde le décalage de l'échantillon au plus petit `rtt` parmi les 8 derniers.
- Temps affiché : `deadline − (maintenant + offset)`, jamais négatif. C'est cosmétique :
  seul l'hôte décide.

### 10.4 Départ et exclusion

- `LEAVE` : l'hôte ferme la connexion (`1000`).
- Exclusion par l'hôte : `ERROR EXCLU_PAR_HOTE` (fatal), fermeture `4003`.
- Dans le salon ou en phase `over`, le joueur est retiré.
- **(précision)** En pleine partie, le moteur ne peut pas retirer un siège : le joueur
  qui part devient **absent pour de bon** (`ABSENT`), ses actions sont jouées automatiquement (tout de
  suite si c'est son tour), ses blinds continuent d'être payées, et son jeton n'est plus
  valable (`JETON_JOUEUR_INVALIDE`). Il disparaît de `LOBBY_STATE`.
- **(ajout)** Un joueur **exclu** en pleine partie se couche à son tour, puis il est éliminé à la fin
  de la main (tout de suite entre deux mains). Ses jetons sont partagés à parts égales entre les
  joueurs restants (`CHIPS_SHARED`, puis `ELIMINATED`) ; le reste va aux premiers sièges après le
  sien. S'il ne reste qu'un joueur, la partie est finie. L'hôte peut aussi exclure un joueur déjà
  parti, pour que ses jetons reviennent en jeu.
- L'hôte-joueur ne peut pas s'exclure lui-même.

## 11. Erreurs et codes de fermeture

### 11.1 Codes d'erreur

| Code | Message | Fin de session |
|---|---|---|
| `VERSION_INCOMPATIBLE` | Cette table utilise une autre version de Poker Local… | oui |
| `TRAME_INVALIDE` | Message illisible reçu. | — |
| `TABLE_INCONNUE` | Cette table n'existe pas ou a été fermée. | oui |
| `DECHIFFREMENT_IMPOSSIBLE` | Message chiffré invalide : connexion refusée. | — |
| `REJEU_DETECTE` | Message rejoué détecté : connexion refusée. | — |
| `TABLE_PLEINE` | La table est complète. | oui |
| `PARTIE_DEJA_LANCEE` | La partie a déjà commencé. | oui |
| `PSEUDO_PRIS` | Ce pseudo est déjà pris à cette table. | oui |
| `PSEUDO_INVALIDE` | Le pseudo doit faire de 1 à 12 caractères. | oui |
| `JETON_JOUEUR_INVALIDE` | Impossible de reprendre cette place : jeton inconnu. | oui |
| `EXCLU_PAR_HOTE` | L'hôte vous a retiré de la table. | oui |
| `PAS_VOTRE_TOUR` | Ce n'est pas votre tour. | — |
| `ACTION_PERIMEE` | Cette action ne correspond plus à la situation. | — |
| `ACTION_INTERDITE` | Cette action n'est pas autorisée maintenant. | — |
| `MONTANT_INVALIDE` | Montant invalide. | — |
| `TEMPS_ECOULE` | Temps écoulé. | — |
| `PARTIE_EN_PAUSE` | La partie est en pause. | — |
| `ERREUR_INTERNE` | Erreur interne de l'hôte. | — |

« Fin de session » : le client affiche l'erreur et ne se reconnecte pas. Un code inconnu est
traité comme `ERREUR_INTERNE`.

Pseudo : 1 à 12 caractères (comptés en caractères Unicode) après suppression des espaces aux
extrémités, sans caractère de contrôle ; l'unicité ignore la casse (`Alice` = `aLiCe`).

### 11.2 Codes de fermeture WebSocket

| Code | Sens |
|---|---|
| `1000` | fermeture normale (départ) |
| `1001` | table fermée par l'hôte |
| `4001` | version incompatible |
| `4002` | erreur de protocole (trame invalide, déchiffrement, rejeu, mauvaise table) |
| `4003` | refus (salon plein, pseudo, jeton, exclusion…) |
| `4004` | connexion remplacée par une reconnexion |
| `4005` | silence (heartbeat ou poignée de main trop lente) |

## 12. Écarts et précisions par rapport au plan

| Sujet | Plan (§6) | Implémentation |
|---|---|---|
| Message `SIT_BACK` | non prévu | ajouté pour le bouton « Je suis de retour » |
| Contenu de `JOIN_ACK` | `tableConfig` et `chipSet` séparés | un seul objet `config` (les jetons sont dedans) |
| Début de main | `TABLE_STATE (BLINDS)` → `DEAL_PRIVATE` → `TABLE_STATE (DEAL)` | identique, `HAND_START` et `LEVEL_UP` éventuel dans le premier instantané ; puis `ACTION_REQUEST` |
| Tapis avant la rivière | non précisé | cartes rendues publiques (`REVEAL`, `seat.cards`) avant `SHOWDOWN` (§7.3) |
| Abattage | toutes les mains en lice (D5) | seulement les gagnantes ; les autres au choix du joueur (`SHOW_HAND`, §5.11) |
| Regards | non prévu | `LOOK` et `LOOKING`, seulement entre versions qui les comprennent (`signals`) |
| Gestes | non prévu | `GESTURE` et `GESTURED`, seulement entre versions qui les comprennent (`gestures`) |
| Recaves | aucune | nouvelle chance accordée par l'hôte (`ASK_REBUY`, §5.14), seulement si l'hôte la connaît (`rebuys`) |
| Exclusion | dans le salon | aussi en pleine partie, jetons partagés (§10.4) |
| Fin de partie | `GAME_OVER` | `HAND_RESULT` → `TABLE_STATE` → `GAME_OVER` → `LOBBY_STATE (over)` ; une nouvelle partie peut être lancée |
| Action tardive | `TEMPS_ECOULE` | aussi pour une action qui vise la dernière demande expirée du joueur (au lieu de `ACTION_PERIMEE`) |
| Banque de temps | automatique | pas pour un joueur déconnecté ou absent |
| Absent | actions automatiques | échéance de 1 s, sans tolérance ni banque |
| Départ en partie | non précisé | absent pour de bon, jeton invalidé, blinds payées |
| Niveaux | `LEVEL_UP` | `LEVEL_NEXT` à l'échéance, `LEVEL_UP` à la main suivante |
| `stateVersion` | croissant | croissant aussi d'une partie à l'autre |
| Code de vérification | « empreinte » | 40 bits Crockford base32 de SHA-256(hostPubKey ‖ tableId), 8 caractères |

## 13. Tests et simulation

- `test/network/protocol_test.dart` : aller-retour de chaque message, trames, QR.
- `test/network/crypto_test.dart` : vecteurs RFC 5869 (HKDF) et RFC 7748 (X25519), points de
  petit ordre, canal (altération, rejeu, trou, mauvaise clé, mauvais sens).
- `test/network/table_host_test.dart` : salon, déroulé, validation, minuteurs, banque de
  temps, absence, niveaux, pause, heartbeat, reconnexion, départ, fin de partie (horloge
  manuelle).
- `test/network/server_test.dart` : vrai serveur WebSocket et trames brutes (404, port de
  repli, trames en clair, version 2, mauvaise table, rejeu de connexion, clé de petit ordre,
  trame modifiée ou trop grande, délai de poignée de main).
- `test/network/client_test.dart` : synchronisation d'horloge, reconnexion, modèle client,
  vrai client contre vrai serveur (QR, code, mauvaise clé, version, coupure, reprise,
  abandon, exclusion, remplacement).
- `test/simulation/simulation_test.dart` et `dart run tool/simulate.dart` : bots (aléatoire,
  prudent, agressif, tapis), mode chaos (actions invalides, doublons, demandes périmées,
  réponses lentes, coupures, rejeux, trames altérées, gels) et invariants vérifiés sur
  chaque message : conservation des jetons, aucune carte d'autrui avant qu'elle soit
  publique, abattage cohérent, un seul vainqueur à la fin, aucune action invalide acceptée.
