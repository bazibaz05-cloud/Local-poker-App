import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../client/client_timings.dart';
import '../client/poker_client.dart';
import '../crypto/key_exchange.dart';
import '../protocol/ids.dart';
import '../protocol/join_info.dart';
import '../protocol/session_payloads.dart';
import '../server/host_timings.dart';
import '../server/poker_server.dart';
import '../server/table_host.dart';
import '../util/clock.dart';
import 'bot_client.dart';
import 'bot_strategy.dart';
import 'invariants.dart';

/// Réglages d'une simulation.
final class SimulationOptions {
  /// Crée les réglages.
  const SimulationOptions({
    this.bots = 6,
    this.hands = 500,
    this.seed = 42,
    this.chaos = false,
    this.timeScale = 0.01,
    this.networkScale = 0.1,
    this.startingStack = 1500,
    this.chipUnit = 1,
    this.levelDuration = const Duration(minutes: 2),
    this.maxDuration = const Duration(minutes: 15),
    this.stallTimeout = const Duration(seconds: 15),
    this.verbose = false,
  });

  /// Nombre de bots (2 à 8).
  final int bots;

  /// Nombre de mains à jouer (sur plusieurs parties si besoin).
  final int hands;

  /// Graine des tirages (placement, cartes, bots).
  final int seed;

  /// Active le mode chaos (bots et hôte).
  final bool chaos;

  /// Facteur appliqué aux minuteurs du jeu (0,01 : 30 s → 300 ms).
  final double timeScale;

  /// Facteur appliqué aux délais réseau (battement de cœur, silence).
  final double networkScale;

  /// Tapis de départ.
  final int startingStack;

  /// Plus petite valeur de jeton (unité des montants).
  final int chipUnit;

  /// Durée d'un niveau de blinds (avant mise à l'échelle).
  final Duration levelDuration;

  /// Durée réelle maximale de la simulation.
  final Duration maxDuration;

  /// Durée réelle sans progrès au-delà de laquelle la partie est bloquée.
  final Duration stallTimeout;

  /// Affiche le journal de l'hôte.
  final bool verbose;
}

/// Rapport d'une simulation.
final class SimulationReport {
  /// Crée le rapport.
  const SimulationReport({
    required this.options,
    required this.ledger,
    required this.duration,
    required this.reconnections,
    required this.strategies,
  });

  /// Réglages utilisés.
  final SimulationOptions options;

  /// Statistiques et violations.
  final SimulationLedger ledger;

  /// Durée réelle.
  final Duration duration;

  /// Reconnexions réussies (tous bots confondus).
  final int reconnections;

  /// Stratégie de chaque bot.
  final List<String> strategies;

  /// Vrai si aucun invariant n'a été violé.
  bool get ok => ledger.violations.isEmpty;

  /// Rapport lisible, en français.
  String format() {
    final l = ledger;
    final seconds = (duration.inMilliseconds / 1000).toStringAsFixed(1);
    String counts(Map<String, int> m) => m.isEmpty
        ? 'aucune'
        : (m.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
              .map((e) => '${e.key} ${e.value}')
              .join(', ');
    return [
      'Simulation : ${options.bots} bots (${strategies.join(', ')}), '
          'graine ${options.seed}, chaos ${options.chaos ? 'activé' : 'désactivé'}',
      'Mains : ${l.hands} en ${l.games} partie(s) terminée(s), $seconds s',
      'Abattages : ${l.showdowns} · mains avec pot secondaire : '
          '${l.sidePotHands} · pots partagés : ${l.splitPots}',
      'Dépassements de temps : ${l.timeouts} · banques de temps : '
          '${l.timeBanks} · absents : ${l.absents} · pauses : ${l.pauses} · '
          'niveaux : ${l.levelUps}',
      'Reconnexions : $reconnections · instantanés sans animation : '
          '${l.snaps}',
      'Chaos : ${counts(l.chaos)}',
      'Erreurs attendues : ${counts(l.expectedErrors)}',
      'Messages audités (fuites de cartes) : ${l.audited}',
      if (ok)
        'Invariants : tous respectés.'
      else ...[
        'Invariants : ${l.violations.length} violation(s) :',
        for (final v in l.violations) '  - $v',
      ],
    ].join('\n');
  }
}

/// Lance l'hôte, son serveur WebSocket sur 127.0.0.1 et N bots, puis joue
/// jusqu'au nombre de mains demandé en vérifiant les invariants.
abstract final class SimulationRunner {
  /// Joue la simulation décrite par [options].
  static Future<SimulationReport> run(
    SimulationOptions options, {
    void Function(String line)? log,
  }) async {
    if (options.bots < 2 || options.bots > 8) {
      throw ArgumentError('Il faut de 2 à 8 bots.');
    }
    final stopwatch = Stopwatch()..start();
    final random = Random(options.seed);
    final ledger = SimulationLedger();
    final auditor = HostAuditor(ledger);
    final clock = SystemClock();
    final timings = HostTimings.scaled(
      options.timeScale,
      networkFactor: options.networkScale,
    );
    final config = TableConfig(
      startingStack: options.startingStack,
      levelDuration: options.levelDuration,
      chipSet: options.chipUnit == 1
          ? null
          : _chipSetWithUnit(options.chipUnit),
    );
    final host = TableHost(
      tableId: generateTableId(random),
      config: config,
      clock: clock,
      timings: timings,
      random: Random(options.seed + 1),
      onOutgoing: auditor.onOutgoing,
      onBroadcast: auditor.onBroadcast,
      onLog: options.verbose ? (m) => log?.call('[hôte] $m') : null,
    );
    auditor.host = host;
    final identity = await X25519KeyPair.generate();
    final server = PokerServer(host: host, identity: identity, clock: clock);
    final port = await server.start(
      address: InternetAddress.loopbackIPv4,
      port: 0,
      fallback: const [],
    );
    final info = JoinInfo(
      ip: '127.0.0.1',
      port: port,
      tableId: host.tableId,
      hostPublicKey: identity.publicKey,
    );

    final factories = BotStrategy.all.values.toList();
    final bots = [
      for (var i = 0; i < options.bots; i++)
        BotClient(
          name: 'Bot${i + 1}',
          strategy: factories[i % factories.length](),
          random: Random(options.seed * 1000 + i),
          ledger: ledger,
          clock: clock,
          timings: ClientTimings.scaled(options.networkScale),
          actionTimeout: timings.scale(config.actionTimeout),
          chaos: options.chaos ? const ChaosSettings() : ChaosSettings.none,
          thinkTime: timings.scale(const Duration(milliseconds: 500)),
          freezeDuration: timings.heartbeatTimeout * 1.5,
        ),
    ];

    final done = Completer<void>();
    void finish([String? violation]) {
      if (violation != null) ledger.violation(violation);
      if (!done.isCompleted) done.complete();
    }

    final tasks = <ScheduledTask>[];
    StreamSubscription<void>? changes;
    try {
      await Future.wait([
        for (final b in bots) b.join(HostTarget.fromJoinInfo(info)),
      ]).timeout(const Duration(seconds: 20));

      // Fin de partie : on relance tant que le compte n'y est pas.
      var restarting = false;
      changes = host.changes.listen((_) {
        if (ledger.hands >= options.hands) {
          finish();
          return;
        }
        if (host.phase == TablePhase.over && !restarting) {
          restarting = true;
          tasks.add(
            clock.schedule(timings.betweenHands, () {
              restarting = false;
              if (!done.isCompleted) host.startGame();
            }),
          );
        }
      });

      // Partie bloquée ?
      var lastVersion = -1;
      var lastProgress = clock.nowMs();
      tasks.add(
        clock.every(const Duration(milliseconds: 250), () {
          if (host.stateVersion != lastVersion || host.isPaused) {
            lastVersion = host.stateVersion;
            lastProgress = clock.nowMs();
          } else if (clock.nowMs() - lastProgress >
              options.stallTimeout.inMilliseconds) {
            finish(
              'Partie bloquée : aucun changement depuis '
              '${options.stallTimeout.inSeconds} s (main '
              '${host.game?.handNumber}).',
            );
          }
        }),
      );

      // Chaos de l'hôte : pauses et reprises.
      if (options.chaos) {
        final hostRandom = Random(options.seed + 7);
        tasks.add(
          clock.every(timings.betweenHands * 5, () {
            if (hostRandom.nextDouble() < 0.04 && host.pause()) {
              tasks.add(
                clock.schedule(
                  timings.scale(const Duration(seconds: 5)) *
                      (0.5 + hostRandom.nextDouble()),
                  host.resume,
                ),
              );
            }
          }),
        );
      }

      tasks.add(
        clock.schedule(
          options.maxDuration,
          () => finish('Durée maximale dépassée.'),
        ),
      );
      host.startGame();
      await done.future;
    } on TimeoutException {
      ledger.violation('Les bots n\'ont pas pu rejoindre la table.');
    } finally {
      for (final t in tasks) {
        t.cancel();
      }
      await changes?.cancel();
      host.close();
      await Future.wait([for (final b in bots) b.stop()]);
      await server.stop();
    }
    return SimulationReport(
      options: options,
      ledger: ledger,
      duration: stopwatch.elapsed,
      reconnections: bots.fold(0, (sum, b) => sum + b.client.reconnections),
      strategies: [for (final b in bots) b.strategy.name],
    );
  }

  static ChipSet _chipSetWithUnit(int unit) => ChipSet([
    ChipDenomination(value: unit, color: 0xFFF5F5F5, nameFr: 'blanc'),
    ChipDenomination(value: unit * 5, color: 0xFFD32F2F, nameFr: 'rouge'),
    ChipDenomination(value: unit * 25, color: 0xFF2E7D32, nameFr: 'vert'),
    ChipDenomination(value: unit * 100, color: 0xFF212121, nameFr: 'noir'),
  ]);
}
