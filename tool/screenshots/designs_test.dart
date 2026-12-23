// Captures des designs de la table, rendues hors écran.
//
//   flutter test tool/screenshots/designs_test.dart
//
// Les images vont dans `build/screenshots/designs/` (ou dans le dossier donné
// par SCREENSHOT_DIR). DESIGN=console limite les captures à un design. Comme
// `screenshots_test.dart`, ce n'est pas un test.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart' show PlayerAction;
import 'package:poker_local/app/settings/app_settings.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/design/design_screen.dart';
import 'package:poker_local/features/style/style_screen.dart';
import 'package:poker_local/features/style/style_view.dart';
import 'package:poker_local/features/table/designs/beginner_design.dart';
import 'package:poker_local/features/table/designs/design_host.dart';
import 'package:poker_local/features/table/designs/design_model.dart';
import 'package:poker_local/features/table/designs/help/odds.dart';
import 'package:poker_local/features/table/designs/realistic/people.dart';
import 'package:poker_local/features/table/designs/realistic/pixel_props.dart';
import 'package:poker_local/features/table/designs/realistic/room_acts.dart';
import 'package:poker_local/features/table/designs/realistic/room_scene.dart';
import 'package:poker_local/features/table/designs/realistic/scene_state.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../../test/app/designs/fonts.dart';
import '../../test/app/ui_fixtures.dart';

final _key = GlobalKey();
final _out =
    Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots/designs';
final _only = Platform.environment['DESIGN'];

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _show(
  WidgetTester tester,
  TableDesign design,
  TableUi table, {
  Size size = phoneSize,
  DesignChoices choices = const DesignChoices(),
  bool landscape = false,
}) async {
  usePhoneSize(tester, size: landscape ? size.flipped : size);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: testApp(
        TableBody(
          ui: table,
          commands: TableCommands.none,
          design: design,
          choices: choices,
          haptics: false,
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// Laisse finir les mouvements. Le design réaliste prépare ses images hors
/// du temps simulé.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

DesignActions _actions(WidgetTester tester) =>
    tester.state<State<DesignHost>>(find.byType(DesignHost)) as DesignActions;

void main() {
  BeginnerDesign.calculator = computeOdds;
  setUpAll(loadAppFonts);

  final designs = [
    for (final d in TableDesign.values)
      if (d != TableDesign.classique && (_only == null || _only == d.name)) d,
  ];

  for (final d in designs) {
    testWidgets(d.name, (tester) async {
      // Au tour d'Alice, au flop, contre quatre joueurs.
      final h = playingTable(5, seed: 4);
      playOut(
        h,
        stop: () => h.toAct == 'Alice' && h.host.game!.hand!.board.length == 3,
      );
      h.send(
        'Chloé',
        MessageType.look,
        const LookPayload(looking: true).toJson(),
      );
      final flop = uiOf(h, 'Alice');
      await _show(tester, d, flop);
      await _shot(tester, '${d.name}_1_tour');
      _actions(tester).look(looking: true);
      await tester.pump();
      await _settle(tester);
      await _shot(tester, '${d.name}_2_cartes');
      _actions(tester)
        ..look(looking: false)
        ..setSizing(sizing: true);
      await tester.pump();
      await _settle(tester);
      await _shot(tester, '${d.name}_3_mise');
      await _show(tester, d, flop, landscape: true);
      await _shot(tester, '${d.name}_4_paysage');
      _actions(tester).look(looking: true);
      await tester.pump();
      await _settle(tester);
      await _shot(tester, '${d.name}_5_paysage_cartes');
      _actions(tester).look(looking: false);
      // Couché : ses cartes restent en main, et il peut les revoir.
      h.act('Alice', const PlayerAction.fold());
      final folded = uiOf(h, 'Alice');
      await _show(tester, d, folded);
      await _settle(tester);
      await _shot(tester, '${d.name}_5_couche');
      _actions(tester).look(looking: true);
      await tester.pump();
      await _settle(tester);
      await _shot(tester, '${d.name}_5_couche_cartes');
      _actions(tester).look(looking: false);
      playOut(h);
      final loser = testNames
          .take(5)
          .firstWhere((n) => uiOf(h, n).canShowCards);
      await _show(tester, d, uiOf(h, loser));
      await _shot(tester, '${d.name}_6_abattage');
      if (d == TableDesign.realiste) {
        final scene = tester.getRect(find.byType(DesignHost));
        await tester.tapAt(scene.topLeft + const Offset(52, 92));
        await tester.pump();
        await _settle(tester);
        await _shot(tester, '${d.name}_6_tableau_noir');
        Navigator.of(tester.element(find.byType(DesignHost))).pop();
        await _settle(tester);
      }

      final full = playingTable(8, seed: 2);
      playOut(full, stop: () => full.host.game!.hand!.board.length == 4);
      await _show(tester, d, uiOf(full, 'Alice'));
      await _shot(tester, '${d.name}_7_huit_joueurs');
      await _show(tester, d, uiOf(full, 'Alice'), size: const Size(360, 640));
      _actions(tester).look(looking: true);
      await tester.pump();
      await _settle(tester);
      await _shot(tester, '${d.name}_8_petit_ecran');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('${d.name} : couleurs', (tester) async {
      final option = d.options.first;
      final h = playingTable(4, seed: 3);
      playOut(h, stop: () => h.host.game!.hand!.board.length == 3);
      for (var i = 1; i < option.choices.length; i++) {
        await _show(
          tester,
          d,
          uiOf(h, h.toAct),
          choices: const DesignChoices().withChoice(option, i),
        );
        await _shot(tester, '${d.name}_9_${option.name}_$i');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  // Scènes rares du réaliste, dessinées directement.
  testWidgets('scenes', (tester) async {
    if (_only != null) return;
    final props = Props(
      fourColors: false,
      denominations: const [500, 100, 25, 10, 5],
    );
    SceneState state(int n) {
      final s = SceneState(n)
        ..pot = 240
        ..startingStack = 2000
        ..history = const [2000, 1900, 2300, 2100, 2650]
        ..burn = 2.4
        ..dealer = 2;
      for (var i = 0; i < n; i++) {
        s.poses[i]
          ..style = PlayerStyle.ofSeat(i)
          ..name = 'Joueur$i'
          ..stack = 900 + i * 350
          ..hole = 2;
      }
      return s;
    }

    Future<void> save(RoomScene scene, String name) =>
        tester.runAsync(() async {
          final f = scene.frame;
          final done = Completer<ui.Image>();
          ui.decodeImageFromPixels(
            f.pixels.buffer.asUint8List(),
            f.width,
            f.height,
            ui.PixelFormat.rgba8888,
            done.complete,
          );
          final image = await done.future;
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_out/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(data!.buffer.asUint8List());
        });

    final clock = DateTime(2026, 1, 1, 10, 10);
    for (final portrait in [true, false]) {
      final plan = portrait ? RoomPlan(217, 372, 4) : RoomPlan(420, 216, 4);
      final scene = RoomScene(plan, (
        felt: 0,
        mood: portrait ? Mood.winter : Mood.day,
        calm: false,
      ), props);
      final side = portrait ? 'p' : 'l';
      for (final c in Creature.values) {
        for (final t in [0.12, 0.2, 0.5, 0.64, 0.74]) {
          final s = state(5)
            ..abduction = (seat: 1 + c.index % 4, creature: c, t: t);
          scene.compose(s, RoomActs(), 20 + t * 7.4, clock: clock);
          await save(scene, 'scene_${side}_${c.name}_${(t * 100).round()}');
        }
      }
      final mine = state(5)
        ..seated = false
        ..abduction = (seat: 0, creature: Creature.kraken, t: 0.75);
      scene.compose(mine, RoomActs(), 25, clock: clock);
      await save(scene, 'scene_${side}_moi');
      for (final b in Buzz.values) {
        final acts = RoomActs()
          ..buzz = b
          ..buzzAt = 20
          ..cat = 20
          ..window = 20
          ..radio = 1
          ..cuckoo = 20
          ..broken[2] = 20.6;
        final s = state(
          5,
        )..banner = (text: 'VOUS GAGNEZ 240 !', from: 20, length: 3, hot: true);
        scene.compose(s, acts, 21, clock: clock);
        await save(scene, 'scene_${side}_buzz_${b.name}');
      }
      for (final k in Gesture.values) {
        final acts = RoomActs()
          ..gesture = k
          ..gestureAt = 20
          ..seen[1] = (gesture: TableGesture.values.byName(k.name), at: 20)
          ..seen[3] = (gesture: TableGesture.values.byName(k.name), at: 20.1);
        scene.compose(state(5), acts, 20.9, clock: clock);
        await save(scene, 'scene_${side}_geste_${k.name}');
      }
      for (final (n, k) in [TableGesture.smoke, TableGesture.drink].indexed) {
        for (final t in [1.0, 3.2]) {
          final acts = RoomActs()
            ..seen[1] = (gesture: k, at: 20)
            ..seen[2] = (gesture: k, at: 20)
            ..seen[3] = (gesture: k, at: 20)
            ..seen[4] = (gesture: k, at: 20);
          scene.compose(state(5), acts, 20 + t, clock: clock);
          await save(scene, 'scene_${side}_vu_${n}_${(t * 10).round()}');
        }
      }
      final busy = RoomActs()..sip = 20;
      scene.compose(state(5), busy, 21, clock: clock);
      await save(scene, 'scene_${side}_whisky');
      scene.compose(state(5), RoomActs()..puff = 20, 21, clock: clock);
      await save(scene, 'scene_${side}_cigare');
    }
  });

  testWidgets('choix du design', (tester) async {
    if (_only != null) return;
    usePhoneSize(tester);
    await tester.pumpWidget(
      RepaintBoundary(key: _key, child: testApp(const DesignScreen())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 'choix_1');
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 'choix_2');
    await tester.pumpWidget(const SizedBox());
  });

  // Apparences personnalisées : l'écran, puis la même table dans chaque design.
  testWidgets('personnages', (tester) async {
    if (_only != null && _only != 'personnages') return;
    usePhoneSize(tester);
    final mine = PlayerStyle.random(Random(12));
    final store = MemoryStore({
      SettingsController.storageKey: jsonEncode(
        const AppSettings().copyWith(style: () => mine).toJson(),
      ),
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: testApp(const StyleScreen(), store: store),
      ),
    );
    for (final (i, tab) in const [
      Textes.styleTabPerson,
      Textes.styleTabCards,
      Textes.styleTabChips,
    ].indexed) {
      await tester.tap(find.text(tab));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, 'personnage_$i');
    }
    final h = playingTable(6, seed: 4);
    playOut(
      h,
      stop: () => h.toAct == 'Alice' && h.host.game!.hand!.board.length == 3,
    );
    final random = Random(8);
    final styles = {
      for (final id in h.ids.values) id: PlayerStyle.random(random),
    };
    for (final d in TableDesign.values) {
      await _show(tester, d, uiOf(h, 'Alice', styles: styles));
      await _shot(tester, 'personnage_table_${d.name}');
    }
    // Tous les choix, un par ligne : visage, buste, dos et jetons.
    const cell = 60.0;
    usePhoneSize(tester, size: const Size(cell * 11, cell * 1.4 * 12));
    await tester.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: ColoredBox(
          color: const Color(0xFF1F5A3C),
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              for (final part in StylePart.values)
                Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    for (var i = 0; i < part.count; i++)
                      SizedBox(
                        width: cell,
                        height: cell * 1.4,
                        child: Center(child: _choice(part, i)),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    await _shot(tester, 'personnage_choix');
    await tester.pumpWidget(const SizedBox());
  });
}

Widget _choice(StylePart part, int i) {
  final style = const PlayerStyle().withChoice(part, i);
  return switch (part) {
    StylePart.back || StylePart.backColor => SizedBox(
      width: 50,
      height: 70,
      child: StyledBack(style),
    ),
    StylePart.chip || StylePart.chipColor => PixelSpriteView(
      PixelSprite.chip(style, color: 0x2F86A8, mark: 0xFDF3DC, big: true),
      width: 48,
    ),
    _ => PixelSpriteView(PixelSprite(drawBust(style)), width: 58),
  };
}
