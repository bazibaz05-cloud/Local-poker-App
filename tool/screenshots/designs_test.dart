// Captures des designs de la table, rendues hors écran.
//
//   flutter test tool/screenshots/designs_test.dart
//
// Les images vont dans `build/screenshots/designs/` (ou dans le dossier donné
// par SCREENSHOT_DIR). DESIGN=console limite les captures à un design. Comme
// `screenshots_test.dart`, ce n'est pas un test.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/features/design/design_screen.dart';
import 'package:poker_local/features/table/designs/beginner_design.dart';
import 'package:poker_local/features/table/designs/design_host.dart';
import 'package:poker_local/features/table/designs/design_model.dart';
import 'package:poker_local/features/table/designs/help/odds.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../../test/app/ui_fixtures.dart';

final _key = GlobalKey();
final _out =
    Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots/designs';
final _only = Platform.environment['DESIGN'];

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  final material =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  final families = <String, List<String>>{
    for (final f in ['Roboto', 'FlutterTest'])
      f: [
        for (final w in ['Regular', 'Medium', 'Bold'])
          '$material/Roboto-$w.ttf',
      ],
    'MaterialIcons': ['$material/MaterialIcons-Regular.otf'],
  };
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.ttf')) continue;
    families.putIfAbsent(name.split('-').first, () => []).add(f.path);
  }
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    files.map(file).forEach(loader.addFont);
    await loader.load();
  }
}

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
  // Le design réaliste prépare ses images hors du temps simulé.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }
}

DesignActions _actions(WidgetTester tester) =>
    tester.state<State<DesignHost>>(find.byType(DesignHost)) as DesignActions;

void main() {
  BeginnerDesign.calculator = computeOdds;
  setUpAll(_loadFonts);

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
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, '${d.name}_2_cartes');
      _actions(tester)
        ..look(looking: false)
        ..setSizing(sizing: true);
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, '${d.name}_3_mise');
      await _show(tester, d, flop, landscape: true);
      await _shot(tester, '${d.name}_4_paysage');
      _actions(tester).look(looking: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, '${d.name}_5_paysage_cartes');
      playOut(h);
      final loser = testNames
          .take(5)
          .firstWhere((n) => uiOf(h, n).canShowCards);
      await _show(tester, d, uiOf(h, loser));
      await _shot(tester, '${d.name}_6_abattage');

      final full = playingTable(8, seed: 2);
      playOut(full, stop: () => full.host.game!.hand!.board.length == 4);
      await _show(tester, d, uiOf(full, 'Alice'));
      await _shot(tester, '${d.name}_7_huit_joueurs');
      await _show(tester, d, uiOf(full, 'Alice'), size: const Size(360, 640));
      _actions(tester).look(looking: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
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
}
