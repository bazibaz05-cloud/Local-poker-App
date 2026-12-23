import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/history/hand_history.dart';
import '../../app/history/hand_record.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../app/widgets/dialogs.dart';
import '../../network/network.dart';
import '../table/cards/playing_card.dart';
import '../table/my_hand.dart';

/// Qui a gagné la main, et avec quoi (fonction pure, testée).
String handSummary(HandRecord hand) {
  final winners = [
    for (final s in hand.seats)
      if (s.won > 0) s,
  ];
  if (winners.isEmpty) return hand.partial ? Textes.historyPartial : '';
  final who = [
    for (final s in winners)
      s.seat == hand.mySeat
          ? 'Vous gagnez ${formatChips(s.won)}'
          : Textes.wins(s.pseudo, formatChips(s.won)),
  ].join(', ');
  return [who, hand.label ?? Textes.noShowdown].join(' · ');
}

/// Une action en toutes lettres (fonction pure, testée).
String actionText(HandRecord hand, RecordedAction a) {
  final mine = a.seat == hand.mySeat;
  final name = mine ? 'Vous' : hand.seatAt(a.seat)?.pseudo ?? '?';
  final amount = formatChips(a.amount);
  final what = switch (a.type) {
    TableEventType.blinds => 'blind $amount',
    TableEventType.fold => 'couché',
    TableEventType.check => 'parole',
    TableEventType.call => 'suit $amount',
    TableEventType.bet => 'mise $amount',
    TableEventType.raise => 'relance à $amount',
    _ => '',
  };
  return '$name : $what${a.allIn ? ' (tapis)' : ''}';
}

String _two(int v) => v.toString().padLeft(2, '0');
String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

/// Historique des mains jouées sur cet appareil.
class HistoryScreen extends ConsumerWidget {
  /// Crée l'écran.
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hands = ref.watch(handHistoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(Textes.history),
        actions: [
          if (hands.isNotEmpty)
            IconButton(
              tooltip: Textes.historyClear,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => unawaited(_clear(context, ref)),
            ),
        ],
      ),
      body: hands.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  Textes.historyEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            )
          : ListView.builder(
              itemCount: hands.length,
              itemBuilder: (context, i) {
                final hand = hands[i];
                final first = i == 0 || !hand.sameGame(hands[i - 1]);
                return Column(
                  // Une main garde son état (dépliée) quand une autre s'ajoute.
                  key: ValueKey(
                    '${hand.tableId}-${hand.gameNumber}-${hand.handNumber}',
                  ),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (first)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(
                          Textes.historyGame(_date(hand.endedAt)),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(color: AppColors.gold),
                        ),
                      ),
                    _HandTile(hand: hand),
                    const Divider(height: 1),
                  ],
                );
              },
            ),
    );
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final history = ref.read(handHistoryProvider.notifier);
    final ok = await confirmDialog(
      context,
      message: Textes.historyClearConfirm,
      confirmLabel: Textes.historyClear,
      destructive: true,
    );
    if (ok) await history.clear();
  }
}

class _HandTile extends StatelessWidget {
  const _HandTile({required this.hand});

  final HandRecord hand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = hand.me;
    final mine = me?.cards;
    final net = hand.net;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.textMuted,
    );
    final summary = handSummary(hand);
    return ExpansionTile(
      shape: const Border(),
      title: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: Textes.handNumber(hand.handNumber),
                children: [
                  TextSpan(text: '  ${_time(hand.endedAt)}', style: muted),
                  if (me?.folded ?? false)
                    TextSpan(text: '  ${Textes.folded}', style: muted),
                ],
              ),
            ),
          ),
          if (net != null)
            Text(
              net > 0 ? '+${formatChips(net)}' : formatChips(net),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: net > 0
                    ? AppColors.timerStart
                    : net < 0
                    ? AppColors.danger
                    : AppColors.textMuted,
              ),
            ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                if (mine != null)
                  _Cards(label: Textes.historyMyCards, cards: mine),
                if (hand.board.isNotEmpty)
                  _Cards(label: Textes.historyBoard, cards: hand.board),
              ],
            ),
            if (mine != null && hand.board.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(bestHandLabel(mine, hand.board)!, style: muted),
            ],
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(summary),
            ],
          ],
        ),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      children: _details(theme, muted),
    );
  }

  List<Widget> _details(ThemeData theme, TextStyle? muted) {
    final shown = [
      for (final s in hand.seats)
        if (s.seat != hand.mySeat && s.cards != null) s,
    ];
    const streets = ['Préflop', 'Flop', 'Turn', 'River'];
    return [
      if (hand.partial) Text(Textes.historyPartial, style: muted),
      if (shown.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(Textes.historyShownCards, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 20,
          runSpacing: 8,
          children: [
            for (final s in shown) _Cards(label: s.pseudo, cards: s.cards!),
          ],
        ),
      ],
      for (final (i, street) in streets.indexed)
        if (hand.actions.any((a) => a.street == i)) ...[
          const SizedBox(height: 10),
          Text(street, style: theme.textTheme.labelLarge),
          for (final a in hand.actions)
            if (a.street == i) Text(actionText(hand, a)),
        ],
    ];
  }
}

class _Cards extends StatelessWidget {
  const _Cards({required this.label, required this.cards});

  final String label;
  final List<Card> cards;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: AppColors.textMuted),
      ),
      const SizedBox(height: 2),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, c) in cards.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            PlayingCardView(card: c, width: 30),
          ],
        ],
      ),
    ],
  );
}
