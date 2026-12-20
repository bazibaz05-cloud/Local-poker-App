import 'package:material_ui/material_ui.dart' hide Card;

import '../../app/format.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';
import 'table_ui.dart';

/// Lignes du résultat d'une main (fonction pure, testée).
List<String> handResultLines(TableUi ui, HandResultPayload result) {
  final shown = ui.shownHands;
  final lines = <String>[];
  for (final pot in result.pots) {
    final potName = result.pots.length > 1
        ? (pot.index == 0 ? Textes.mainPot : Textes.sidePot(pot.index))
        : null;
    if (pot.shares.length > 1) {
      final names = pot.shares
          .map((s) => ui.seat(s.seat)?.pseudo ?? '?')
          .join(', ');
      lines.add(
        [
          ?potName,
          '${Textes.splitPot(formatChips(pot.amount))} : $names',
        ].join(' — '),
      );
      continue;
    }
    for (final share in pot.shares) {
      final name = ui.seat(share.seat)?.pseudo ?? '?';
      final label = pot.label ?? shown[share.seat]?.label;
      lines.add(
        [
          ?potName,
          Textes.wins(name, formatChips(share.amount)),
          ?label,
        ].join(' — '),
      );
    }
  }
  if (!result.wentToShowdown && lines.isNotEmpty) {
    lines.add(Textes.noShowdown);
  }
  return lines;
}

/// Résultat de la main, affiché entre deux mains.
class HandResultPanel extends StatelessWidget {
  /// Crée le panneau.
  const HandResultPanel({required this.ui, required this.result, super.key});

  /// Données de la table.
  final TableUi ui;

  /// Résultat.
  final HandResultPayload result;

  @override
  Widget build(BuildContext context) {
    final lines = handResultLines(ui, result);
    if (lines.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 230),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.gold),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, line) in lines.indexed)
              Text(
                line,
                textAlign: TextAlign.center,
                style: i == lines.length - 1 && !result.wentToShowdown
                    ? theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                      )
                    : theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
