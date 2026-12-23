import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/format.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';

/// Nouvelle à annoncer après l'instantané [t] (fonction pure, testée) :
/// joueur exclu, nouvelle chance accordée ou refusée. `null` : rien.
String? tableNewsText(TableStatePayload t, int? mySeat) {
  String name(int? seat) {
    for (final s in t.seats) {
      if (s.seat == seat) return s.pseudo;
    }
    return '?';
  }

  String? text;
  for (final e in t.events) {
    switch (e.type) {
      case TableEventType.chipsShared:
        final mine = e.shares.where((s) => s.seat == mySeat).firstOrNull;
        text = mine == null
            ? Textes.chipsShared(name(e.seat))
            : Textes.chipsSharedMine(name(e.seat), formatChips(mine.amount));
      case TableEventType.rebuy:
        final amount = formatChips(switch (e.data['amount']) {
          final int v => v,
          _ => 0,
        });
        text = e.seat == mySeat
            ? Textes.rebuyMine(amount)
            : Textes.rebuyBack(name(e.seat), amount);
      case TableEventType.rebuyRefused when e.seat == mySeat:
        text = Textes.rebuyRefused;
      default:
    }
  }
  return text;
}

/// Bandeau des nouvelles de la table, affiché quelques secondes.
class TableNews extends StatefulWidget {
  /// Crée le bandeau.
  const TableNews({required this.table, required this.mySeat, super.key});

  /// Dernier instantané.
  final TableStatePayload table;

  /// Mon siège.
  final int? mySeat;

  @override
  State<TableNews> createState() => _TableNewsState();
}

class _TableNewsState extends State<TableNews> {
  String? _text;
  Timer? _timer;

  @override
  void didUpdateWidget(TableNews old) {
    super.didUpdateWidget(old);
    if (widget.table.stateVersion == old.table.stateVersion) return;
    final text = tableNewsText(widget.table, widget.mySeat);
    if (text == null) return;
    _text = text;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _text = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    if (text == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Material(
        color: AppColors.panel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 20, color: AppColors.gold),
              const SizedBox(width: 8),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Demande d'un joueur sans jetons, avec les deux réponses de l'hôte. Elle
/// ne bloque pas la table.
class RebuyBanner extends StatelessWidget {
  /// Crée le bandeau.
  const RebuyBanner({
    required this.ask,
    required this.amount,
    required this.onAnswer,
    super.key,
  });

  /// Joueur.
  final RebuyAsk ask;

  /// Jetons qu'il recevra.
  final int amount;

  /// Réponse de l'hôte.
  final void Function({required bool accept}) onAnswer;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Material(
      color: AppColors.panel,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(Textes.rebuyRequest(ask.pseudo, formatChips(amount))),
            ),
            TextButton(
              onPressed: () => onAnswer(accept: false),
              child: const Text(Textes.refuse),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => onAnswer(accept: true),
              child: const Text(Textes.accept),
            ),
          ],
        ),
      ),
    ),
  );
}
