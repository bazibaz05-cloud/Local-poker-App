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
  );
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
