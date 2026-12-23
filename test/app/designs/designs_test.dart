import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/session/session_controller.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/design/design_screen.dart';
import 'package:poker_local/features/table/designs/beginner_design.dart';
import 'package:poker_local/features/table/designs/design_host.dart';
import 'package:poker_local/features/table/designs/design_model.dart';
import 'package:poker_local/features/table/designs/help/odds.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../../network/host_harness.dart';
import '../ui_fixtures.dart';
import 'fonts.dart';

final _designs = TableDesign.values.where((d) => d != TableDesign.classique);

/// Affiche [ui] avec [design], après l'état précédent s'il y en a un.
Future<void> _show(
  WidgetTester tester,
  TableDesign design,
  TableUi ui, {
  Size size = const Size(390, 780),
  TableCommands? commands,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      TableBody(
        ui: ui,
        commands: commands ?? TableCommands.none,
        design: design,
        haptics: false,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(() async {
    BeginnerDesign.calculator = computeOdds;
    await loadAppFonts();
  });

  testWidgets('Débutant : couché, les chances du tour précédent s’effacent', (
    tester,
  ) async {
    final h = playingTable(4);
    playOut(
      h,
      stop: () => h.toAct == 'Alice' && h.host.game!.hand!.board.length == 3,
    );
    await _show(tester, TableDesign.debutant, uiOf(h, 'Alice'));
    expect(find.textContaining('%'), findsWidgets);
    h.act('Alice', const PlayerAction.fold());
    playOut(h, stop: () => h.host.game!.hand!.board.length == 4);
    await _show(tester, TableDesign.debutant, uiOf(h, 'Alice'));
    expect(find.text('Vous êtes couché'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await _close(tester);
  });

  testWidgets('les gestes des autres se voient dans chaque design', (
    tester,
  ) async {
    for (final design in TableDesign.values) {
      final h = playingTable(3);
      await _show(tester, design, uiOf(h, 'Alice'));
      expect(find.text('Fume'), findsNothing);
      h.send(
        'Bob',
        MessageType.gesture,
        const GesturePayload(gesture: TableGesture.smoke).toJson(),
      );
      await _show(tester, design, uiOf(h, 'Alice'));
      expect(tester.takeException(), isNull, reason: design.label);
      // Le réaliste dessine le geste au lieu de l'écrire.
      expect(
        find.text('Fume'),
        design == TableDesign.realiste ? findsNothing : findsOneWidget,
        reason: design.label,
      );
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Fume'), findsNothing, reason: design.label);
      await _close(tester);
    }
  });

  testWidgets('choix du design : les designs interdits ne se choisissent pas', (
    tester,
  ) async {
    usePhoneSize(tester);
    final store = MemoryStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          beginnerDesignsProvider.overrideWithValue(false),
        ],
        child: const TestShell(child: DesignScreen()),
      ),
    );
    await tester.scrollUntilVisible(
      find.text(TableDesign.debutantLight.label),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining(Textes.designBlocked), findsWidgets);
    await tester.tap(
      find.text(TableDesign.debutantLight.label),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.read(SettingsController.storageKey), isNull);
  });

  for (final design in _designs) {
    group(design.label, () {
      testWidgets('tient à 2, 5 et 8 joueurs, dans les deux sens', (
        tester,
      ) async {
        for (final n in [2, 5, 8]) {
          final h = playingTable(n);
          playOut(h, stop: () => h.host.game!.hand!.board.length == 3);
          for (final size in const [
            Size(390, 780),
            Size(320, 568),
            Size(780, 360),
            Size(568, 320),
          ]) {
            await _show(tester, design, uiOf(h, h.toAct), size: size);
            expect(tester.takeException(), isNull, reason: '$n, $size');
            expect(find.textContaining('Check'), findsWidgets);
          }
        }
        await _close(tester);
      });

      testWidgets('joue, règle une mise et regarde ses cartes', (tester) async {
        final h = playingTable(3);
        playOut(h, stop: () => h.host.game!.hand!.board.length == 3);
        final played = <PlayerAction>[];
        final looks = <bool>[];
        await _show(
          tester,
          design,
          uiOf(h, h.toAct),
          commands: _commands(act: played.add, look: looks.add),
        );
        (tester.state<State<DesignHost>>(
          find.byType(DesignHost),
        ) as DesignActions).look(looking: true);
        await tester.pump(const Duration(milliseconds: 300));
        expect(looks, [true]);
        await tester.tap(find.text(Textes.bet));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Max'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.textContaining('Tapis').last);
        await tester.pump(const Duration(milliseconds: 300));
        expect(played, hasLength(1));
        expect(tester.takeException(), isNull);
        await _close(tester);
        // Quitter la table repose les cartes.
        expect(looks, [true, false]);
      });

      testWidgets('fin de main : le perdant peut montrer ses cartes', (
        tester,
      ) async {
        final (h, loser) = _lostHand();
        final shown = <int>[];
        await _show(
          tester,
          design,
          uiOf(h, loser),
          commands: _commands(showHand: shown.add),
        );
        expect(find.text(Textes.keepHidden), findsOneWidget);
        await tester.tap(find.text(Textes.showCards));
        await tester.pump(const Duration(milliseconds: 300));
        expect(shown, [h.host.game!.handNumber]);
        expect(find.text(Textes.showCards), findsNothing);
        await _close(tester);
      });

      testWidgets('spectateur et pause', (tester) async {
        final h = playingTable(4);
        final ui = uiOf(h, 'Alice');
        await _show(
          tester,
          design,
          TableUi(
            table: ui.table,
            config: ui.config,
            remainingMs: ui.remainingMs,
            isHost: true,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(Textes.fold), findsNothing);
        h.host.pause();
        await _show(tester, design, uiOf(h, h.toAct));
        expect(tester.takeException(), isNull);
        expect(find.text(Textes.fold), findsNothing);
        await _close(tester);
      });

      testWidgets('suit une partie entière sans erreur', (tester) async {
        final h = playingTable(3, config: TableConfig(startingStack: 400));
        playGame(h);
        final all = h.links['Alice']!.sent;
        final first = all.indexWhere((m) => m.type == MessageType.tableState);
        await _show(tester, design, uiOf(h, 'Alice', messages: first + 1));
        for (var i = first + 2; i <= all.length; i++) {
          await tester.pumpWidget(
            testApp(
              TableBody(
                ui: uiOf(h, 'Alice', messages: i),
                commands: TableCommands.none,
                design: design,
                haptics: false,
              ),
            ),
          );
          await tester.pump(Duration(milliseconds: 40 + i * 37 % 900));
          expect(tester.takeException(), isNull, reason: 'message $i');
        }
        await _close(tester);
      });
    });
  }

  testWidgets('cinq secondes pour montrer, puis les cartes restent cachées', (
    tester,
  ) async {
    final (h, loser) = _lostHand();
    await _show(tester, TableDesign.minimaliste, uiOf(h, loser));
    expect(find.text(Textes.showCards), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(Textes.showCards), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text(Textes.showCards), findsNothing);
    await _close(tester);
  });
}

TableCommands _commands({
  void Function(PlayerAction action)? act,
  void Function(bool looking)? look,
  void Function(int hand)? showHand,
}) => TableCommands(
  act: (a) {
    act?.call(a);
    return true;
  },
  pause: () => false,
  resume: () => false,
  sitBack: () => false,
  retry: () {},
  newGame: () {},
  settings: () {},
  quit: () {},
  look: ({required looking}) => look?.call(looking),
  showHand: (hand) {
    showHand?.call(hand);
    return true;
  },
);

/// Une main à trois finie, et un perdant qui n'a pas montré ses cartes.
(HostHarness, String) _lostHand() {
  for (var seed = 1; ; seed++) {
    final h = playingTable(3, seed: seed);
    playOut(h);
    for (final name in h.links.keys) {
      if (uiOf(h, name).canShowCards) return (h, name);
    }
  }
}
