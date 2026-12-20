import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/table/action_bar.dart';
import 'package:poker_local/features/table/game_over_view.dart';
import 'package:poker_local/features/table/my_hand.dart';
import 'package:poker_local/features/table/poker_table.dart';
import 'package:poker_local/features/table/seat_tile.dart';
import 'package:poker_local/network/network.dart';

import 'ui_fixtures.dart';

void main() {
  group('Table', () {
    for (var n = 2; n <= 8; n++) {
      testWidgets('$n joueurs tiennent sur un téléphone', (tester) async {
        usePhoneSize(tester);
        final h = playingTable(n);
        final ui = uiOf(h, 'Alice');
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: SizedBox(
                width: 390,
                height: 560,
                child: PokerTable(ui: ui),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(SeatTile), findsNWidgets(n));
        for (final name in testNames.take(n)) {
          expect(find.text(name), findsOneWidget);
        }
        // Les sièges ne se chevauchent pas.
        final rects = [
          for (final e in find.byType(SeatTile).evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ];
        for (var i = 0; i < rects.length; i++) {
          for (var j = i + 1; j < rects.length; j++) {
            final overlap = rects[i].intersect(rects[j]);
            final area = overlap.width <= 0 || overlap.height <= 0
                ? 0.0
                : overlap.width * overlap.height;
            expect(
              area,
              lessThan(rects[i].width * rects[i].height * 0.15),
              reason: 'sièges $i et $j se chevauchent',
            );
          }
        }
      });
    }

    testWidgets('badges et anneau du joueur qui doit parler', (tester) async {
      usePhoneSize(tester);
      final h = playingTable(3);
      final ui = uiOf(h, 'Alice');
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SizedBox(width: 390, height: 560, child: PokerTable(ui: ui)),
          ),
        ),
      );
      expect(find.text(Textes.dealer), findsOneWidget);
      expect(find.text(Textes.smallBlindBadge), findsOneWidget);
      expect(find.text(Textes.bigBlindBadge), findsOneWidget);
      final tiles = tester.widgetList<SeatTile>(find.byType(SeatTile));
      expect(tiles.where((t) => t.timer != null), hasLength(1));
      expect(
        tiles.singleWhere((t) => t.timer != null).seat.seat,
        h.seatOf(h.toAct),
      );
    });
  });

  group('Barre d’action', () {
    Future<List<PlayerAction>> pumpBar(
      WidgetTester tester,
      ActionRequestPayload request,
    ) async {
      usePhoneSize(tester);
      final sent = <PlayerAction>[];
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ActionBar(
                request: request,
                bigBlind: 20,
                haptics: false,
                onAction: sent.add,
              ),
            ),
          ),
        ),
      );
      return sent;
    }

    testWidgets('suivre, se coucher, relancer avec raccourci', (tester) async {
      final h = playingTable(3);
      final request = h.links[h.toAct]!.lastRequest!;
      final sent = await pumpBar(tester, request);
      expect(find.text(Textes.fold), findsOneWidget);
      expect(find.text(Textes.call('20')), findsOneWidget);
      await tester.tap(find.text(Textes.call('20')));
      expect(sent.single.kind, ActionKind.call);

      await tester.tap(find.text(Textes.raise));
      await tester.pump();
      expect(find.byType(Slider), findsOneWidget);
      await tester.tap(find.text(Textes.pot));
      await tester.pump();
      // 3 joueurs, 10/20, au bouton : 20 + (30 + 20) = 70.
      expect(find.text(Textes.raiseTo('70')), findsOneWidget);
      await tester.tap(find.byTooltip('Plus'));
      await tester.pump();
      expect(find.text(Textes.raiseTo('90')), findsOneWidget);
      await tester.tap(find.text(Textes.raiseTo('90')));
      expect(sent.last.kind, ActionKind.raise);
      expect(sent.last.amount, 90);

      await tester.tap(find.text(Textes.allInShort));
      await tester.pump();
      await tester.tap(find.text(Textes.allIn('2\u202F000')));
      expect(sent.last.kind, ActionKind.allIn);

      await tester.tap(find.text(Textes.fold));
      expect(sent.last.kind, ActionKind.fold);
    });

    testWidgets('parole quand rien n’est à suivre', (tester) async {
      final h = playingTable(2);
      // Tête-à-tête : le bouton (petite blind) complète, la grosse blind
      // peut parler.
      h.act(h.toAct, const PlayerAction.call());
      final request = h.links[h.toAct]!.lastRequest!;
      final sent = await pumpBar(tester, request);
      expect(find.text(Textes.check), findsOneWidget);
      await tester.tap(find.text(Textes.check));
      expect(sent.single.kind, ActionKind.check);
    });
  });

  group('Mes cartes', () {
    testWidgets('cachées, visibles pendant un appui long', (tester) async {
      usePhoneSize(tester);
      final cards = [Card.parse('As'), Card.parse('Kh')];
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Center(
              child: MyHand(cards: cards, board: const [], haptics: false),
            ),
          ),
        ),
      );
      expect(find.text(Textes.holdToSee), findsOneWidget);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(MyHand)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(Textes.holdToSee), findsNothing);
      expect(find.text(bestHandLabel(cards, const [])!), findsOneWidget);
      await gesture.up();
      await tester.pump();
      expect(find.text(Textes.holdToSee), findsOneWidget);
    });
  });

  group('Fin de partie', () {
    testWidgets('classement et boutons de l’hôte', (tester) async {
      usePhoneSize(tester);
      var newGame = 0;
      var quit = 0;
      const result = GameOverPayload(
        gameNumber: 1,
        standings: [
          StandingResult(
            playerId: 'p2',
            pseudo: 'Bob',
            seat: 1,
            stack: 0,
            place: 2,
          ),
          StandingResult(
            playerId: 'p1',
            pseudo: 'Alice',
            seat: 0,
            stack: 4000,
            place: 1,
          ),
        ],
      );
      await tester.pumpWidget(
        testApp(
          GameOverView(
            result: result,
            myId: 'p1',
            isHost: true,
            onNewGame: () => newGame++,
            onQuit: () => quit++,
          ),
        ),
      );
      expect(find.text('Alice (vous)'), findsOneWidget);
      expect(find.text(Textes.winner), findsOneWidget);
      final first = tester.getTopLeft(find.text('Alice (vous)'));
      final second = tester.getTopLeft(find.text('Bob'));
      expect(first.dy, lessThan(second.dy));
      await tester.tap(find.text(Textes.newGame));
      await tester.tap(find.text(Textes.closeTable));
      expect((newGame, quit), (1, 1));
    });
  });
}
