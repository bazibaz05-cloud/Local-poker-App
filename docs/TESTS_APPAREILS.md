# Vérifications sur appareils réels

Le code natif (Kotlin, Swift) ne peut être testé qu'en partie automatiquement : les tests Dart
simulent les canaux (`test/platform/channels_test.dart`), et la compilation Android est vérifiée
avec `flutter build apk --debug`. Le reste se vérifie à la main, avec cette liste.

Jetons fictifs uniquement : aucune notion d'argent réel dans l'appli.

## Matériel conseillé

- 2 téléphones Android au minimum : un Android 10, 11 ou 12 et un Android 13 ou plus récent.
- 1 iPhone sous iOS 16 ou plus récent.
- Un routeur Wi-Fi ordinaire pour le mode « même Wi-Fi ».
- Les données mobiles **activées** sur les téléphones joueurs, pour vérifier que le trafic de
  la table ne part pas par le réseau mobile.

## Installation

| Plateforme | Commande | Remarque |
|---|---|---|
| Android | `flutter run --release` | Identifiant `fr.pokerlocal.app`, Android 10 (API 29) minimum. |
| iOS, compte payant | Ouvrir `ios/Runner.xcworkspace`, choisir l'équipe, puis `flutter run --release` | Activer la capacité « Hotspot Configuration » sur l'identifiant d'appli. |
| iOS, compte gratuit | Comme ci-dessus, après avoir retiré l'entitlement (voir plus bas) | La connexion Wi-Fi automatique est remplacée par la connexion manuelle. |

**Compte gratuit (« Personal Team ») :** l'entitlement
`com.apple.developer.networking.HotspotConfiguration` empêche la signature. Supprimez la clé dans
`ios/Runner/Runner.entitlements` (ou la ligne `CODE_SIGN_ENTITLEMENTS` des trois configurations
de la cible Runner dans Xcode). L'appli affiche alors « Cette version de l'appli ne peut pas
rejoindre un Wi-Fi automatiquement » et propose « J'ai rejoint le Wi-Fi ».

## 1. Hôte Android, point d'accès local

| # | Action | Résultat attendu |
|---|---|---|
| 1.1 | Créer une table, mode « Point d'accès de ce téléphone ». | Android 13+ : demande « Appareils à proximité ». Android 10 à 12 : demande de localisation. |
| 1.2 | Refuser la permission. | Message « permission » en français, le mode « même Wi-Fi » reste proposé. |
| 1.3 | Android 10 à 12 : localisation désactivée. | Message demandant d'activer la localisation. |
| 1.4 | Partage de connexion classique déjà actif. | Message « mode incompatible ». |
| 1.5 | Cas normal. | Salon avec QR code, SSID et mot de passe affichés, IP dans « Détails ». Le SSID change à chaque nouvelle table. |
| 1.6 | Couper le point d'accès depuis les réglages rapides pendant le salon. | Bandeau rouge « Le point d'accès de ce téléphone s'est arrêté… », dans le salon comme à la table. |
| 1.7 | Fermer la table. | Le point d'accès s'arrête (il disparaît de la liste Wi-Fi des autres téléphones). |

## 2. Joueur Android, QR code avec Wi-Fi

| # | Action | Résultat attendu |
|---|---|---|
| 2.1 | Scanner le QR de l'hôte. | Permission caméra demandée une fois. |
| 2.2 | Après le scan. | Boîte système « Se connecter à … ? » : toujours affichée par Android (contrainte C4). |
| 2.3 | Refuser la boîte système. | Message « Connexion au Wi-Fi refusée », boutons « Réessayer » et « J'ai rejoint le Wi-Fi ». |
| 2.4 | Accepter. | Entrée dans le salon. Données mobiles actives : la connexion passe bien par le Wi-Fi de la table. |
| 2.5 | Hôte en WPA3 (Android 13+ récent) et joueur Android 10. | Échec propre si le joueur ne gère pas WPA3 ; « même Wi-Fi » en repli. |
| 2.6 | Éloigner le joueur jusqu'à la perte du Wi-Fi. | Bandeau « Connexion perdue », reconnexion au retour. |
| 2.7 | Quitter la table. | Le téléphone retrouve son Wi-Fi habituel. |

## 3. Joueur iOS

| # | Action | Résultat attendu |
|---|---|---|
| 3.1 | Compte payant : scanner le QR. | Boîte iOS « Rejoindre le réseau … ? ». |
| 3.2 | Première connexion. | Demande « Réseau local » (iOS 14+), avec le texte de l'appli. |
| 3.3 | Refuser « Réseau local ». | Échec de connexion expliqué, chemin Réglages > Confidentialité > Réseau local. |
| 3.4 | Compte gratuit (sans entitlement). | Message de repli, puis « J'ai rejoint le Wi-Fi » après connexion manuelle. |
| 3.5 | Déjà connecté au bon Wi-Fi. | Succès immédiat, sans boîte système. |
| 3.6 | Fin de partie. | La configuration Wi-Fi ajoutée par l'appli est supprimée. |

## 4. Hôte iOS (partage de connexion)

| # | Action | Résultat attendu |
|---|---|---|
| 4.1 | Créer une table, mode iPhone. | Guide : activer Réglages > Partage de connexion, saisir le nom et le mot de passe. |
| 4.2 | Saisir nom et mot de passe. | Ils sont mémorisés et inclus dans le QR. |
| 4.3 | Laisser vide. | QR sans bloc Wi-Fi ; les joueurs rejoignent le réseau à la main. |
| 4.4 | Mettre l'appli en arrière-plan. | Avertissement : iOS suspend le serveur (contrainte C2). |

## 5. Même Wi-Fi et saisie manuelle

| # | Action | Résultat attendu |
|---|---|---|
| 5.1 | Hôte en mode « même Wi-Fi » sur un routeur. | Adresse choisie dans la liste (Wi-Fi en premier). |
| 5.2 | Joueur : « Saisir l'adresse », IP, port 8765 et code à 8 caractères. | Entrée dans le salon. |
| 5.3 | Code de vérification faux. | Refus avant tout envoi de données. |
| 5.4 | Port 8765 occupé sur l'hôte. | Repli automatique sur 8766 à 8770, affiché dans « Détails ». |

## 6. Sons, vibrations et écran

| # | Action | Résultat attendu |
|---|---|---|
| 6.1 | Android en mode silencieux ou vibreur. | Aucun son ; vibrations conservées si activées. |
| 6.2 | iPhone avec le bouton silencieux. | Aucun son (catégorie « ambient »). |
| 6.3 | Musique en cours sur le téléphone. | Les sons de la table se mélangent à la musique sans la couper. |
| 6.4 | Table de 4 téléphones, réglages par défaut. | Les sons de distribution sortent seulement chez l'hôte ; ceux d'une mise seulement chez le joueur qui mise. |
| 6.5 | « Tous les sons sur ce téléphone ». | Ce téléphone joue tous les sons. |
| 6.6 | 5 dernières secondes de mon minuteur. | Bip et vibration à chaque seconde, seulement chez moi. |
| 6.7 | Salon et partie, sans toucher l'écran pendant 5 minutes. | L'écran ne s'éteint pas. De retour à l'accueil, il s'éteint de nouveau normalement. |

## 7. Reconnexion et arrière-plan

| # | Action | Résultat attendu |
|---|---|---|
| 7.1 | Joueur : mettre l'appli en arrière-plan 30 secondes pendant une main, puis revenir. | Reconnexion immédiate au retour (bandeau « Connexion perdue — reconnexion… » bref), même siège, mêmes cartes. |
| 7.2 | Joueur : laisser passer deux tours sans jouer. | Statut « Absent » à la table ; chez lui, « Vous êtes absent… » et le bouton « Je suis de retour ». |
| 7.3 | Joueur Android ou iOS : couper le Wi-Fi de la table depuis les réglages rapides. | Bandeau « Wi-Fi de la table perdu. » avec « Se reconnecter au Wi-Fi » ; après la boîte système, retour à la table. |
| 7.4 | Joueur : forcer l'arrêt de l'appli, puis la relancer. | L'accueil propose « Reprendre la partie en cours » ; on retrouve son siège. |
| 7.5 | Hôte : « Pause », attendre, puis « Reprendre ». | Tous les téléphones affichent « Partie en pause » ; minuteurs et niveaux de blinds gelés pendant la pause. |
| 7.6 | Grand texte (Réglages > Accessibilité > taille du texte au maximum). | La table reste lisible, sans texte coupé ni débordement ; la taille est plafonnée à la table. |
| 7.7 | TalkBack (Android) ou VoiceOver (iOS) à la table. | Les cartes, les sièges, les montants et les boutons d'action sont annoncés en français. |

## 8. Mode développeur et bots

| # | Action | Résultat attendu |
|---|---|---|
| 8.1 | Version installée (APK), mode développeur désactivé. | Pas de « Partie de démonstration » sur l'accueil, pas de « Ajouter un bot » dans le salon. |
| 8.2 | Réglages > « Mode développeur », 3 bots, puis Accueil. | « Partie de démonstration — Vous contre 3 bots » ; la partie démarre à 4. |
| 8.3 | Hôte : créer une table, « Ajouter un bot » deux fois. | « Bot … » apparaissent dans le salon de l'hôte **et** des autres téléphones. |
| 8.4 | Ajouter des bots jusqu'au maximum de joueurs. | Bouton grisé ; une tentative en trop affiche « La table est complète. ». |
| 8.5 | « Exclure » un bot dans le salon. | Il disparaît partout. |
| 8.6 | 2 téléphones et 4 bots : jouer plusieurs mains. | Les bots jouent à leur tour ; les sons et animations de leurs actions s'affichent sur les autres téléphones. |
| 8.7 | « Bots rapides » activé. | Les bots répondent en moins d'une demi-seconde. |
| 8.8 | Hôte sans « Je joue aussi », 3 bots. | L'hôte regarde une partie entre bots jusqu'à la fin. |

## 9. Partie complète

- 8 téléphones (ou 2 téléphones et des bots du mode développeur) : une partie jusqu'au bout, avec au moins
  un tapis multiple (pots secondaires), une pause de l'hôte, un joueur qui quitte et revient.
- Vérifier que l'appli n'utilise jamais internet : mode avion puis Wi-Fi seul sur tous les
  téléphones.
