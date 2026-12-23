import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/app.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../network/host_harness.dart';

/// Pseudos des joueurs de test.
const testNames = [
  'Alice',
  'Bob',
  'Chloé',
  'David',
  'Emma',
  'Farid',
  'Gaby',
  'Hugo',
];

/// Table en cours avec [players] joueurs, au premier tour d'enchères.
HostHarness playingTable(int players, {TableConfig? config, int seed = 1}) {
  final h = HostHarness(config: config, seed: seed);
  for (final name in testNames.take(players)) {
    h.join(name);
  }
  h
    ..start()
    ..untilBetting();
  return h;
}

/// Modèle du client [pseudo], reconstruit à partir des messages reçus (les
/// [messages] premiers seulement, si précisé).
ClientTableModel modelOf(HostHarness h, String pseudo, {int? messages}) {
  final model = ClientTableModel();
  final all = h.links[pseudo]!.sent;
  for (final sent in all.take(messages ?? all.length)) {
    model.apply(
      ProtocolMessage(
        type: sent.type,
        seq: 0,
        tableId: h.host.tableId,
        payload: sent.payload,
      ),
    );
  }
  return model;
}

/// Ce que voit [pseudo] à la table (après ses [messages] premiers messages,
/// si précisé).
TableUi uiOf(
  HostHarness h,
  String pseudo, {
  bool isHost = false,
  int? messages,
  Map<String, PlayerStyle>? styles,
}) {
  final m = modelOf(h, pseudo, messages: messages);
  return TableUi(
    table: m.table!,
    config: m.game!.config,
    remainingMs: (deadline) => deadline - h.clock.nowMs(),
    myId: m.playerId,
    mySeat: m.mySeat,
    myCards: m.myCards,
    request: m.request,
    showdown: m.showdown,
    handResult: m.handResult,
    gameOver: m.gameOver,
    isHost: isHost,
    looking: m.looking,
    gestures: m.gestures,
    styles: {...m.styles, ...?styles},
    signals: m.joinAck?.signals ?? false,
  );
}

/// Joue la main en cours jusqu'au bout en suivant ou en checkant, ou
/// seulement jusqu'à ce que [stop] soit vrai.
void playOut(HostHarness h, {bool Function()? stop}) {
  final hand = h.host.game!.handNumber;
  for (var guard = 0; guard < 400; guard++) {
    if (h.host.game!.handNumber != hand ||
        h.host.lastTableState!.phase == WirePhase.complete ||
        (h.betting && (stop?.call() ?? false))) {
      return;
    }
    if (!h.betting) {
      if (!h.clock.runNext()) return;
      continue;
    }
    final who = h.toAct;
    // Parti ou exclu : la table joue pour lui.
    if (h.host.lastTableState!.seatOf(h.ids[who]!)!.absent) {
      if (!h.clock.runNext()) return;
      continue;
    }
    final options = h.links[who]!.lastRequest!.options;
    h.act(
      who,
      options.canCheck ? const PlayerAction.check() : const PlayerAction.call(),
    );
  }
}

/// Joue jusqu'à la fin de la partie, ou pendant [hands] mains, avec des
/// actions tirées au hasard mais toujours les mêmes pour un [seed].
void playGame(HostHarness h, {int hands = 200, int seed = 7}) {
  final random = Random(seed);
  final last = h.host.game!.handNumber + hands;
  for (var guard = 0; guard < 20000; guard++) {
    final game = h.host.game!;
    if (game.isOver || game.handNumber >= last) return;
    if (!h.betting) {
      if (!h.clock.runNext()) return;
      continue;
    }
    final who = h.toAct;
    final o = h.links[who]!.lastRequest!.options;
    final roll = random.nextInt(100);
    h.act(who, switch (roll) {
      < 8 when o.canAllIn => const PlayerAction.allIn(),
      < 25 when o.canBet => PlayerAction.bet(o.minRaiseTo),
      < 25 when o.canRaise => PlayerAction.raise(o.minRaiseTo),
      < 45 when !o.canCheck => const PlayerAction.fold(),
      _ when o.canCheck => const PlayerAction.check(),
      _ => const PlayerAction.call(),
    });
  }
}

/// Instantanés de la table reçus par [pseudo], dans l'ordre.
List<TableStatePayload> tableStatesOf(HostHarness h, String pseudo) => [
  for (final json in h.links[pseudo]!.of(MessageType.tableState))
    TableStatePayload.fromJson(json),
];

/// Taille d'un téléphone en portrait.
const phoneSize = Size(390, 844);

/// Donne au testeur la taille d'un téléphone.
void usePhoneSize(WidgetTester tester, {Size size = phoneSize}) {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Enveloppe [child] dans l'appli (thème, français) sans navigation.
Widget testApp(Widget child, {LocalStore? store}) => ProviderScope(
  overrides: [localStoreProvider.overrideWithValue(store ?? MemoryStore())],
  child: TestShell(child: child),
);

/// Appli minimale pour les tests de widgets.
class TestShell extends StatelessWidget {
  /// Crée l'appli.
  const TestShell({required this.child, super.key});

  /// Contenu.
  final Widget child;

  @override
  Widget build(BuildContext context) => PokerLocalApp(home: child);
}
