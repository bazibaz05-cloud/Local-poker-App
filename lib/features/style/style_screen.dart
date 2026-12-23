import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/protocol/player_style.dart';
import '../table/designs/realistic/people.dart';
import 'style_looks.dart';
import 'style_view.dart';

/// Onglets de la personnalisation et ce que chacun règle.
enum _Tab {
  person(Textes.styleTabPerson, [
    StylePart.skin,
    StylePart.hair,
    StylePart.hairColor,
    StylePart.beard,
    StylePart.hat,
    StylePart.accessory,
    StylePart.outfit,
    StylePart.outfitColor,
  ]),
  cards(Textes.styleTabCards, [StylePart.back, StylePart.backColor]),
  chips(Textes.styleTabChips, [StylePart.chip, StylePart.chipColor]);

  const _Tab(this.label, this.parts);

  final String label;
  final List<StylePart> parts;
}

/// Mon personnage, le dos de mes cartes et mes jetons, vus par toute la
/// table.
class StyleScreen extends ConsumerStatefulWidget {
  /// Crée l'écran.
  const StyleScreen({super.key});

  @override
  ConsumerState<StyleScreen> createState() => _StyleScreenState();
}

class _StyleScreenState extends ConsumerState<StyleScreen> {
  final _random = Random();
  var _tab = _Tab.person;

  void _choose(PlayerStyle? style) => ref
      .read(settingsProvider.notifier)
      .update((s) => s.copyWith(style: () => style));

  @override
  Widget build(BuildContext context) {
    final chosen = ref.watch(settingsProvider.select((s) => s.style));
    final style = chosen ?? const PlayerStyle();
    return Scaffold(
      appBar: AppBar(
        title: const Text(Textes.styleTitle),
        actions: [
          IconButton(
            tooltip: Textes.styleReset,
            icon: const Icon(Icons.restart_alt),
            onPressed: chosen == null ? null : () => _choose(null),
          ),
          IconButton(
            tooltip: Textes.styleRandom,
            icon: const Icon(Icons.casino),
            onPressed: () => _choose(PlayerStyle.random(_random)),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Flexible(child: StylePreview(style: style)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<_Tab>(
                showSelectedIcon: false,
                segments: [
                  for (final t in _Tab.values)
                    ButtonSegment(value: t, label: Text(t.label)),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.single),
              ),
            ),
            Expanded(
              flex: 2,
              child: ListView(
                key: ValueKey(_tab),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  for (final part in _tab.parts)
                    _PartRow(
                      part: part,
                      style: style,
                      onChanged: (i) => _choose(style.withChoice(part, i)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Le personnage, deux cartes de dos et quelques jetons.
class StylePreview extends StatelessWidget {
  /// Crée l'aperçu.
  const StylePreview({required this.style, super.key});

  /// Apparence.
  final PlayerStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: Textes.stylePreview,
    image: true,
    child: Container(
      width: double.infinity,
      height: 236,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(
        color: AppColors.feltLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: FittedBox(
        alignment: Alignment.bottomCenter,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            PixelSpriteView(
              PixelSprite.cached(('buste', style), () => drawBust(style)),
              width: 168,
            ),
            const SizedBox(width: 16),
            Column(
              children: [
                Row(
                  children: [
                    for (final angle in const [-0.06, 0.06])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Transform.rotate(
                          angle: angle,
                          child: SizedBox(
                            width: 62.5,
                            height: 87.5,
                            child: StyledBack(style),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (color, mark, count) in const [
                      (0x33384D, 0xE8B84A, 3),
                      (0x2F86A8, 0xFDF3DC, 5),
                      (0xE0523E, 0xFDF3DC, 4),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _Pile(
                          PixelSprite.chip(
                            style,
                            color: color,
                            mark: mark,
                            big: true,
                          ),
                          count: count,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _Pile extends StatelessWidget {
  const _Pile(this.chip, {required this.count});

  final PixelSprite chip;
  final int count;

  static const _pixel = 3.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: chip.width * _pixel,
    height: (chip.height + 3 * (count - 1)) * _pixel,
    child: Stack(
      children: [
        for (var i = 0; i < count; i++)
          Positioned(
            bottom: i * 3 * _pixel,
            child: PixelSpriteView(chip, width: chip.width * _pixel),
          ),
      ],
    ),
  );
}

class _PartRow extends StatelessWidget {
  const _PartRow({
    required this.part,
    required this.style,
    required this.onChanged,
  });

  final StylePart part;
  final PlayerStyle style;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final names = StyleLooks.choicesOf(part);
    final colors = StyleLooks.colorsOf(part);
    final chosen = style[part];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${StyleLooks.labelOf(part)} : ${names[chosen]}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, name) in names.indexed)
                Semantics(
                  button: true,
                  selected: i == chosen,
                  label: '${StyleLooks.labelOf(part)}, $name',
                  excludeSemantics: true,
                  child: Tooltip(
                    message: name,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => onChanged(i),
                      child: Container(
                        width: colors == null ? 60 : 48,
                        height: colors == null ? 60 : 48,
                        padding: const EdgeInsets.all(4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.panel,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: i == chosen
                                ? AppColors.gold
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: _sample(i, colors),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sample(int i, List<int>? colors) {
    // « Selon la valeur » n'est pas une couleur : on montre un jeton.
    final perValue = part == StylePart.chipColor && i == 0;
    if (colors != null && !perValue) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0xFF000000 | colors[i]),
          borderRadius: BorderRadius.circular(5),
        ),
        child: const SizedBox.expand(),
      );
    }
    final tried = style.withChoice(part, i);
    return switch (part) {
      StylePart.back => SizedBox(
        width: 35,
        height: 49,
        child: StyledBack(tried),
      ),
      StylePart.chip || StylePart.chipColor => PixelSpriteView(
        PixelSprite.chip(tried, color: 0x2F86A8, mark: 0xFDF3DC, big: true),
        width: perValue ? 32 : 48,
      ),
      _ => FaceView(tried, width: 48),
    };
  }
}
