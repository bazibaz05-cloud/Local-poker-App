import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/settings/app_settings.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/app/sound/sfx.dart';
import 'package:poker_local/app/sound/sound_kind.dart';
import 'package:poker_local/app/sound/sound_service.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/table/designs/realistic/room_sound.dart';
import 'package:poker_local/features/table/players_dialog.dart';
import 'package:poker_local/features/table/table_news.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';
import 'package:poker_local/platform/device_channel.dart';

import '../network/expel_rebuy_test.dart' show bustSomeone;
import 'designs/fonts.dart';
import 'ui_fixtures.dart';

/// [ui] à une table qui connaît la nouvelle chance.
TableUi withRebuys(TableUi ui, {List<RebuyAsk> asks = const []}) => TableUi(
  table: ui.table,
  config: ui.config,
  remainingMs: ui.remainingMs,
  myId: ui.myId,
  mySeat: ui.mySeat,
  myCards: ui.myCards,
  gameOver: ui.gameOver,
  signals: true,
  rebuys: true,
  rebuyAsks: asks,
);

void main() {
  setUpAll(loadAppFonts);

  test('sons : chaque famille se coupe seule et se garde', () {
    const all = AppSettings();
    for (final kind in SoundKind.values) {
      final s = all.copyWith(mutedSounds: {kind});
      expect(AppSettings.fromJson(s.toJson()), s);
      for (final other in SoundKind.values) {
        expect(
          effectiveVolume(s, RingerMode.normal, other),
          other == kind ? isNull : 0.8,
        );
      }
    }
    expect(AppSettings.fromJson(const {'mutedSounds': 'x'}), all);
    expect(Sfx.timerAlert.kind, SoundKind.timer);
    expect(Sfx.potWin.kind, SoundKind.table);
    expect(RoomMusic.russian.kind, SoundKind.radio);
    expect(RoomMusic.kraken.kind, SoundKind.creatures);
    expect(RoomSound.cat.kind, SoundKind.room);
    expect(RoomSound.burp.kind, SoundKind.gestures);
  });

  test('vibration : le motif part vers le téléphone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <MethodCall>[];
    const channel = MethodChannel('poker_local/device');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return null;
          });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await DeviceChannel().vibrate();
    expect(calls.single.method, 'vibrate');
    expect(calls.single.arguments, DeviceChannel.turnPattern);
  });

  testWidgets('couché, je peux revoir mes cartes dans chaque design', (
    tester,
  ) async {
    usePhoneSize(tester);
    final handle = tester.ensureSemantics();
    for (final design in TableDesign.values) {
      final h = playingTable(4);
      final who = h.toAct;
      h.act(who, const PlayerAction.fold());
      final ui = uiOf(h, who);
      expect(ui.me!.status, SeatStatus.folded);
      await tester.pumpWidget(
        testApp(
          TableBody(ui: ui, commands: TableCommands.none, design: design),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      final mine = find.bySemanticsLabel(RegExp(ui.myCards!.first.labelFr));
      if (design == TableDesign.debutant) {
        // Mes cartes y sont toujours à découvert.
        expect(mine, findsWidgets);
      } else {
        final hidden = find.bySemanticsLabel('Vos cartes, cachées');
        expect(hidden, findsWidgets, reason: design.label);
        final box = tester.getRect(hidden.first);
        final gesture = await tester.startGesture(
          design == TableDesign.realiste
              ? box.bottomCenter - const Offset(0, 40)
              : box.center,
        );
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 100));
        expect(mine, findsWidgets, reason: design.label);
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 400));
        expect(hidden, findsWidgets, reason: design.label);
      }
      await tester.pumpWidget(testApp(const SizedBox()));
      await tester.pump(const Duration(seconds: 1));
    }
    handle.dispose();
  });

  testWidgets('éliminé : la nouvelle chance se demande dans chaque design', (
    tester,
  ) async {
    usePhoneSize(tester);
    for (final design in TableDesign.values) {
      final h = playingTable(6);
      final out = bustSomeone(h);
      if (h.host.phase == TablePhase.playing) h.untilBetting();
      var asked = 0;
      await tester.pumpWidget(
        testApp(
          TableBody(
            ui: withRebuys(uiOf(h, out)),
            commands: TableCommands(
              act: (_) => false,
              pause: () => false,
              resume: () => false,
              sitBack: () => false,
              retry: () {},
              newGame: () {},
              settings: () {},
              quit: () {},
              askRebuy: () {
                asked++;
                return true;
              },
            ),
            design: design,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(Textes.askRebuy).first);
      expect(asked, 1, reason: design.label);
      expect(tester.takeException(), isNull, reason: design.label);
      h.send(out, MessageType.askRebuy);
      await tester.pumpWidget(
        testApp(
          TableBody(
            ui: withRebuys(uiOf(h, out)),
            commands: TableCommands.none,
            design: design,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(Textes.askRebuy), findsNothing, reason: design.label);
      await tester.pumpWidget(testApp(const SizedBox()));
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('hôte : accepter ou refuser sans quitter la table', (
    tester,
  ) async {
    usePhoneSize(tester);
    final h = playingTable(3);
    final answers = <(String, bool)>[];
    await tester.pumpWidget(
      testApp(
        TableBody(
          ui: withRebuys(
            uiOf(h, 'Alice', isHost: true),
            asks: const [(id: 'p9', pseudo: 'Zoé')],
          ),
          commands: TableCommands(
            act: (_) => false,
            pause: () => false,
            resume: () => false,
            sitBack: () => false,
            retry: () {},
            newGame: () {},
            settings: () {},
            quit: () {},
            answerRebuy: (id, {required accept}) => answers.add((id, accept)),
          ),
        ),
      ),
    );
    expect(find.textContaining('Zoé demande'), findsOneWidget);
    await tester.tap(find.text(Textes.accept));
    await tester.tap(find.text(Textes.refuse));
    expect(answers, [('p9', true), ('p9', false)]);
  });

  test('exclusion : qui peut l’être, et ce que la table annonce', () {
    final h = playingTable(4);
    h.host.markHostPlayer(h.ids['Alice']);
    h.send('Bob', MessageType.leave);
    final targets = kickTargets(h.host.lobbyState, h.host.lastTableState);
    expect(targets.map((t) => t.pseudo).toSet(), {'Bob', 'Chloé', 'David'});
    expect(
      targets.singleWhere((t) => t.pseudo == 'Bob').note,
      contains(Textes.leftTable),
    );
    h.host.kick(h.ids['Bob']!);
    playOut(h);
    final t = h.host.lastTableState!;
    expect(tableNewsText(t, h.seatOf('Alice')), startsWith('Bob est exclu.'));
    expect(tableNewsText(t, null), Textes.chipsShared('Bob'));
    expect(
      kickTargets(h.host.lobbyState, t).map((t) => t.pseudo),
      isNot(contains('Bob')),
    );
  });
}
