import 'package:material_ui/material_ui.dart';

import '../../app/format.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';

/// Classement final de la partie.
class GameOverView extends StatelessWidget {
  /// Crée la vue.
  const GameOverView({
    required this.result,
    required this.isHost,
    required this.onQuit,
    this.myId,
    this.onNewGame,
    this.onAskRebuy,
    this.rebuyAsked = false,
    super.key,
  });

  /// Classement.
  final GameOverPayload result;

  /// Mon identifiant (mis en évidence).
  final String? myId;

  /// Ce téléphone héberge la table.
  final bool isHost;

  /// Nouvelle partie (hôte).
  final VoidCallback? onNewGame;

  /// Demander une nouvelle chance (joueur éliminé).
  final VoidCallback? onAskRebuy;

  /// La demande attend la réponse de l'hôte.
  final bool rebuyAsked;

  /// Quitter ou fermer la table.
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final standings = [...result.standings]
      ..sort((a, b) => a.place.compareTo(b.place));
    return Material(
      color: AppColors.background.withValues(alpha: 0.94),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              const Icon(Icons.emoji_events, size: 56, color: AppColors.gold),
              const SizedBox(height: 8),
              Text(
                Textes.gameOver,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  children: [
                    for (final s in standings)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: s.place == 1
                              ? AppColors.gold
                              : AppColors.feltLight,
                          foregroundColor: s.place == 1
                              ? Colors.black
                              : AppColors.text,
                          child: Text(Textes.place(s.place)),
                        ),
                        title: Text(
                          s.playerId == myId ? '${s.pseudo} (vous)' : s.pseudo,
                          style: TextStyle(
                            fontWeight: s.playerId == myId
                                ? FontWeight.bold
                                : null,
                          ),
                        ),
                        subtitle: s.place == 1
                            ? const Text(Textes.winner)
                            : null,
                        trailing: Text(
                          formatChips(s.stack),
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (!isHost)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    Textes.waitingNewGame,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                ),
              if (rebuyAsked)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(Textes.rebuyAsked, textAlign: TextAlign.center),
                ),
              if (onAskRebuy != null) ...[
                FilledButton.tonalIcon(
                  onPressed: onAskRebuy,
                  icon: const Icon(Icons.favorite_outline),
                  label: const Text(Textes.askRebuy),
                ),
                const SizedBox(height: 12),
              ],
              if (onNewGame != null) ...[
                FilledButton.icon(
                  onPressed: onNewGame,
                  icon: const Icon(Icons.replay),
                  label: const Text(Textes.newGame),
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton(
                onPressed: onQuit,
                child: Text(isHost ? Textes.closeTable : Textes.leaveTable),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
