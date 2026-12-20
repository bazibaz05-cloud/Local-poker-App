import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/textes.dart';

/// Modification de la structure des blinds, niveau par niveau.
class LevelsEditorScreen extends StatefulWidget {
  /// Crée l'écran à partir de [initial].
  const LevelsEditorScreen({super.key, required this.initial});

  /// Niveaux de départ.
  final List<BlindLevel> initial;

  @override
  State<LevelsEditorScreen> createState() => _LevelsEditorScreenState();
}

class _LevelsEditorScreenState extends State<LevelsEditorScreen> {
  late final List<(TextEditingController, TextEditingController)> _rows = [
    for (final l in widget.initial) _row(l.smallBlind, l.bigBlind),
  ];

  (TextEditingController, TextEditingController) _row(int sb, int bb) =>
      (TextEditingController(text: '$sb'), TextEditingController(text: '$bb'));

  @override
  void dispose() {
    for (final (a, b) in _rows) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  /// Niveaux saisis, ou le problème à corriger.
  (List<BlindLevel>?, String?) _levels() {
    final levels = <BlindLevel>[];
    for (final (i, (a, b)) in _rows.indexed) {
      final sb = int.tryParse(a.text);
      final bb = int.tryParse(b.text);
      if (sb == null || bb == null || sb <= 0 || bb <= 0) {
        return (null, '${Textes.level} ${i + 1} : blinds manquantes.');
      }
      if (sb > bb) {
        return (
          null,
          '${Textes.level} ${i + 1} : la petite blind dépasse la grosse.',
        );
      }
      if (levels.isNotEmpty && bb < levels.last.bigBlind) {
        return (null, '${Textes.level} ${i + 1} : les blinds diminuent.');
      }
      levels.add(BlindLevel(sb, bb));
    }
    if (levels.isEmpty) return (null, 'Il faut au moins un niveau.');
    return (levels, null);
  }

  void _add() {
    final last = _rows.isEmpty ? null : _rows.last;
    final bb = (int.tryParse(last?.$2.text ?? '') ?? 10) * 2;
    setState(() => _rows.add(_row(bb ~/ 2, bb)));
  }

  @override
  Widget build(BuildContext context) {
    final (levels, error) = _levels();
    return Scaffold(
      appBar: AppBar(
        title: const Text(Textes.editLevels),
        actions: [
          TextButton(
            onPressed: levels == null
                ? null
                : () => Navigator.pop(context, levels),
            child: const Text(Textes.confirm),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final (i, (sb, bb)) in _rows.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    SizedBox(width: 36, child: Text('${i + 1}')),
                    Expanded(child: _field(sb, Textes.smallBlind)),
                    const SizedBox(width: 8),
                    Expanded(child: _field(bb, Textes.bigBlind)),
                    IconButton(
                      tooltip: 'Supprimer le niveau ${i + 1}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _rows.length <= 1
                          ? null
                          : () => setState(() {
                              final removed = _rows.removeAt(i);
                              removed.$1.dispose();
                              removed.$2.dispose();
                            }),
                    ),
                  ],
                ),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text(Textes.addLevel),
              onPressed: _add,
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(7),
    ],
    decoration: InputDecoration(labelText: label, isDense: true),
    onChanged: (_) => setState(() {}),
  );
}
