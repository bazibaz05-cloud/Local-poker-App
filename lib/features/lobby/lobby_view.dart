import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/format.dart';
import '../../app/session/host_session.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';

/// Résumé lisible de la configuration de la table.
class TableConfigSummary extends StatelessWidget {
  /// Crée le résumé.
  const TableConfigSummary({required this.config, super.key});

  /// Configuration.
  final TableConfig config;

  @override
  Widget build(BuildContext context) {
    final levels = config.blindStructure.levels;
    final duration = config.levelDuration;
    final rows = <(String, String)>[
      (Textes.startingStack, formatChips(config.startingStack)),
      ('Blinds', formatBlinds(levels.first)),
      (
        Textes.blindLevels,
        duration == null || levels.length < 2
            ? 'Non'
            : 'Toutes les ${formatDuration(duration)}',
      ),
      (Textes.actionTimer, formatDuration(config.actionTimeout)),
      (
        Textes.timeBank,
        config.timeBank == Duration.zero
            ? Textes.timeBankOff
            : formatDuration(config.timeBank),
      ),
    ];
    final style = Theme.of(context).textTheme.bodyMedium;
    return Column(
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: style?.copyWith(color: AppColors.textMuted),
                  ),
                ),
                Text(value, style: style),
              ],
            ),
          ),
      ],
    );
  }
}

/// Liste des joueurs du salon.
class LobbyPlayerList extends StatelessWidget {
  /// Crée la liste.
  const LobbyPlayerList({
    required this.lobby,
    this.myId,
    this.onKick,
    super.key,
  });

  /// Salon.
  final LobbyStatePayload lobby;

  /// Mon identifiant (mis en évidence).
  final String? myId;

  /// Exclusion (hôte seulement).
  final void Function(LobbyPlayer player)? onKick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${Textes.players} (${lobby.players.length}/${lobby.maxPlayers})',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        for (final p in lobby.players)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: p.connected
                  ? AppColors.feltLight
                  : AppColors.inactive,
              child: Text(initialsOf(p.pseudo)),
            ),
            title: Text(
              p.id == myId ? '${p.pseudo} (vous)' : p.pseudo,
              style: p.id == myId
                  ? const TextStyle(fontWeight: FontWeight.bold)
                  : null,
            ),
            subtitle: p.isHost || !p.connected
                ? Text(
                    [
                      if (p.isHost) Textes.hostBadge,
                      if (!p.connected) Textes.disconnected,
                    ].join(' · '),
                  )
                : null,
            trailing: onKick == null || p.isHost
                ? null
                : IconButton(
                    tooltip: '${Textes.kick} ${p.pseudo}',
                    icon: const Icon(Icons.person_remove),
                    onPressed: () => onKick!(p),
                  ),
          ),
        if (lobby.players.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Personne pour l’instant.',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
      ],
    );
  }
}

/// Salon de l'hôte : QR code, adresse, joueurs, lancement.
class HostLobbyView extends StatelessWidget {
  /// Crée la vue.
  const HostLobbyView({
    required this.session,
    required this.lobby,
    required this.myId,
    required this.onStart,
    required this.onKick,
    this.onAddBot,
    super.key,
  });

  /// Table hébergée.
  final HostSession session;

  /// Salon.
  final LobbyStatePayload lobby;

  /// Identifiant de l'hôte-joueur.
  final String? myId;

  /// Lancement de la partie.
  final VoidCallback onStart;

  /// Exclusion d'un joueur.
  final void Function(LobbyPlayer player) onKick;

  /// Ajout d'un bot (mode développeur seulement, sinon `null`).
  final VoidCallback? onAddBot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = session.joinInfo;
    final network = session.network;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          Textes.scanToJoin,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Center(
          child: Semantics(
            label: 'QR code de la table',
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: info.encode(),
                size: 232,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
              ),
            ),
          ),
        ),
        if (network.ssid case final ssid?) ...[
          const SizedBox(height: 12),
          Text(
            '${Textes.wifiInQr} : $ssid'
            '${network.password == null ? '' : '\nMot de passe : ${network.password}'}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
        const SizedBox(height: 8),
        ExpansionTile(
          title: const Text(Textes.manualFallback),
          children: [
            _InfoRow(label: Textes.address, value: info.ip),
            _InfoRow(label: Textes.port, value: '${info.port}'),
            _InfoRow(
              label: Textes.verificationCode,
              value: session.verificationText,
              large: true,
            ),
            const SizedBox(height: 8),
          ],
        ),
        const Divider(),
        LobbyPlayerList(lobby: lobby, myId: myId, onKick: onKick),
        if (onAddBot case final addBot?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: lobby.players.length < lobby.maxPlayers
                  ? addBot
                  : null,
              icon: const Icon(Icons.smart_toy_outlined),
              label: const Text(Textes.addBot),
            ),
          ),
        const Divider(),
        TableConfigSummary(config: lobby.config),
        const SizedBox(height: 16),
        if (!lobby.canStart)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              Textes.needTwoPlayers,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
        FilledButton.icon(
          onPressed: lobby.canStart ? onStart : null,
          icon: const Icon(Icons.play_arrow),
          label: const Text(Textes.startGame),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.large = false,
  });

  final String label;
  final String value;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
          SelectableText(
            value,
            style: large
                ? theme.textTheme.titleLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    letterSpacing: 2,
                  )
                : theme.textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

/// Salon vu d'un joueur : joueurs présents, attente du lancement.
class PlayerLobbyView extends StatelessWidget {
  /// Crée la vue.
  const PlayerLobbyView({required this.lobby, required this.myId, super.key});

  /// Salon.
  final LobbyStatePayload lobby;

  /// Mon identifiant.
  final String? myId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 8),
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 16),
        Text(
          Textes.waitingForHost,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        const Divider(),
        LobbyPlayerList(lobby: lobby, myId: myId),
        const Divider(),
        TableConfigSummary(config: lobby.config),
      ],
    );
  }
}
