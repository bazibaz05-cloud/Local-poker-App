import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/session/session_controller.dart';
import '../../app/textes.dart';
import '../../app/widgets/dialogs.dart';
import '../../network/network.dart';

/// Joueur que l'hôte peut exclure.
typedef KickTarget = ({String id, String pseudo, String note});

/// Joueurs que l'hôte peut exclure (fonction pure, testée) : ceux du salon,
/// sauf lui, et ceux qui sont partis en laissant leurs jetons à la table.
List<KickTarget> kickTargets(LobbyStatePayload lobby, TableStatePayload? t) {
  final playing = lobby.phase == TablePhase.playing;
  String note(String id, {required bool connected}) {
    final seat = playing ? t?.seatOf(id) : null;
    return [
      if (seat != null)
        seat.status == SeatStatus.eliminated
            ? Textes.eliminated
            : '${formatChips(seat.stack)} jetons',
      if (!connected) Textes.offline,
    ].join(' · ');
  }

  final present = {for (final p in lobby.players) p.id};
  return [
    for (final p in lobby.players)
      if (!p.isHost)
        (id: p.id, pseudo: p.pseudo, note: note(p.id, connected: p.connected)),
    if (playing)
      for (final s in t?.seats ?? const <SeatState>[])
        if (!present.contains(s.playerId) && s.status != SeatStatus.eliminated)
          (
            id: s.playerId,
            pseudo: s.pseudo,
            note: '${formatChips(s.stack)} jetons · ${Textes.leftTable}',
          ),
  ];
}

/// Montre les joueurs de la table à l'hôte, avec un bouton pour en exclure.
Future<void> showPlayersDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const _PlayersDialog(),
);

class _PlayersDialog extends ConsumerWidget {
  const _PlayersDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(hostViewProvider);
    final targets = host == null
        ? const <KickTarget>[]
        : kickTargets(host.lobby, host.table);
    final playing = host?.phase == TablePhase.playing;
    return AlertDialog(
      title: const Text(Textes.kickPlayer),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 360,
        child: targets.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text(Textes.noOneToKick),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final p in targets)
                    ListTile(
                      title: Text(p.pseudo),
                      subtitle: p.note.isEmpty ? null : Text(p.note),
                      trailing: TextButton(
                        onPressed: () => _kick(context, ref, p, playing),
                        child: const Text(Textes.kick),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Textes.close),
        ),
      ],
    );
  }

  Future<void> _kick(
    BuildContext context,
    WidgetRef ref,
    KickTarget player,
    bool playing,
  ) async {
    final controller = ref.read(sessionProvider.notifier);
    final ok = await confirmDialog(
      context,
      message: playing
          ? Textes.kickConfirm(player.pseudo)
          : '${Textes.kick} ${player.pseudo} ?',
      confirmLabel: Textes.kick,
      destructive: true,
    );
    if (!ok) return;
    try {
      controller.kick(player.id);
    } on HostCommandException {
      // Il vient de partir de lui-même.
    }
  }
}
