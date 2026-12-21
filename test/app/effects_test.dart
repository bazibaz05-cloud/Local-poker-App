import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/settings/app_settings.dart';
import 'package:poker_local/app/sound/sound_service.dart';
import 'package:poker_local/features/table/board_view.dart';
import 'package:poker_local/features/table/cards/playing_card.dart';
import 'package:poker_local/features/table/chips/chip_painter.dart';
import 'package:poker_local/features/table/effects/table_animator.dart';
import 'package:poker_local/features/table/effects/table_plan.dart';
import 'package:poker_local/features/table/effects/table_sounds.dart';
import 'package:poker_local/features/table/seat_tile.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';
import 'package:poker_local/platform/device_channel.dart';

import '../network/host_harness.dart';
import 'ui_fixtures.dart';

/// Joue une partie de [players] joueurs avec des actions tirées au hasard
/// et rend les paires d'états consécutifs reçus par le premier joueur.
List<(TableStatePayload, TableStatePayload)> playedPairs({
  int players = 4,
  int hands = 15,
  int seed = 3,
}) {
  final h = playingTable(players, seed: seed);
  final random = Random(seed);
  for (var guard = 0; guard < 3000; guard++) {
    h.untilBetting();
    if (!h.betting || h.host.phase != TablePhase.playing) break;
    if (h.host.game!.handNumber > hands) break;
    final p = h.toAct;
    final o = h.links[p]!.lastRequest!.options;
    final r = random.nextDouble();
    final PlayerAction action;
    if (r < 0.12 && !o.canCheck) {
      action = const PlayerAction.fold();
    } else if (r < 0.2 && o.canAllIn) {
      action = const PlayerAction.allIn();
    } else if (r < 0.4 && o.canRaise) {
      action = PlayerAction.raise(o.minRaiseTo);
    } else if (r < 0.4 && o.canBet) {
      action = PlayerAction.bet(o.minRaiseTo);
    } else {
      action = o.canCheck
          ? const PlayerAction.check()
          : const PlayerAction.call();
    }
    h.act(p, action);
  }
  final states = tableStatesOf(h, testNames.first);
  return [for (var i = 1; i < states.length; i++) (states[i - 1], states[i])];
}

int _sum(Iterable<int> values) => values.fold(0, (a, b) => a + b);

int _amount(Object? v) => v is int ? v : 0;

void main() {
  final chipSet = ChipSet.standard;

  group('plan des effets', () {
    final pairs = playedPairs();

    test('rien à animer sans état précédent ou après un trou de version', () {
      final (a, b) = pairs.first;
      expect(planTable(null, b, chipSet).isEmpty, isTrue);
      final (_, c) = pairs[2];
      expect(planTable(a, c, chipSet).isEmpty, isTrue);
    });

    test('les jetons en vol correspondent aux montants des événements', () {
      var collects = 0;
      var awards = 0;
      var deals = 0;
      var boards = 0;
      for (final (a, b) in pairs) {
        final plan = planTable(a, b, chipSet);
        final events = b.events;
        // Ramassage : mises du tour (moins les mises rendues) vers le pot.
        final collected = _sum([
          for (final e in events)
            if (e.type == TableEventType.collect) _amount(e.data['amount']),
        ]);
        final toPot = _sum([
          for (final f in plan.flights.whereType<ChipFlight>())
            if (f.to is PotSpot) f.amount,
        ]);
        expect(toPot, collected, reason: 'état ${b.stateVersion}');
        if (collected > 0) collects++;
        // Attribution : un trajet par part de chaque pot.
        final awarded = _sum([
          for (final e in events)
            if (e.type == TableEventType.award) _amount(e.data['amount']),
        ]);
        final fromPot = _sum([
          for (final f in plan.flights.whereType<ChipFlight>())
            if (f.from is PotSpot) f.amount,
        ]);
        expect(fromPot, awarded, reason: 'état ${b.stateVersion}');
        if (awarded > 0) awards++;
        // Distribution : deux cartes par siège servi.
        final dealt = [
          for (final e in events)
            if (e.type == TableEventType.deal) ...(e.data['seats']! as List),
        ];
        expect(
          plan.flights.whereType<CardFlight>(),
          hasLength(dealt.length * 2),
        );
        if (dealt.isNotEmpty) deals++;
        // Cartes communes : chaque nouvelle carte se retourne.
        final newCards = b.board.length - a.board.length;
        if (b.handNumber == a.handNumber && newCards > 0) {
          expect(plan.flips.keys.toSet(), {
            for (var i = a.board.length; i < b.board.length; i++) i,
          });
          boards++;
        }
        for (final f in plan.flights) {
          expect(f.startMs, greaterThanOrEqualTo(0));
          expect(f.durationMs, lessThanOrEqualTo(Timing.award));
        }
      }
      expect(collects, greaterThan(3));
      expect(awards, greaterThan(3));
      expect(deals, greaterThan(3));
      expect(boards, greaterThan(3));
    });

    test('blinds : jetons vers la zone de mise, son sur le téléphone du '
        'joueur', () {
      final (a, b) = pairs.firstWhere(
        (p) => p.$2.events.any((e) => e.type == TableEventType.blinds),
      );
      final plan = planTable(a, b, chipSet);
      final blinds = [
        for (final e in b.events)
          if (e.type == TableEventType.blinds) e.seat!,
      ];
      for (final seat in blinds) {
        final chips = plan.flights
            .whereType<ChipFlight>()
            .where((f) => f.to == BetSpot(seat))
            .toList();
        expect(chips, isNotEmpty);
        expect(chips.every((f) => f.hides == HiddenBet(seat)), isTrue);
        expect(chips.every((f) => f.durationMs == Timing.bet), isTrue);
        // 35 ms entre deux jetons d'une même mise.
        for (final (i, f) in chips.indexed) {
          expect(f.startMs, i * Timing.betStagger);
        }
        expect(
          plan.sounds.where(
            (c) =>
                c.sfx == Sfx.chipPlace &&
                c.scope == SoundScope.player &&
                c.seat == seat,
          ),
          hasLength(1),
        );
      }
    });

    test('distribution : deux tours, 90 ms d\'écart, sons de table', () {
      final (a, b) = pairs.firstWhere(
        (p) => p.$2.events.any((e) => e.type == TableEventType.deal),
      );
      final plan = planTable(a, b, chipSet);
      final cards = plan.flights.whereType<CardFlight>().toList();
      final n = cards.length ~/ 2;
      for (final (i, f) in cards.indexed) {
        expect(f.startMs, i * Timing.dealGap);
        expect(f.durationMs, Timing.deal);
        // Les dos apparaissent avec la première carte de chaque siège.
        expect(f.hides, i < n ? isA<HiddenCards>() : isNull);
      }
      final deals = plan.sounds.where((c) => c.sfx == Sfx.cardDeal).toList();
      expect(deals, hasLength(cards.length));
      expect(deals.every((c) => c.scope == SoundScope.table), isTrue);
    });

    test('flop : retournement décalé de 120 ms, après le ramassage', () {
      final (a, b) = pairs.firstWhere(
        (p) =>
            p.$2.board.length == 3 &&
            p.$1.board.isEmpty &&
            p.$1.handNumber == p.$2.handNumber,
      );
      final plan = planTable(a, b, chipSet);
      final collects = b.events.any((e) => e.type == TableEventType.collect);
      final base = collects ? Timing.collect : 0;
      expect(plan.flips, {
        0: base,
        1: base + Timing.flipGap,
        2: base + 2 * Timing.flipGap,
      });
      expect(
        plan.sounds.where((c) => c.sfx == Sfx.cardFlip).map((c) => c.delayMs),
        plan.flips.values,
      );
      expect(
        plan.sounds.where((c) => c.sfx == Sfx.cardFlip),
        everyElement(
          isA<SoundCue>().having((c) => c.scope, 'scope', SoundScope.table),
        ),
      );
      expect(plan.endMs, greaterThanOrEqualTo(base + 2 * Timing.flipGap));
    });

    test('ramassage : toutes les mises vers le pot en 400 ms, son de '
        'table', () {
      final (a, b) = pairs.firstWhere(
        (p) => p.$2.events.any((e) => e.type == TableEventType.collect),
      );
      final plan = planTable(a, b, chipSet);
      final toPot = plan.flights.where((f) => f.to is PotSpot).toList();
      expect(toPot, isNotEmpty);
      expect(toPot.every((f) => f.durationMs == Timing.collect), isTrue);
      expect(toPot.every((f) => f.hides == const HiddenPots()), isTrue);
      expect(
        plan.sounds.where(
          (c) => c.sfx == Sfx.chipsStack && c.scope == SoundScope.table,
        ),
        hasLength(1),
      );
    });

    test('pot gagné : après le ramassage, son pour le gagnant', () {
      final (a, b) = pairs.firstWhere(
        (p) => p.$2.events.any((e) => e.type == TableEventType.award),
      );
      final plan = planTable(a, b, chipSet);
      final wins = plan.flights
          .whereType<ChipFlight>()
          .where((f) => f.from is PotSpot)
          .toList();
      expect(wins, isNotEmpty);
      for (final f in wins) {
        final seat = (f.to as SeatSpot).seat;
        expect(f.hides, HiddenStack(seat));
        expect(f.durationMs, Timing.award);
        expect(
          plan.sounds.any(
            (c) =>
                c.sfx == Sfx.potWin && c.seat == seat && c.delayMs == f.startMs,
          ),
          isTrue,
        );
      }
    });

    test('jetons d\'une mise : au plus 5, du plus gros au plus petit', () {
      final chips = chipsFor(1275, chipSet);
      expect(chips, hasLength(5));
      for (var i = 1; i < chips.length; i++) {
        expect(chips[i].value, lessThanOrEqualTo(chips[i - 1].value));
      }
      expect(chipsFor(0, chipSet), isEmpty);
    });
  });

  group('image d\'animation', () {
    const plan = TablePlan(
      flights: [
        ChipFlight(
          from: SeatSpot(1),
          to: BetSpot(1),
          startMs: 0,
          durationMs: 350,
          amount: 20,
          hides: HiddenBet(1),
        ),
        ChipFlight(
          from: SeatSpot(1),
          to: BetSpot(1),
          startMs: 35,
          durationMs: 350,
          amount: 20,
          hides: HiddenBet(1),
        ),
      ],
      flips: {3: 100},
    );
    final previous = tableStatesOf(playingTable(2), testNames.first).last;
    TableFrame at(int ms) =>
        TableFrame(previous: previous, plan: plan, elapsedMs: ms);

    test('la mise garde sa valeur tant que le dernier jeton vole', () {
      expect(at(0).holds(const HiddenBet(1)), isTrue);
      expect(at(370).holds(const HiddenBet(1)), isTrue);
      expect(at(385).holds(const HiddenBet(1)), isFalse);
      expect(at(0).holds(const HiddenBet(2)), isFalse);
    });

    test('objets en vol et retournements', () {
      expect(at(10).active, hasLength(1));
      expect(at(100).active, hasLength(2));
      expect(at(100).active.first.$2, closeTo(100 / 350, 1e-9));
      expect(at(50).flips[3], lessThan(0));
      expect(at(275).flips[3], closeTo(0.5, 1e-9));
      expect(at(450).flips, isEmpty);
    });
  });

  group('sons', () {
    const settings = AppSettings();

    test('répartition D8 : sons de joueur chez lui, sons de table chez '
        'l\'hôte', () {
      const mine = SoundCue(Sfx.fold, SoundScope.player, seat: 2);
      const table = SoundCue(Sfx.cardDeal, SoundScope.table);
      double? volume(
        SoundCue cue, {
        int? mySeat,
        bool isHost = false,
        bool demo = false,
        AppSettings s = settings,
        RingerMode ringer = RingerMode.normal,
        Set<int> botSeats = const {},
      }) => cueVolume(
        cue,
        settings: s,
        ringer: ringer,
        mySeat: mySeat,
        isHost: isHost,
        demo: demo,
        botSeats: botSeats,
      );
      expect(volume(mine, mySeat: 2), 0.8);
      expect(volume(mine, mySeat: 3), isNull);
      expect(volume(mine, isHost: true), isNull);
      expect(volume(table, mySeat: 2), isNull);
      expect(volume(table, isHost: true), 0.8);
      // « Tous les sons sur ce téléphone », et la démonstration.
      const all = AppSettings(allSoundsHere: true);
      expect(volume(mine, mySeat: 3, s: all), 0.8);
      expect(volume(table, s: all), 0.8);
      expect(volume(mine, mySeat: 5, demo: true), 0.8);
      // Bots du mode développeur : leurs sons sortent chez l'hôte qui les
      // joue, et nulle part ailleurs.
      expect(volume(mine, isHost: true, botSeats: {2, 4}), 0.8);
      expect(volume(mine, isHost: true, botSeats: {4}), isNull);
      expect(volume(mine, mySeat: 3), isNull);
      // Son coupé, volume nul, mode silencieux ou vibreur.
      expect(
        volume(mine, mySeat: 2, s: const AppSettings(soundOn: false)),
        isNull,
      );
      expect(volume(mine, mySeat: 2, s: const AppSettings(volume: 0)), isNull);
      expect(volume(mine, mySeat: 2, ringer: RingerMode.silent), isNull);
      expect(volume(mine, mySeat: 2, ringer: RingerMode.vibrate), isNull);
    });

    test('variantes de jetons et variation de volume', () {
      final player = SilentSoundPlayer();
      final service = SoundService(player, random: Random(4));
      for (var i = 0; i < 60; i++) {
        service.play(Sfx.chipPlace, volume: 0.5);
      }
      final files = player.played.map((p) => p.$1).toSet();
      expect(files, Sfx.chipPlace.files.toSet());
      for (final (_, v) in player.played) {
        expect(v, inInclusiveRange(0.5 * 0.92, 0.5 * 1.08));
      }
      player.played.clear();
      service
        ..play(Sfx.potWin, volume: 0.7)
        ..play(Sfx.fold, volume: 0);
      expect(player.played, [('pot_win', 0.7)]);
    });

    test('tous les fichiers attendus sont fournis', () {
      for (final sfx in Sfx.values) {
        for (final file in sfx.files) {
          expect(
            File('assets/${Sfx.assetOf(file)}').existsSync(),
            isTrue,
            reason: file,
          );
        }
      }
    });
  });

  group('table animée', () {
    late HostHarness h;
    late String actor;
    late String waiter;

    setUp(() {
      h = playingTable(2);
      actor = h.toAct;
      waiter = h.other;
    });

    Widget table(
      TableUi ui, {
      bool reduced = false,
      List<SoundCue>? sounds,
      bool haptics = false,
    }) => TestShell(
      child: Scaffold(
        body: AnimatedPokerTable(
          ui: ui,
          reducedMotion: reduced,
          haptics: haptics,
          onSound: sounds?.add,
        ),
      ),
    );

    Finder chips(int amount) => find.byWidgetPredicate(
      (w) => w is ChipStackView && w.amount == amount && w.showLabel,
    );

    testWidgets('une mise vole vers sa zone, puis s\'affiche', (tester) async {
      usePhoneSize(tester);
      final before = uiOf(h, actor);
      final bet = before.me!.bet;
      h.act(actor, const PlayerAction.call());
      final after = uiOf(h, actor);
      expect(after.me!.bet, greaterThan(bet));
      final sounds = <SoundCue>[];
      await tester.pumpWidget(table(before, sounds: sounds));
      await tester.pumpWidget(table(after, sounds: sounds));
      await tester.pump(const Duration(milliseconds: 100));
      // Pendant le vol : la mise d'avant.
      expect(chips(bet), findsOneWidget);
      expect(chips(after.me!.bet), findsWidgets);
      // Le minuteur tourne toujours : on avance le temps au lieu d'attendre
      // la fin de toutes les animations.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(chips(bet), findsNothing);
      expect(chips(after.me!.bet), findsWidgets);
      expect(
        sounds.map((c) => (c.sfx, c.seat)),
        contains((Sfx.chipPlace, after.mySeat)),
      );
    });

    testWidgets('animations réduites : pas de vol, mais les sons', (
      tester,
    ) async {
      usePhoneSize(tester);
      final before = uiOf(h, actor);
      final bet = before.me!.bet;
      h.act(actor, const PlayerAction.call());
      final after = uiOf(h, actor);
      final sounds = <SoundCue>[];
      await tester.pumpWidget(table(before, reduced: true, sounds: sounds));
      await tester.pumpWidget(table(after, reduced: true, sounds: sounds));
      await tester.pump(const Duration(milliseconds: 50));
      expect(chips(bet), findsNothing);
      expect(chips(after.me!.bet), findsWidgets);
      expect(sounds.map((c) => c.sfx), contains(Sfx.chipPlace));
    });

    testWidgets('vibration quand c\'est mon tour', (tester) async {
      usePhoneSize(tester);
      final calls = <String?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments as String?);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final before = uiOf(h, waiter);
      expect(before.currentRequest, isNull);
      h.act(actor, const PlayerAction.call());
      final after = uiOf(h, waiter);
      expect(after.currentRequest, isNotNull);
      await tester.pumpWidget(table(before, haptics: true));
      await tester.pumpWidget(table(after, haptics: true));
      expect(calls, contains('HapticFeedbackType.mediumImpact'));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('bip des 5 dernières secondes de mon minuteur', (tester) async {
      usePhoneSize(tester);
      final timeout = h.host.config.actionTimeout;
      h.advance(timeout - const Duration(milliseconds: 4500));
      final ui = uiOf(h, actor);
      final sounds = <SoundCue>[];
      await tester.pumpWidget(table(ui, sounds: sounds));
      expect(sounds.map((c) => (c.sfx, c.seat)), [(Sfx.timerAlert, ui.mySeat)]);
      // Pas de bip pour le minuteur d'un autre joueur.
      final other = <SoundCue>[];
      await tester.pumpWidget(table(uiOf(h, waiter), sounds: other));
      await tester.pump(const Duration(seconds: 2));
      expect(other, isEmpty);
    });
  });

  group('widgets', () {
    testWidgets('carte retournée : dos, rotation, puis face', (tester) async {
      Future<void> show(double? progress) => tester.pumpWidget(
        TestShell(
          child: Center(
            child: FlipCard(
              progress: progress,
              width: 40,
              face: PlayingCardView(card: Card.parse('As'), width: 40),
            ),
          ),
        ),
      );
      PlayingCardView view() =>
          tester.widget<PlayingCardView>(find.byType(PlayingCardView));
      await show(-0.2);
      expect(view().card, isNull);
      await show(0.3);
      expect(view().card, isNull);
      expect(find.byType(Transform), findsWidgets);
      await show(0.7);
      expect(view().card, Card.parse('As'));
      await show(null);
      expect(view().card, Card.parse('As'));
    });

    testWidgets('halo de tapis : pulsé, ou bordure fixe', (tester) async {
      const avatar = SizedBox(width: 40, height: 40);
      await tester.pumpWidget(
        const TestShell(
          child: Center(child: AllInHalo(child: avatar)),
        ),
      );
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(
        const TestShell(
          child: Center(child: AllInHalo(reduced: true, child: avatar)),
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('annonce de niveau', (tester) async {
      const level = LevelInfo(
        index: 2,
        blinds: BlindLevel(50, 100),
        next: null,
        pendingIndex: 2,
        endsAt: null,
        remainingMs: null,
      );
      await tester.pumpWidget(
        const TestShell(
          child: Center(child: LevelUpToast(level: level)),
        ),
      );
      expect(find.text('Niveau 3 : blinds 50/100'), findsOneWidget);
    });
  });
}
