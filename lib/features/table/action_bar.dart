import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';
import 'bet_sizing.dart';

/// Barre d'action : se coucher, parole ou suivre, miser ou relancer.
class ActionBar extends StatefulWidget {
  /// Crée la barre.
  const ActionBar({
    required this.request,
    required this.bigBlind,
    required this.onAction,
    this.haptics = true,
    super.key,
  });

  /// Demande en cours.
  final ActionRequestPayload request;

  /// Grosse blind (pas des boutons − et +).
  final int bigBlind;

  /// Action choisie.
  final void Function(PlayerAction action) onAction;

  /// Vibration courte à chaque action.
  final bool haptics;

  @override
  State<ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<ActionBar> {
  bool _sizing = false;
  late int _amount;

  BetSizing get _sizer => BetSizing(widget.request.options);

  @override
  void initState() {
    super.initState();
    _amount = _sizer.min;
  }

  @override
  void didUpdateWidget(ActionBar old) {
    super.didUpdateWidget(old);
    if (old.request.requestId != widget.request.requestId) {
      _sizing = false;
      _amount = _sizer.min;
    }
  }

  void _send(PlayerAction action) {
    if (widget.haptics) HapticFeedback.mediumImpact();
    widget.onAction(action);
  }

  void _setAmount(num value) => setState(() => _amount = _sizer.clamp(value));

  @override
  Widget build(BuildContext context) {
    final o = widget.request.options;
    final sizer = _sizer;
    final buttons = <Widget>[
      _BarButton(
        label: Textes.fold,
        color: AppColors.danger,
        onPressed: () => _send(const PlayerAction.fold()),
      ),
      if (o.canCheck)
        _BarButton(
          label: Textes.check,
          onPressed: () => _send(const PlayerAction.check()),
        )
      else if (o.callAmount > 0)
        _BarButton(
          label: o.callIsAllIn
              ? Textes.callAllIn(formatChips(o.callAmount))
              : Textes.call(formatChips(o.callAmount)),
          onPressed: () => _send(const PlayerAction.call()),
        ),
      if (sizer.canSize)
        _BarButton(
          label: _sizing
              ? (_amount >= o.allInTo
                    ? Textes.allIn(formatChips(_amount))
                    : o.canBet
                    ? Textes.betTo(formatChips(_amount))
                    : Textes.raiseTo(formatChips(_amount)))
              : (o.canBet ? Textes.bet : Textes.raise),
          color: AppColors.gold,
          dark: true,
          onPressed: _sizing
              ? () => _send(sizer.actionFor(_amount))
              : () => setState(() {
                  _sizing = true;
                  _amount = sizer.min;
                }),
        )
      else if (o.canAllIn)
        _BarButton(
          label: Textes.allIn(formatChips(o.allInTo)),
          color: AppColors.gold,
          dark: true,
          onPressed: () => _send(const PlayerAction.allIn()),
        ),
    ];
    return Container(
      color: AppColors.panel,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_sizing && sizer.canSize) _sizingPanel(sizer),
          Row(
            children: [
              for (final (i, b) in buttons.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: b),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _sizingPanel(BetSizing sizer) {
    final step = sizer.step(widget.bigBlind);
    final range = sizer.max - sizer.min;
    final unit = widget.request.options.chipUnit <= 0
        ? 1
        : widget.request.options.chipUnit;
    final divisions = range > 0 && range ~/ unit <= 400 ? range ~/ unit : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              for (final preset in BetPreset.values) ...[
                if (preset != BetPreset.values.first) const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () => _setAmount(sizer.preset(preset)),
                    child: Text(switch (preset) {
                      BetPreset.half => Textes.halfPot,
                      BetPreset.threeQuarters => Textes.threeQuarterPot,
                      BetPreset.pot => Textes.pot,
                      BetPreset.allIn => Textes.allInShort,
                    }),
                  ),
                ),
              ],
              IconButton(
                tooltip: Textes.cancel,
                onPressed: () => setState(() => _sizing = false),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Moins',
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                onPressed: _amount > sizer.min
                    ? () => _setAmount(_amount - step)
                    : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Slider(
                  value: _amount.toDouble().clamp(
                    sizer.min.toDouble(),
                    sizer.max.toDouble(),
                  ),
                  min: sizer.min.toDouble(),
                  max: sizer.max <= sizer.min
                      ? sizer.min + 1.0
                      : sizer.max.toDouble(),
                  divisions: divisions,
                  label: formatChips(_amount),
                  semanticFormatterCallback: (v) =>
                      '${formatChips(_sizer.clamp(v))} jetons',
                  onChanged: range <= 0 ? null : _setAmount,
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Plus',
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                onPressed: _amount < sizer.max
                    ? () => _setAmount(_amount + step)
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.label,
    required this.onPressed,
    this.color,
    this.dark = false,
  });

  final String label;
  final VoidCallback onPressed;
  final Color? color;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, minActionButtonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        backgroundColor: color ?? AppColors.feltLight,
        foregroundColor: dark ? Colors.black : AppColors.text,
        textStyle: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
      ),
      onPressed: onPressed,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    );
  }
}
