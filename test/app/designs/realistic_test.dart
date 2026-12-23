import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/features/table/designs/design_model.dart';
import 'package:poker_local/features/table/designs/realistic/director.dart';
import 'package:poker_local/features/table/designs/realistic/pixel_props.dart';
import 'package:poker_local/features/table/designs/realistic/room_sound.dart';
import 'package:poker_local/features/table/designs/realistic/saloon_stats.dart';
import 'package:poker_local/features/table/designs/realistic/scene_state.dart';
import 'package:poker_local/features/table/designs/realistic/stats_board.dart';
import 'package:poker_local/features/table/designs/seat_says.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../../network/host_harness.dart';
import '../ui_fixtures.dart';
import 'fonts.dart';

class _NoActions implements DesignActions {
  const _NoActions();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

DesignModel _model(TableUi ui, {bool calm = false}) => DesignModel(
  ui: ui,
  choices: const DesignChoices(),
  says: const SeatSays(),
  actions: const _NoActions(),
  commands: TableCommands.none,
  clock: ValueNotifier(const DesignClock()),
  reducedMotion: calm,
);

Props _props(TableUi ui) => Props(
  back: backColors.first,
  fourColors: false,
  denominations: [for (final c in ui.config.chipSet.denominations) c.value],
);

/// États successifs vus par [who], un par version de la table.
List<TableUi> _story(HostHarness h, String who) {
  final all = h.links[who]!.sent;
  final result = <TableUi>[];
  for (var i = 0; i < all.length; i++) {
    if (all[i].type != MessageType.tableState) continue;
    // Les messages privés qui suivent font partie du même instant.
    var end = i + 1;
    while (end < all.length && all[end].type != MessageType.tableState) {
      end++;
    }
    final ui = uiOf(h, who, messages: end);
    result.add(
      TableUi(
        table: ui.table,
        config: ui.config,
        // Neuf secondes entre deux mains.
        remainingMs: (_) => 9000,
        myId: ui.myId,
        mySeat: ui.mySeat,
        myCards: ui.myCards,
        request: ui.request,
        showdown: ui.showdown,
        handResult: ui.handResult,
        gameOver: ui.gameOver,
        signals: ui.signals,
      ),
    );
  }
  return result;
}

int _chips(SceneState s) =>
    s.pot + s.poses.fold(0, (n, p) => n + p.stack + p.bet);

/// La scène montre exactement l'état [ui].
void _expectTruth(SceneDirector d, TableUi ui, String reason) {
  final s = d.state;
  for (final (i, seat) in d.order.indexed) {
    final truth = ui.seat(seat)!;
    expect(s.poses[i].stack, truth.stack, reason: '$reason, tapis $seat');
    expect(s.poses[i].bet, truth.bet, reason: '$reason, mise $seat');
    expect(
      s.poses[i].gone,
      truth.status == SeatStatus.eliminated,
      reason: '$reason, chaise $seat',
    );
  }
  expect([for (final c in s.board) c.card], ui.table.board, reason: reason);
}

void main() {
  group('Mise en scène', () {
    late HostHarness h;
    late List<TableUi> story;

    setUpAll(() {
      h = playingTable(4, config: TableConfig(startingStack: 600));
      playGame(h);
      expect(h.host.game!.isOver, isTrue);
      story = _story(h, 'Alice');
    });

    test('arrive toujours à l’état réel, sans perdre un jeton', () {
      final d = SceneDirector(_model(story.first), _props(story.first));
      final total = _chips(d.state);
      var now = 0.0;
      for (final (i, ui) in story.indexed.skip(1)) {
        d.update(_model(ui), now);
        for (var k = 0; k < 900 && (k == 0 || d.busy); k++) {
          now += 0.033;
          d.advance(now, 0.033, const DesignClock());
          // Un jeton en vol a quitté son tas sans être encore arrivé.
          expect(_chips(d.state), lessThanOrEqualTo(total), reason: 'état $i');
        }
        expect(d.busy, isFalse, reason: 'état $i');
        _expectTruth(d, ui, 'état $i');
        expect(_chips(d.state), total, reason: 'état $i');
      }
    });

    test('rattrape des états qui arrivent trop vite', () {
      final d = SceneDirector(_model(story.first), _props(story.first));
      var now = 0.0;
      for (final ui in story.skip(1)) {
        now += 0.05;
        d
          ..update(_model(ui), now)
          ..advance(now, 0.05, const DesignClock());
      }
      for (var k = 0; k < 900 && d.busy; k++) {
        now += 0.033;
        d.advance(now, 0.033, const DesignClock());
      }
      _expectTruth(d, story.last, 'fin');
    });

    test('un trou de version affiche l’état tel quel', () {
      final d = SceneDirector(_model(story.first), _props(story.first));
      final later = story[story.length ~/ 2];
      d.update(_model(later), 1);
      expect(d.busy, isFalse);
      _expectTruth(d, later, 'saut');
    });

    test('sans animations, tout se pose d’un coup', () {
      final d = SceneDirector(
        _model(story.first, calm: true),
        _props(story.first),
      );
      for (final (i, ui) in story.indexed.skip(1)) {
        d
          ..update(_model(ui, calm: true), i.toDouble())
          ..advance(i + 0.5, 0.2, const DesignClock());
        expect(d.state.abduction, isNull);
        _expectTruth(d, ui, 'état $i');
      }
    });

    test('chaque éliminé est emporté avant la main suivante', () {
      final d = SceneDirector(_model(story.first), _props(story.first));
      final taken = <int>[];
      d.onAbduction = (place, creature, seconds) {
        taken.add(place);
        expect(creature, d.creatureOf(place));
        expect(seconds, inInclusiveRange(2.6, 7.4));
      };
      var now = 0.0;
      for (final ui in story.skip(1)) {
        d.update(_model(ui), now);
        for (var k = 0; k < 900 && (k == 0 || d.busy); k++) {
          now += 0.05;
          d.advance(now, 0.05, const DesignClock());
        }
      }
      expect(taken, hasLength(3));
      expect(taken.toSet(), hasLength(3));
    });
  });

  test('tout le monde tient dans la salle', () {
    for (final (w, h) in [(217, 372), (217, 260), (420, 217), (500, 217)]) {
      for (var n = 1; n <= 7; n++) {
        final plan = RoomPlan(w, h, n);
        expect(plan.chairs, hasLength(n + 1));
        for (final c in plan.chairs) {
          for (final spot in [c.cards, c.stack, c.bet]) {
            expect(spot.x, inInclusiveRange(0, w), reason: '$w × $h, $n');
            expect(spot.y, inInclusiveRange(0, h), reason: '$w × $h, $n');
          }
        }
      }
    }
  });

  group('Statistiques', () {
    setUpAll(loadAppFonts);

    test('suivent une partie entière', () {
      final h = playingTable(4, config: TableConfig(startingStack: 600));
      playGame(h);
      final story = _story(h, 'Alice');
      final stats = SaloonStats();
      var net = 0;
      var hands = 0;
      stats.addListener(() {
        // La partie est rangée dans la même mise à jour que sa dernière main.
        net = stats.all[Tally.net];
        hands = stats.all[Tally.hands];
      });
      for (var i = 1; i < story.length; i++) {
        stats.update(story[i - 1], story[i]);
      }
      expect(stats.finished, 1);
      expect(stats.games.single.players, 4);
      expect(stats.games.single.hands, hands);
      expect(net, story.last.me!.stack - 600);
      expect(stats.balance, [0, net]);
      final won = story.last.me!.stack > 0;
      expect(stats.wins, won ? 1 : 0);
      expect(stats.games.single.place, won ? 1 : greaterThan(1));
      final all = stats.all;
      expect(all[Tally.won], lessThanOrEqualTo(all[Tally.hands]));
      expect(all[Tally.showdownsWon], lessThanOrEqualTo(all[Tally.showdowns]));
      final read = SaloonStats(stats.toJson());
      expect(read.toJson(), stats.toJson());
    });

    testWidgets('changer de face annule l’effacement et le point choisi', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(600, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = playingTable(4, config: TableConfig(startingStack: 600));
      playGame(h);
      final story = _story(h, 'Alice');
      // Deux parties, pour que les deux courbes existent.
      final stats = SaloonStats();
      for (var i = 1; i < story.length; i++) {
        stats.update(story[i - 1], story[i]);
      }
      expect(stats.current.history.length, greaterThan(1));
      var cleared = false;
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showStatsBoard(
                context,
                stats: stats,
                model: _model(story.last),
                onClear: () => cleared = true,
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.tapAt(
        tester.getRect(find.byType(ChalkCurve)).topLeft + const Offset(4, 60),
      );
      await tester.pump();
      expect(find.textContaining('Départ :'), findsOneWidget);

      await tester.tap(find.text('Toutes mes parties'));
      await tester.pump();
      expect(find.byType(ChalkCurve), findsOneWidget);
      expect(find.textContaining('Départ :'), findsNothing);

      await tester.tap(find.text('Effacer mes chiffres'));
      await tester.pump();
      expect(find.text('Appuyez encore pour tout effacer'), findsOneWidget);
      await tester.tap(find.text('Partie en cours'));
      await tester.pump();
      await tester.tap(find.text('Toutes mes parties'));
      await tester.pump();
      await tester.tap(find.text('Effacer mes chiffres'));
      expect(cleared, isFalse);
    });

    test('un enregistrement abîmé ne casse rien', () {
      final stats = SaloonStats(const {
        'current': {
          'hands': 'x',
          'best': ['ZZ', 1, 2, 3, 4],
          'history': 3,
        },
        'past': 4,
        'balance': <Object?>[],
        'games': [
          3,
          {'place': -2},
        ],
        'takenBy': {'rex': 2, 'autre': 1},
      });
      expect(stats.current[Tally.hands], 0);
      expect(stats.balance, [0]);
      expect(stats.games.single.place, 0);
      expect(stats.takenBy, {Creature.rex: 2});
      stats.clear();
      expect(stats.takenBy, isEmpty);
    });
  });

  test('un bruit répété s’efface, puis revient', () {
    final damper = SoundDamper();
    expect(damper.volumeOf(RoomSound.cat, 0), 1);
    var v = 1.0;
    for (var i = 1; i < 25; i++) {
      v = damper.volumeOf(RoomSound.cat, i * 0.1);
    }
    expect(v, 0);
    expect(damper.volumeOf(RoomSound.cat, 20), 1);
  });
}
