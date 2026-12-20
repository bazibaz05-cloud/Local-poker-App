# poker_engine

Moteur de Texas Hold'em No-Limit en **Dart pur** : aucune dépendance à Flutter,
au réseau, aux fichiers ni à l'horloge. L'hôte de la table le pilote et fait
autorité ; les clients ne l'exécutent jamais.

## Contenu

| Dossier | Rôle |
|---|---|
| `lib/src/cards/` | `Card`, `Rank`, `Suit` (codage compact `As`, `Td`…), `Deck` mélangé par Fisher-Yates avec un `Random` injecté (`Random.secure()` en production). |
| `lib/src/evaluator/` | `HandEvaluator` (meilleure main de 5 cartes parmi 1 à 7, sans table précalculée), `HandRank` (valeur comparable, cartes utilisées, libellé français). |
| `lib/src/config/` | `TableConfig` (validation en français, JSON), `BlindStructure`, `ChipSet` (valeurs/couleurs des jetons, découpage glouton). |
| `lib/src/game/` | `HandEngine` (machine à états d'une main), `Game` (suite de mains, bouton mort, éliminations, classement), `PotCalculator` (pots secondaires, jetons indivisibles), `PositionRules`, événements. |
| `lib/src/views/` | `TableView` : vue publique sans aucune carte privée non montrée. |

## Utilisation

```dart
final game = Game.create(
  config: TableConfig(startingStack: 2000),
  playerIds: ['alice', 'bob', 'chloé'],
); // placement et bouton tirés au sort avec Random.secure()

var events = game.startHand();          // blinds + distribution
final seat = game.hand!.toActSeat!;     // qui doit parler
final legal = game.legalActionsFor(seat)!; // bornes du curseur de mise
final violation = game.validate(seat, PlayerAction.raise(legal.minRaiseTo));
events = game.act(seat, PlayerAction.raise(legal.minRaiseTo));
// Phase waitingAdvance : l'hôte appelle game.advance() après une courte pause
// (flop, turn, river, abattage). Temps écoulé : game.timeout(seat).
final publicView = TableView.fromGame(game);   // à envoyer à tous
final myCards = game.holeCardsOf('alice');      // à n'envoyer qu'à Alice
```

Les montants de `bet` et `raise` sont des **totaux** sur le tour d'enchères
(« relance à »). Chaque commande renvoie la liste des `GameEvent` produits,
qui servent aux animations et aux sons.

## Règles appliquées

- Mise minimale d'une grosse blind, relance minimale égale à la dernière
  relance complète.
- All-in incomplet : ne rouvre pas les enchères pour un joueur qui a déjà
  parlé, sauf si la mise a augmenté d'au moins une relance complète depuis sa
  dernière action (all-ins courts cumulés compris, règle TDA).
- Grosse blind trop courte : payée all-in, mais il faut suivre la blind
  complète. Option de la grosse blind préflop.
- Mise non suivie rendue ; plus de relance quand personne ne peut répondre.
- Pots secondaires par paliers, argent mort des joueurs couchés, partage en
  unités de jeton, jetons indivisibles au premier gagnant à gauche du bouton.
- Règle du bouton mort : la grosse blind avance toujours, personne ne la saute ;
  tête-à-tête : le bouton paie la petite blind et parle en premier préflop.
- Tapis avant la fin : mains montrées, cartes communes retournées sans enchères.
- Temps écoulé : parole si possible, sinon se coucher.
- Format tournoi : élimination, classement (éliminés sur la même main : le plus
  gros tapis de départ est mieux classé).

## Tests

```bash
dart pub get
dart analyze          # « No issues found! »
dart test             # 140 tests, environ 4 s
dart test --coverage-path=coverage/lcov.info --coverage-package=poker_engine
```

Points forts de la suite :
- les 2 598 960 mains de 5 cartes (fréquences exactes, 7 462 classes) ;
- 100 000 mains de 7 cartes comparées à une force brute indépendante ;
- plus de 10 000 mains aléatoires (2 à 8 joueurs, tapis inégaux, actions
  invalides, temps écoulés) avec vérification des invariants à chaque action :
  conservation des jetons, aucune carte privée dans le tableau, tout ce qui
  est misé est redistribué, la partie se termine avec un vainqueur.
