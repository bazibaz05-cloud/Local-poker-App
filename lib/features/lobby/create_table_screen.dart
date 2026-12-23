import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/router.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../network/network.dart';
import 'blind_presets.dart';
import 'levels_editor_screen.dart';

/// Table préparée à la création, en attente du choix du réseau.
final class TableDraft {
  /// Crée le brouillon.
  const TableDraft({
    required this.config,
    required this.playing,
    required this.pseudo,
  });

  /// Configuration de la table.
  final TableConfig config;

  /// L'hôte joue aussi.
  final bool playing;

  /// Pseudo de l'hôte (s'il joue).
  final String pseudo;
}

/// Vérifie un pseudo (1 à 12 caractères, sans caractère de contrôle).
bool isValidPseudo(String text) {
  final pseudo = text.trim();
  final length = pseudo.runes.length;
  return length >= 1 &&
      length <= maxPseudoLength &&
      !pseudo.runes.any((r) => r < 0x20 || (r >= 0x7F && r < 0xA0));
}

/// Création d'une table : jetons, blinds, minuteurs, joueurs.
class CreateTableScreen extends ConsumerStatefulWidget {
  /// Crée l'écran.
  const CreateTableScreen({super.key});

  @override
  ConsumerState<CreateTableScreen> createState() => _CreateTableScreenState();
}

class _CreateTableScreenState extends ConsumerState<CreateTableScreen> {
  static const _stackChoices = [500, 1000, 1500, 2000, 3000, 5000, 10000];
  static const _durationChoices = [3, 5, 6, 10, 12, 15, 20, 30, 45, 60];
  static const _actionChoices = [10, 15, 20, 30, 45, 60, 90, 120];
  static const _bankChoices = [0, 30, 60, 90, 120, 180, 300];

  final _sb = TextEditingController(text: '10');
  final _bb = TextEditingController(text: '20');
  late final TextEditingController _pseudo;
  late final List<TextEditingController> _chipValues;

  int _stack = 2000;
  bool _increase = true;
  BlindPreset _preset = BlindPreset.normal;
  int _levelMinutes = BlindPreset.normal.levelDuration.inMinutes;
  List<BlindLevel>? _customLevels;
  int _actionSeconds = 30;
  int _bankSeconds = 60;
  int _maxPlayers = TableConfig.maxSeats;
  bool _playing = true;
  bool _beginnerDesigns = true;

  @override
  void initState() {
    super.initState();
    _pseudo = TextEditingController(
      text: ref.read(settingsProvider).lastPseudo,
    );
    _chipValues = [
      for (final d in ChipSet.standard.denominations.reversed)
        TextEditingController(text: '${d.value}'),
    ];
  }

  @override
  void dispose() {
    for (final c in [_sb, _bb, _pseudo, ..._chipValues]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _int(TextEditingController c) => int.tryParse(c.text.trim());

  /// Jeux de jetons saisis (couleurs et noms fixes, valeurs modifiables).
  (ChipSet?, String?) _chipSet() {
    final defaults = ChipSet.standard.denominations.reversed.toList();
    final list = <ChipDenomination>[];
    for (var i = 0; i < defaults.length; i++) {
      final value = _int(_chipValues[i]);
      if (value == null) return (null, 'Valeur de jeton invalide.');
      list.add(
        ChipDenomination(
          value: value,
          color: defaults[i].color,
          nameFr: defaults[i].nameFr,
        ),
      );
    }
    final errors = ChipSet.validationErrors(list);
    if (errors.isNotEmpty) return (null, errors.first);
    return (ChipSet(list), null);
  }

  /// Configuration saisie, ou le premier problème à corriger.
  (TableConfig?, String?) _config() {
    final (chips, chipError) = _chipSet();
    if (chips == null) return (null, chipError);
    final sb = _int(_sb);
    final bb = _int(_bb);
    if (sb == null || bb == null || sb <= 0 || bb <= 0) {
      return (null, 'Saisissez la petite et la grosse blind.');
    }
    if (sb > bb) return (null, 'La petite blind dépasse la grosse blind.');
    if (sb % chips.unit != 0 || bb % chips.unit != 0) {
      return (
        null,
        'Les blinds doivent être des multiples de ${chips.unit} '
            '(plus petit jeton).',
      );
    }
    final BlindStructure structure;
    final custom = _customLevels;
    if (!_increase) {
      structure = BlindStructure.fixed(BlindLevel(sb, bb));
    } else if (custom != null && custom.isNotEmpty) {
      structure = BlindStructure([BlindLevel(sb, bb), ...custom.skip(1)]);
    } else {
      structure = _preset.build(smallBlind: sb, bigBlind: bb, unit: chips.unit);
    }
    final config = TableConfig(
      startingStack: _stack,
      maxPlayers: _maxPlayers,
      blindStructure: structure,
      levelDuration: _increase ? Duration(minutes: _levelMinutes) : null,
      actionTimeout: Duration(seconds: _actionSeconds),
      timeBank: Duration(seconds: _bankSeconds),
      chipSet: chips,
      beginnerDesigns: _beginnerDesigns,
    );
    final errors = config.validate();
    if (errors.isNotEmpty) return (null, errors.first);
    if (_playing && !isValidPseudo(_pseudo.text)) {
      return (null, Textes.invalidPseudo);
    }
    return (config, null);
  }

  void _continue() {
    final (config, _) = _config();
    if (config == null) return;
    final pseudo = _pseudo.text.trim();
    if (_playing) {
      ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(lastPseudo: pseudo));
    }
    unawaited(
      Navigator.pushNamed(
        context,
        Routes.hostNetwork,
        arguments: TableDraft(
          config: config,
          playing: _playing,
          pseudo: pseudo,
        ),
      ),
    );
  }

  Future<void> _editLevels() async {
    final (config, _) = _config();
    final start =
        _customLevels ??
        config?.blindStructure.levels ??
        BlindStructure.standard.levels;
    final edited = await Navigator.push<List<BlindLevel>>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LevelsEditorScreen(initial: start),
      ),
    );
    if (edited == null || edited.isEmpty || !mounted) return;
    setState(() {
      _customLevels = edited;
      _sb.text = '${edited.first.smallBlind}';
      _bb.text = '${edited.first.bigBlind}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final (config, error) = _config();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.createTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _Section(Textes.startingStack),
            _Choices<int>(
              values: _stackChoices,
              selected: _stack,
              label: formatChips,
              onSelected: (v) => setState(() => _stack = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    controller: _sb,
                    label: Textes.smallBlind,
                    onChanged: () => setState(() => _customLevels = null),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NumberField(
                    controller: _bb,
                    label: Textes.bigBlind,
                    onChanged: () => setState(() => _customLevels = null),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(Textes.blindLevels),
              value: _increase,
              onChanged: (v) => setState(() => _increase = v),
            ),
            if (_increase) ...[
              Text(Textes.structure, style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<BlindPreset>(
                segments: const [
                  ButtonSegment(
                    value: BlindPreset.fast,
                    label: Text(Textes.presetFast),
                  ),
                  ButtonSegment(
                    value: BlindPreset.normal,
                    label: Text(Textes.presetNormal),
                  ),
                  ButtonSegment(
                    value: BlindPreset.slow,
                    label: Text(Textes.presetSlow),
                  ),
                ],
                selected: {_preset},
                onSelectionChanged: (s) => setState(() {
                  _preset = s.first;
                  _levelMinutes = _preset.levelDuration.inMinutes;
                  _customLevels = null;
                }),
              ),
              const SizedBox(height: 12),
              Text(Textes.levelDuration, style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              _Choices<int>(
                values: _durationChoices,
                selected: _levelMinutes,
                label: (m) => '$m min',
                onSelected: (v) => setState(() => _levelMinutes = v),
              ),
              if (config != null) ...[
                const SizedBox(height: 8),
                Text(
                  config.blindStructure.levels
                      .take(8)
                      .map(formatBlinds)
                      .join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.edit),
                  label: Text(
                    _customLevels == null
                        ? Textes.editLevels
                        : '${Textes.editLevels} (${_customLevels!.length})',
                  ),
                  onPressed: _editLevels,
                ),
              ),
            ],
            _Section(Textes.actionTimer),
            _Choices<int>(
              values: _actionChoices,
              selected: _actionSeconds,
              label: (s) => formatDuration(Duration(seconds: s)),
              onSelected: (v) => setState(() => _actionSeconds = v),
            ),
            _Section(Textes.timeBank),
            _Choices<int>(
              values: _bankChoices,
              selected: _bankSeconds,
              label: (s) => s == 0
                  ? Textes.timeBankOff
                  : formatDuration(Duration(seconds: s)),
              onSelected: (v) => setState(() => _bankSeconds = v),
            ),
            _Section(Textes.maxPlayers),
            _Choices<int>(
              values: const [2, 3, 4, 5, 6, 7, 8],
              selected: _maxPlayers,
              label: (n) => '$n',
              onSelected: (v) => setState(() => _maxPlayers = v),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(Textes.beginnerDesigns),
              subtitle: const Text(Textes.beginnerDesignsHint),
              value: _beginnerDesigns,
              onChanged: (v) => setState(() => _beginnerDesigns = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(Textes.iPlayToo),
              value: _playing,
              onChanged: (v) => setState(() => _playing = v),
            ),
            if (_playing)
              // Des lignes apparaissent plus haut quand la saisie devient
              // valable : sans clé, le champ perdrait la main en pleine frappe.
              TextField(
                key: const ValueKey('pseudo'),
                controller: _pseudo,
                maxLength: maxPseudoLength,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: Textes.pseudo,
                  helperText: Textes.pseudoHint,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ExpansionTile(
              key: const ValueKey('advanced'),
              tilePadding: EdgeInsets.zero,
              title: const Text(Textes.advanced),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Textes.chipValues,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
                const SizedBox(height: 8),
                for (final (i, d)
                    in ChipSet.standard.denominations.reversed.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: Color(d.color),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(width: 64, child: Text(d.nameFr)),
                        Expanded(
                          child: _NumberField(
                            controller: _chipValues[i],
                            label: 'Valeur',
                            onChanged: () => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: config == null ? null : _continue,
              child: const Text(Textes.next),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) label;
  final void Function(T value) onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(label(v)),
          selected: v == selected,
          onSelected: (_) => onSelected(v),
        ),
    ],
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(7),
    ],
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => onChanged(),
  );
}
