// Mode simulation en ligne de commande : un hôte, son serveur WebSocket sur
// 127.0.0.1 et N bots qui jouent avec le vrai protocole et le vrai
// chiffrement, en vérifiant les invariants.
//
//   dart run tool/simulate.dart --bots 6 --hands 500 --seed 42 --chaos
//
// Options : --bots N (2 à 8), --hands N, --seed N (ou --seeds 1,2,3),
// --chaos, --scale F (minuteurs du jeu, 0.01 par défaut), --unit N (plus
// petit jeton), --verbose.
import 'dart:io';

import 'package:poker_local/network/network.dart';

Future<void> main(List<String> args) async {
  final options = _parse(args);
  if (options == null) {
    stderr.writeln(
      'Usage : dart run tool/simulate.dart [--bots 6] [--hands 500] '
      '[--seed 42 | --seeds 1,2,3] [--chaos] [--scale 0.01] [--unit 1] '
      '[--verbose]',
    );
    exitCode = 64;
    return;
  }
  var failed = false;
  for (final o in options) {
    final report = await SimulationRunner.run(o, log: stdout.writeln);
    stdout
      ..writeln(report.format())
      ..writeln();
    failed |= !report.ok;
  }
  exitCode = failed ? 1 : 0;
}

List<SimulationOptions>? _parse(List<String> args) {
  var bots = 6;
  var hands = 500;
  var seeds = [42];
  var chaos = false;
  var verbose = false;
  var scale = 0.01;
  var unit = 1;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    String next() => i + 1 < args.length ? args[++i] : '';
    switch (arg) {
      case '--bots':
        bots = int.tryParse(next()) ?? -1;
      case '--hands':
        hands = int.tryParse(next()) ?? -1;
      case '--seed':
        seeds = [int.tryParse(next()) ?? 0];
      case '--seeds':
        seeds = [for (final s in next().split(',')) int.tryParse(s) ?? 0];
      case '--chaos':
        chaos = true;
      case '--verbose':
        verbose = true;
      case '--scale':
        scale = double.tryParse(next()) ?? -1;
      case '--unit':
        unit = int.tryParse(next()) ?? -1;
      default:
        return null;
    }
  }
  if (bots < 2 || bots > 8 || hands < 1 || scale <= 0 || unit < 1) return null;
  return [
    for (final seed in seeds)
      SimulationOptions(
        bots: bots,
        hands: hands,
        seed: seed,
        chaos: chaos,
        timeScale: scale,
        chipUnit: unit,
        verbose: verbose,
      ),
  ];
}
