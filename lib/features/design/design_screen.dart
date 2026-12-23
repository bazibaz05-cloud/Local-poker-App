import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/settings/table_design.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/protocol/player_style.dart';
import '../table/table_screen.dart';
import 'design_sample.dart';

/// Choix du design de la table : un aperçu de chacun, et ses réglages.
class DesignScreen extends ConsumerWidget {
  /// Crée l'écran.
  const DesignScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final beginner = ref.watch(beginnerDesignsProvider);
    final current = settings.design.allowed(beginnerDesigns: beginner);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.designTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(
              Textes.designHint,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          for (final design in TableDesign.values)
            _DesignCard(
              design: design,
              selected: current == design,
              blocked: design.helpsBeginners && !beginner,
              choices: settings.designChoices,
              style: settings.style,
              onSelect: () =>
                  controller.update((s) => s.copyWith(design: design)),
              onChoice: (option, index) => controller.update(
                (s) => s.copyWith(
                  designChoices: s.designChoices.withChoice(option, index),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DesignCard extends StatelessWidget {
  const _DesignCard({
    required this.design,
    required this.selected,
    required this.blocked,
    required this.choices,
    required this.style,
    required this.onSelect,
    required this.onChoice,
  });

  final TableDesign design;
  final bool selected;

  /// Interdit par l'hôte de la table en cours.
  final bool blocked;
  final DesignChoices choices;
  final PlayerStyle? style;
  final VoidCallback onSelect;
  final void Function(DesignOption option, int index) onChoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? AppColors.gold : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: selected || blocked ? null : onSelect,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignPreview(
                      design: design,
                      choices: choices,
                      style: style,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            design.label,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            design.hint,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (selected)
                            const Row(
                              children: [
                                Icon(Icons.check_circle, color: AppColors.gold),
                                SizedBox(width: 6),
                                Text(Textes.designInUse),
                              ],
                            )
                          else if (blocked)
                            const Text(Textes.designBlocked)
                          else
                            FilledButton(
                              onPressed: onSelect,
                              child: const Text(Textes.useDesign),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (selected)
                  for (final option in design.options)
                    _OptionRow(
                      option: option,
                      index: choices[option],
                      onChanged: (i) => onChoice(option, i),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.index,
    required this.onChanged,
  });

  final DesignOption option;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(option.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (i, label) in option.choices.indexed)
              ChoiceChip(
                label: Text(label),
                selected: i == index,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => onChanged(i),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Aperçu réduit d'un design, sur une main d'exemple.
class DesignPreview extends StatelessWidget {
  /// Crée l'aperçu.
  const DesignPreview({
    required this.design,
    this.choices = const DesignChoices(),
    this.width = 132,
    this.style,
    super.key,
  });

  /// Design.
  final TableDesign design;

  /// Réglages.
  final DesignChoices choices;

  /// Largeur.
  final double width;

  /// Mon apparence.
  final PlayerStyle? style;

  static const _screen = Size(390, 800);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ExcludeFocus(
      child: IgnorePointer(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: width,
            height: width * _screen.height / _screen.width,
            child: FittedBox(
              child: SizedBox.fromSize(
                size: _screen,
                child: MediaQuery(
                  data: const MediaQueryData(
                    size: _screen,
                    disableAnimations: true,
                  ),
                  child: TickerMode(
                    enabled: false,
                    child: RepaintBoundary(
                      child: TableBody(
                        ui: designSample(style: style),
                        commands: TableCommands.none,
                        design: design,
                        choices: choices,
                        haptics: false,
                        reducedMotion: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
