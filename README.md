# Poker Local

Texas Hold'em No-Limit en réseau local, de 2 à 8 joueurs à la même table, sans Internet ni
serveur distant. Jetons fictifs uniquement.

> README provisoire : la version complète (installation, utilisation, captures) arrive en
> phase 6.

## État d'avancement

| Phase | Contenu | État |
|---|---|---|
| 1 | Plan détaillé (`docs/PLAN.md`) | validée |
| 2 | Moteur de jeu `packages/poker_engine` (Dart pur) | terminée |
| 3 | Protocole, chiffrement, hôte WebSocket, client, simulation (`docs/PROTOCOLE.md`) | en validation |
| 4 | Interface Flutter | à venir |
| 5 | Platform channels (point d'accès, Wi-Fi) | à venir |
| 6 | Finitions, documentation | à venir |

## Commandes utiles

```sh
flutter analyze                       # zéro avertissement attendu
flutter test                          # tests de l'appli (réseau, simulation courte)
(cd packages/poker_engine && dart test)   # tests du moteur

# Simulation : bots, mode chaos, vérification des invariants
dart run tool/simulate.dart --bots 8 --hands 1000 --seeds 1,2,3 --chaos --scale 0.005
```
