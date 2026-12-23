import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/history/hand_history.dart';
import 'package:poker_local/app/session/host_session.dart';
import 'package:poker_local/app/session/session_controller.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/connection/session_effects.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../network/net_harness.dart';
import 'ui_fixtures.dart';

/// Appels reçus par le canal `poker_local/device` simulé.
List<MethodCall> mockDevice(WidgetTester tester) {
  final calls = <MethodCall>[];
  const channel = MethodChannel('poker_local/device');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    call,
  ) async {
    calls.add(call);
    return null;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    ),
  );
  return calls;
}

TableUi _withBank(TableUi ui, {int? bankMs, bool usingBank = false}) {
  final t = ui.table;
  final mySeat = ui.mySeat;
  final json = t.toJson();
  final seats = [
    for (final s in json['seats']! as List)
      if ((s as Map)['seat'] == mySeat && bankMs != null)
        {...s, 'timeBankMs': bankMs}
      else
        s,
  ];
  final turn = json['turn'];
  return TableUi(
    table: TableStatePayload.fromJson({
      ...json,
      'seats': seats,
      if (turn is Map) 'turn': {...turn, 'usingTimeBank': usingBank},
    }),
    config: ui.config,
    remainingMs: ui.remainingMs,
    myId: ui.myId,
    mySeat: ui.mySeat,
    myCards: ui.myCards,
    request: ui.request,
  );
}

void main() {
  testWidgets('une vibration à chaque tour, et la main dans l’historique', (
    tester,
  ) async {
    final calls = mockDevice(tester);
    int vibrations() => calls.where((c) => c.method == 'vibrate').length;
    final container = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(MemoryStore())],
    );
    final controller = container.read(sessionProvider.notifier);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SessionEffects(keepAwake: true, child: SizedBox()),
      ),
    );
    await tester.runAsync(() async {
      await controller.createTable(
        config: TableConfig(startingStack: 1000),
        network: const HostNetwork(ip: '127.0.0.1'),
        playing: true,
        pseudo: 'Hôte',
      );
      final session = container.read(sessionProvider);
      final guest = PokerClient();
      await guest.join(session.host!.loopbackTarget, 'Invité');
      await eventually(() => session.host!.host.lobbyState.players.length == 2);
      controller.startGame();
      final me = session.client!;
      final turns = <int>{};
      // Chacun suit ou checke jusqu'à la fin de la main.
      for (var i = 0; i < 8; i++) {
        await eventually(
          () =>
              me.model.request != null ||
              guest.model.request != null ||
              (me.model.table?.phase == WirePhase.complete),
        );
        if (me.model.table?.phase == WirePhase.complete) break;
        final mine = me.model.request;
        if (mine != null) {
          turns.add(mine.requestId);
          expect(vibrations(), turns.length);
          controller.act(
            mine.options.canCheck
                ? const PlayerAction.check()
                : const PlayerAction.call(),
          );
          await eventually(() => me.model.request == null);
        } else {
          final asked = guest.model.request!;
          guest.sendAction(
            PlayerActionPayload.fromAction(
              requestId: asked.requestId,
              handNumber: asked.handNumber,
              action: asked.options.canCheck
                  ? const PlayerAction.check()
                  : const PlayerAction.call(),
            ),
          );
          await eventually(() => guest.model.request == null);
        }
      }
      expect(turns, hasLength(greaterThan(2)));
      expect(vibrations(), turns.length);
      // Sans les vibrations dans les réglages, le téléphone se tait.
      container
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(vibrationsOn: false));
      await eventually(() => container.read(handHistoryProvider).isNotEmpty);
      final hand = container.read(handHistoryProvider).first;
      expect(hand.handNumber, 1);
      expect(hand.me!.cards, hasLength(2));
      await guest.close();
      await controller.end();
    });
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  group('banque de temps', () {
    test('texte selon l’état de ma banque', () {
      final h = playingTable(3);
      final ui = uiOf(h, h.toAct);
      expect(timeBankText(ui), Textes.timeBankLeft('1 min'));
      expect(
        timeBankText(_withBank(ui, bankMs: 12400)),
        Textes.timeBankLeft('12 s'),
      );
      expect(timeBankText(_withBank(ui, bankMs: 0)), Textes.timeBankEmpty);
      expect(
        timeBankText(_withBank(ui, usingBank: true)),
        Textes.timeBankInUse,
      );
    });

    test('rien si elle est désactivée ou pour un spectateur', () {
      final off = playingTable(2, config: TableConfig(timeBank: Duration.zero));
      expect(timeBankText(uiOf(off, 'Alice')), isNull);
      final h = playingTable(2);
      final spectator = uiOf(h, 'Alice');
      expect(
        timeBankText(
          TableUi(
            table: spectator.table,
            config: spectator.config,
            remainingMs: spectator.remainingMs,
          ),
        ),
        isNull,
      );
    });
  });

  group('alertes réseau à la table', () {
    testWidgets('Wi-Fi perdu : bandeau et « Se reconnecter au Wi-Fi »', (
      tester,
    ) async {
      usePhoneSize(tester);
      final h = playingTable(4);
      var asked = 0;
      final commands = TableCommands(
        act: (_) => false,
        pause: () => false,
        resume: () => false,
        sitBack: () => false,
        retry: () {},
        newGame: () {},
        settings: () {},
        quit: () {},
        reconnectWifi: () async {
          asked++;
          return 'Wi-Fi introuvable.';
        },
      );
      await tester.pumpWidget(
        testApp(
          TableBody(
            ui: uiOf(h, 'Bob'),
            commands: commands,
            haptics: false,
            alert: NetworkAlert.wifiLost,
          ),
        ),
      );
      await tester.pump();
      expect(find.text(Textes.wifiLost), findsOneWidget);
      await tester.tap(find.text(Textes.reconnectWifi));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(asked, 1);
      expect(find.text('Wi-Fi introuvable.'), findsOneWidget);
    });

    testWidgets('hôte : point d’accès arrêté', (tester) async {
      usePhoneSize(tester);
      final h = playingTable(3);
      await tester.pumpWidget(
        testApp(
          TableBody(
            ui: uiOf(h, 'Alice', isHost: true),
            commands: TableCommands.none,
            haptics: false,
            alert: NetworkAlert.hotspotStopped,
          ),
        ),
      );
      await tester.pump();
      expect(find.text(Textes.hotspotStopped), findsOneWidget);
      expect(find.text(Textes.reconnectWifi), findsNothing);
    });
  });

  group('écran allumé', () {
    testWidgets('allumé pendant le salon et la partie, rendu ensuite', (
      tester,
    ) async {
      final calls = mockDevice(tester);
      Widget effects({required bool awake}) =>
          testApp(SessionEffects(keepAwake: awake, child: const SizedBox()));
      await tester.pumpWidget(effects(awake: false));
      await tester.pumpWidget(effects(awake: true));
      await tester.pumpWidget(effects(awake: true));
      await tester.pumpWidget(testApp(const SizedBox()));
      expect(
        calls.where((c) => c.method == 'keepScreenOn').map((c) => c.arguments),
        [false, true, false],
      );
    });
  });

  group('accessibilité', () {
    testWidgets('table de 8 joueurs avec un texte agrandi à 200 %', (
      tester,
    ) async {
      usePhoneSize(tester);
      final h = playingTable(8);
      await tester.pumpWidget(
        testApp(
          MediaQuery(
            data: const MediaQueryData(
              size: phoneSize,
              textScaler: TextScaler.linear(2),
            ),
            child: TableBody(
              ui: uiOf(h, h.toAct),
              commands: TableCommands.none,
              haptics: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      // Aucun débordement signalé : la table plafonne le texte à 130 %.
      expect(tester.takeException(), isNull);
      expect(find.text(Textes.fold), findsOneWidget);
    });

    testWidgets('grosse mise sur 8 joueurs : la zone de mise ne déborde '
        'pas', (tester) async {
      usePhoneSize(tester);
      final h = playingTable(8);
      final who = h.toAct;
      final o = h.links[who]!.lastRequest!.options;
      // 3 piles de jetons et un montant à 4 chiffres (trouvé par le test
      // d'intégration).
      h.act(who, PlayerAction.raise(o.maxRaiseTo - 5));
      await tester.pumpWidget(
        testApp(
          TableBody(
            ui: uiOf(h, 'Alice'),
            commands: TableCommands.none,
            haptics: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('sièges et actions annoncés au lecteur d’écran', (
      tester,
    ) async {
      usePhoneSize(tester);
      final semantics = tester.ensureSemantics();
      final h = playingTable(3);
      final me = h.toAct;
      await tester.pumpWidget(
        testApp(
          TableBody(
            ui: uiOf(h, me),
            commands: TableCommands.none,
            haptics: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.bySemanticsLabel(RegExp('^$me, .* jetons, .*${Textes.yourTurn}')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp(Textes.fold)), findsWidgets);
      semantics.dispose();
    });
  });
}
