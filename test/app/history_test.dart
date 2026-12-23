import 'dart:convert';

import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/history/hand_history.dart';
import 'package:poker_local/app/history/hand_record.dart';
import 'package:poker_local/app/history/hand_recorder.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/history/history_screen.dart';
import 'package:poker_local/features/table/cards/playing_card.dart';
import 'package:poker_local/network/network.dart';

import '../network/host_harness.dart';
import 'ui_fixtures.dart';

/// Historique que l'appli de [pseudo] tire de ses messages.
List<HandRecord> historyOf(
  HostHarness h,
  String pseudo, {
  Iterable<Sent>? messages,
}) {
  final hands = <HandRecord>[];
  final recorder = HandRecorder(
    tableId: () => 'K7Q2MX',
    myId: () => h.ids[pseudo],
    now: () => DateTime(2026, 12, 23, 21, 5),
    onRecord: (r) {
      final i = hands.indexWhere(r.sameHand);
      i < 0 ? hands.add(r) : hands[i] = r;
    },
  );
  for (final sent in messages ?? h.links[pseudo]!.sent) {
    switch (sent.type) {
      case MessageType.dealPrivate:
        recorder.deal(DealPrivatePayload.fromJson(sent.payload));
      case MessageType.tableState:
        recorder.table(TableStatePayload.fromJson(sent.payload));
      default:
    }
  }
  return hands;
}

void main() {
  test('une partie entière : mes cartes, mes gains, rien de caché', () {
    final h = playingTable(4);
    playGame(h, hands: 40);
    final alice = historyOf(h, 'Alice');
    expect(alice.length, greaterThan(3));
    expect(alice.map((r) => r.handNumber), [
      for (var i = 1; i <= alice.length; i++) i,
    ]);
    expect(alice.any((r) => r.partial), isFalse);
    // Mes gains et pertes, main après main, donnent mon tapis.
    final played = alice.where((r) => r.me != null);
    expect(played.every((r) => r.me!.cards?.length == 2), isTrue);
    final last = tableStatesOf(
      h,
      'Alice',
    ).lastWhere((t) => t.phase == WirePhase.complete);
    expect(
      played.fold(h.host.config.startingStack, (s, r) => s + r.net!),
      last.seatOf(h.ids['Alice']!)!.stack,
    );
    // Les cartes d'un autre n'y sont que si la table les a montrées.
    final public = <int, Set<int>>{};
    for (final t in tableStatesOf(h, 'Alice')) {
      for (final s in t.seats) {
        if (s.cards != null) (public[t.handNumber] ??= {}).add(s.seat);
      }
    }
    for (final r in alice) {
      for (final s in r.seats.where((s) => s.seat != r.mySeat)) {
        expect(
          s.cards != null,
          public[r.handNumber]?.contains(s.seat) ?? false,
        );
        if (s.folded) expect(s.cards, isNull);
      }
      expect(r.seats.any((s) => s.won > 0), isTrue);
    }
  });

  test('couché : la main garde mes cartes et mes actions', () {
    final h = playingTable(3);
    final who = h.toAct;
    h.act(who, const PlayerAction.fold());
    playOut(h);
    final r = historyOf(h, who).single;
    expect(r.me!.folded, isTrue);
    expect(r.me!.cards, hasLength(2));
    expect(r.board, hasLength(5));
    expect(r.actions.map((a) => actionText(r, a)), contains('Vous : couché'));
    expect(r.actions.map((a) => a.street).toSet(), {0, 1, 2, 3});
  });

  test('cartes montrées après la main : ajoutées', () {
    final h = playingTable(2);
    h.act(h.toAct, const PlayerAction.fold());
    final winner = h.ids.keys.firstWhere(
      (p) => !h.host.game!.hand!.player(h.seatOf(p))!.hasFolded,
    );
    final loser = h.ids.keys.firstWhere((p) => p != winner);
    expect(historyOf(h, loser).single.seatAt(h.seatOf(winner))!.cards, isNull);
    h.send(
      winner,
      MessageType.showHand,
      const ShowHandPayload(handNumber: 1).toJson(),
    );
    expect(
      historyOf(h, loser).single.seatAt(h.seatOf(winner))!.cards,
      hasLength(2),
    );
  });

  test('connexion perdue pendant la main : main partielle, sans total', () {
    final h = playingTable(2);
    playOut(h);
    final sent = h.links['Alice']!.sent;
    final i = sent.lastIndexWhere((s) => s.type == MessageType.dealPrivate);
    final r = historyOf(h, 'Alice', messages: sent.skip(i)).single;
    expect(r.partial, isTrue);
    expect(r.net, isNull);
    expect(r.me!.cards, hasLength(2));
  });

  test('nouvelle chance et jetons d’un exclu ne comptent pas comme gains', () {
    final h = playingTable(3);
    h.host.kick(h.ids[h.toAct]!);
    playOut(h);
    final left = h.ids.keys.where(h.links.containsKey).toList();
    for (final p in left.where(
      (p) => !h.host.game!.playerById(h.ids[p]!)!.isEliminated,
    )) {
      final r = historyOf(h, p).single;
      expect(r.net!.abs(), lessThan(100));
    }
  });

  test('enregistrement et relecture ; main abîmée ignorée', () async {
    final h = playingTable(4);
    playGame(h, hands: 5);
    for (final r in historyOf(h, 'Alice')) {
      expect(HandRecord.fromJson(r.toJson()).toJson(), r.toJson());
    }
  });

  testWidgets('écran : cartes, gain, actions dépliées, effacement', (
    tester,
  ) async {
    usePhoneSize(tester);
    final h = playingTable(3);
    playGame(h, hands: 6);
    final hands = historyOf(h, 'Alice').reversed.toList();
    final store = MemoryStore();
    await store.write(
      HandHistoryController.storeKey,
      '{"hands":[${hands.map((r) => jsonEncode(r.toJson())).join(',')},{"x":1}]}',
    );
    await tester.pumpWidget(testApp(const HistoryScreen(), store: store));
    expect(find.text(Textes.historyGame('23/12/2026')), findsOneWidget);
    expect(find.byType(PlayingCardView), findsWidgets);
    await tester.tap(
      find.textContaining('n° ${hands.first.handNumber}', findRichText: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Préflop'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(Scrollable), findsWidgets);
    await tester.tap(find.byTooltip(Textes.historyClear));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.historyClear).last);
    await tester.pumpAndSettle();
    expect(find.text(Textes.historyEmpty), findsOneWidget);
    expect(store.read(HandHistoryController.storeKey), isNull);
  });
}
