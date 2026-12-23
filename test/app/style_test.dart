import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poker_local/app/settings/app_settings.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/style/style_art.dart';
import 'package:poker_local/features/style/style_looks.dart';
import 'package:poker_local/features/style/style_screen.dart';
import 'package:poker_local/features/style/style_view.dart';
import 'package:poker_local/features/table/designs/realistic/people.dart';
import 'package:poker_local/features/table/designs/realistic/raster.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/network/network.dart';

import 'designs/fonts.dart';
import 'ui_fixtures.dart';

/// Dessins qui dépendent de [part].
List<Raster> _drawings(StylePart part, PlayerStyle style) => switch (part) {
  StylePart.back || StylePart.backColor => [
    // Tailles du saloon : la table, l'abattage, ma main.
    for (final (w, h) in const [(13, 10), (25, 34), (42, 40)])
      Raster.draw(w, h, (g) => drawCardBack(g, style)),
  ],
  StylePart.chip || StylePart.chipColor => [
    for (final big in const [false, true])
      drawChip(style, color: 0x2F86A8, mark: 0xFDF3DC, big: big),
  ],
  _ => [drawFace(style), drawBust(style)],
};

void main() {
  setUpAll(loadAppFonts);

  test('chaque choix a un nom et change tous les dessins', () {
    for (final part in StylePart.values) {
      expect(
        StyleLooks.choicesOf(part),
        hasLength(part.count),
        reason: '$part',
      );
      final colors = StyleLooks.colorsOf(part);
      if (colors != null) expect(colors, hasLength(part.count));
      final seen = <int, Set<String>>{};
      for (var i = 0; i < part.count; i++) {
        final style = const PlayerStyle().withChoice(part, i);
        for (final (n, d) in _drawings(part, style).indexed) {
          final fresh = seen.putIfAbsent(n, () => {}).add(d.pixels.join(','));
          expect(fresh, isTrue, reason: '$part, choix $i, dessin $n');
        }
      }
    }
  });

  test('toutes les combinaisons se dessinent, chapeau compris', () {
    final random = Random(3);
    for (var i = 0; i < 150; i++) {
      final style = PlayerStyle.random(random);
      expect(drawFace(style).pixels.any((p) => p != 0), isTrue);
      expect(drawBust(style).pixels.any((p) => p != 0), isTrue);
    }
  });

  test('apparence enregistrée, puis oubliée', () {
    final style = PlayerStyle.random(Random(1));
    final settings = const AppSettings().copyWith(style: () => style);
    expect(AppSettings.fromJson(settings.toJson()), settings);
    expect(settings.copyWith(volume: 0.5).style, style);
    expect(settings.copyWith(style: () => null).style, isNull);
  });

  testWidgets('écran : choisir, tirer au hasard, revenir', (tester) async {
    usePhoneSize(tester);
    final store = MemoryStore();
    PlayerStyle? saved() => AppSettings.fromJson(
      readJsonObject(store, SettingsController.storageKey) ?? const {},
    ).style;
    await tester.pumpWidget(testApp(const StyleScreen(), store: store));
    await tester.tap(find.byTooltip('Bouclés'));
    await tester.pumpAndSettle();
    expect(saved()![StylePart.hair], 1);
    await tester.tap(find.text(Textes.styleTabCards));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Crâne'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.styleTabChips));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Turquoise'));
    await tester.pumpAndSettle();
    expect(saved()![StylePart.hair], 1);
    expect(saved()![StylePart.back], 6);
    expect(saved()![StylePart.chipColor], 2);
    await tester.tap(find.byTooltip(Textes.styleRandom));
    await tester.pumpAndSettle();
    expect(saved(), isNotNull);
    await tester.tap(find.byTooltip(Textes.styleReset));
    await tester.pumpAndSettle();
    expect(saved(), isNull);
  });

  testWidgets('petits écrans et texte agrandi : rien ne déborde', (
    tester,
  ) async {
    for (final size in const [Size(320, 480), Size(740, 360)]) {
      usePhoneSize(tester, size: size);
      await tester.pumpWidget(
        testApp(
          const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: StyleScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets(
    'à la table, chaque design prend les visages et les dos choisis',
    (tester) async {
      usePhoneSize(tester);
      final h = playingTable(3, seed: 4);
      final random = Random(5);
      final ui = uiOf(
        h,
        'Alice',
        styles: {for (final id in h.ids.values) id: PlayerStyle.random(random)},
      );
      for (final design in TableDesign.values) {
        if (design == TableDesign.realiste) continue;
        await tester.pumpWidget(
          testApp(
            TableBody(
              ui: ui,
              commands: TableCommands.none,
              design: design,
              haptics: false,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(PixelSpriteView), switch (design) {
          TableDesign.classique ||
          TableDesign.console ||
          TableDesign.debutantLight => findsAtLeast(2),
          _ => findsWidgets,
        }, reason: design.name);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
