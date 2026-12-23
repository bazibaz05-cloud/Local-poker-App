import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/format.dart';
import '../../app/session/host_session.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';
import '../design/design_tile.dart';
import '../style/style_tile.dart';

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
      if (!config.beginnerDesigns) (Textes.beginnerDesignsShort, 'Non'),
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
            leading: PlayerBadge(
              style: p.style,
              fallback: initialsOf(p.pseudo),
              background: p.connected
                  ? AppColors.feltLight
                  : AppColors.inactive,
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

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Invitation(session: session),
        const Divider(),
        LobbyPlayerList(lobby: lobby, myId: myId, onKick: onKick),
        const Divider(),
        const DesignTile(),
        const StyleTile(),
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

/// Comment entrer à la table : avec l'appli, ou avec un simple navigateur si
/// cette appli embarque la version navigateur.
class _Invitation extends StatefulWidget {
  const _Invitation({required this.session});

  final HostSession session;

  @override
  State<_Invitation> createState() => _InvitationState();
}

class _InvitationState extends State<_Invitation> {
  bool _browser = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.session.server.webPage != null) ...[
        Center(
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.phone_android),
                label: Text(Textes.joinWithApp),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.language),
                label: Text(Textes.joinWithBrowser),
              ),
            ],
            selected: {_browser},
            onSelectionChanged: (s) => setState(() => _browser = s.single),
          ),
        ),
        const SizedBox(height: 16),
      ],
      ...(_browser ? _withBrowser(context) : _withApp(context)),
    ],
  );

  List<Widget> _withApp(BuildContext context) {
    final theme = Theme.of(context);
    final session = widget.session;
    final info = session.joinInfo;
    final network = session.network;
    return [
      Text(
        Textes.scanToJoin,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 12),
      _QrCode(data: info.encode(), label: 'QR code de la table'),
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
    ];
  }

  List<Widget> _withBrowser(BuildContext context) {
    final theme = Theme.of(context);
    final info = widget.session.joinInfo;
    final wifi = info.wifiQrText;
    return [
      Text(
        Textes.browserLobbyHint,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 12),
      if (wifi == null)
        const Text(
          Textes.browserSameWifi,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted),
        )
      else ...[
        Text(
          Textes.browserWifiStep(info.ssid!),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        _QrCode(data: wifi, label: 'QR code du Wi-Fi', size: 180),
        if (info.password case final password?) ...[
          const SizedBox(height: 8),
          Text('Mot de passe : $password', textAlign: TextAlign.center),
        ],
        // De la place entre les deux : l'appareil photo n'en voit qu'un.
        const SizedBox(height: 40),
        Text(
          Textes.browserPageStep,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
      ],
      const SizedBox(height: 8),
      _QrCode(data: '${info.webUri}', label: 'QR code du jeu'),
      const SizedBox(height: 12),
      const Text(
        Textes.browserTypeAddress,
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textMuted),
      ),
      const SizedBox(height: 4),
      _InfoRow(label: Textes.address, value: 'http://${info.ip}:${info.port}'),
      _InfoRow(
        label: Textes.verificationCode,
        value: widget.session.verificationText,
        large: true,
      ),
      const SizedBox(height: 8),
    ];
  }
}

class _QrCode extends StatelessWidget {
  const _QrCode({required this.data, required this.label, this.size = 232});

  final String data;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: QrImageView(
          data: data,
          size: size,
          backgroundColor: Colors.white,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
        ),
      ),
    ),
  );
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
        const DesignTile(),
        const StyleTile(),
        const Divider(),
        TableConfigSummary(config: lobby.config),
      ],
    );
  }
}
