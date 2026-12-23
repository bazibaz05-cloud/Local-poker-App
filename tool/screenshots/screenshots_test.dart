// Captures d'écran des principaux écrans, rendues hors écran avec les vraies
// polices (Roboto, icônes Material) du SDK Flutter.
//
//   flutter test tool/screenshots/screenshots_test.dart
//
// Les images vont dans `build/screenshots/` (ou dans le dossier donné par la
// variable d'environnement SCREENSHOT_DIR). Ce n'est pas un test : rien n'est
// vérifié, il sert à relire l'interface sans téléphone.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/app.dart';
import 'package:poker_local/app/history/hand_history.dart';
import 'package:poker_local/app/router.dart';
import 'package:poker_local/app/session/host_session.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/connection/connecting_view.dart';
import 'package:poker_local/features/lobby/create_table_screen.dart';
import 'package:poker_local/features/lobby/lobby_view.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/table_ui.dart';
import 'package:poker_local/network/network.dart';

import '../../test/app/designs/fonts.dart';
import '../../test/app/history_test.dart' show historyOf;
import '../../test/app/table_options_test.dart' show withRebuys;
import '../../test/app/ui_fixtures.dart';
import '../../test/network/expel_rebuy_test.dart' show bustSomeone;
import '../../test/network/host_harness.dart';

final _key = GlobalKey();
final _out = Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots';

Future<void> _loadFonts() async {
  final root =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  Future<ByteData> font(String name) async =>
      ByteData.sublistView(File('$root/$name').readAsBytesSync());
  // « FlutterTest » est la police par défaut des tests : on la remplace
  // aussi par Roboto pour les textes sans famille (faces des cartes).
  for (final family in ['Roboto', 'FlutterTest']) {
    final loader = FontLoader(family);
    for (final f in [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
      'Roboto-Black.ttf',
    ]) {
      loader.addFont(font(f));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(font('MaterialIcons-Regular.otf'));
  await icons.load();
}

Widget _frame(Widget child, {LocalStore? store}) => RepaintBoundary(
  key: _key,
  child: ProviderScope(
    overrides: [localStoreProvider.overrideWithValue(store ?? MemoryStore())],
    child: child,
  ),
);

Future<void> _shot(
  WidgetTester tester,
  String name, {
  Duration settle = const Duration(milliseconds: 300),
}) async {
  await tester.pump(settle);
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// Joue la main en cours jusqu'au bout en suivant ou en checkant.
void _playToShowdown(HostHarness h) {
  final hand = h.host.game!.handNumber;
  for (var guard = 0; guard < 200; guard++) {
    if (h.host.game!.handNumber != hand ||
        h.host.lastTableState!.phase == WirePhase.complete) {
      return;
    }
    if (!h.betting) {
      if (!h.clock.runNext()) return;
      continue;
    }
    final who = h.toAct;
    final options = h.links[who]!.lastRequest!.options;
    h.act(
      who,
      options.canCheck ? const PlayerAction.check() : const PlayerAction.call(),
    );
  }
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    await _loadFonts();
  });

  testWidgets('accueil', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(_frame(const PokerLocalApp()));
    await _shot(tester, '01_accueil');
  });

  testWidgets('création', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      _frame(const PokerLocalApp(home: CreateTableScreen())),
    );
    await _shot(tester, '02_creation');
  });

  testWidgets('salon de l’hôte', (tester) async {
    usePhoneSize(tester);
    final session = (await tester.runAsync(
      () => HostSession.start(
        config: TableConfig(),
        network: const HostNetwork(
          ip: '192.168.43.1',
          ssid: 'AndroidShare_4821',
          password: 'k3v9m2xq',
          security: WifiSecurity.wpa2,
          hotspot: true,
        ),
        webPage: (_) async => null,
      ),
    ))!;
    for (final name in ['Léa', 'Malik', 'Zoé']) {
      final link = FakeLink(name);
      session.host.attach(link);
      session.host.handle(
        link,
        ProtocolMessage(
          type: MessageType.join,
          seq: 0,
          tableId: session.host.tableId,
          payload: JoinPayload(pseudo: name).toJson(),
        ),
      );
    }
    await tester.pumpWidget(
      _frame(
        PokerLocalApp(
          home: Scaffold(
            appBar: AppBar(title: const Text(Textes.lobbyTitle)),
            body: HostLobbyView(
              session: session,
              lobby: session.host.lobbyState,
              myId: null,
              onStart: () {},
              onKick: (_) {},
            ),
          ),
        ),
      ),
    );
    await _shot(tester, '03_salon_hote');
    await tester.runAsync(session.close);
  });

  Future<void> table(
    WidgetTester tester,
    String name,
    TableUi ui, {
    Future<void> Function()? before,
  }) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      _frame(
        PokerLocalApp(
          home: TableBody(ui: ui, commands: TableCommands.none, haptics: false),
        ),
      ),
    );
    await before?.call();
    await _shot(tester, name);
  }

  testWidgets('table : à moi de jouer (6 joueurs)', (tester) async {
    final h = playingTable(6);
    await table(tester, '04_table_mon_tour', uiOf(h, h.toAct));
  });

  testWidgets('table : relance', (tester) async {
    final h = playingTable(6);
    await table(
      tester,
      '05_table_relance',
      uiOf(h, h.toAct),
      before: () async {
        await tester.tap(find.text(Textes.raise));
        await tester.pump();
      },
    );
  });

  testWidgets('table : cartes visibles, 8 joueurs', (tester) async {
    final h = playingTable(8);
    // Tout le monde suit jusqu'au flop.
    for (var i = 0; i < 8 && h.host.lastTableState!.board.isEmpty; i++) {
      final who = h.toAct;
      final o = h.links[who]!.lastRequest!.options;
      h.act(
        who,
        o.canCheck ? const PlayerAction.check() : const PlayerAction.call(),
      );
      h.untilBetting();
    }
    final other = testNames.firstWhere((n) => n != h.toAct);
    await table(
      tester,
      '06_table_8_joueurs',
      uiOf(h, other),
      before: () async {
        final gesture = await tester.startGesture(
          tester.getCenter(find.text(Textes.holdToSee)) - const Offset(0, 60),
        );
        await tester.pump(const Duration(milliseconds: 600));
        addTearDown(gesture.up);
      },
    );
  });

  testWidgets('table : abattage', (tester) async {
    final h = playingTable(3, seed: 4);
    _playToShowdown(h);
    await table(tester, '07_table_abattage', uiOf(h, 'Alice'));
  });

  testWidgets('table : pause (hôte)', (tester) async {
    final h = playingTable(4);
    h.host.pause();
    await table(tester, '08_table_pause', uiOf(h, 'Alice', isHost: true));
  });

  testWidgets('fin de partie', (tester) async {
    final h = playingTable(2);
    for (
      var guard = 0;
      guard < 50 && h.host.phase == TablePhase.playing;
      guard++
    ) {
      h.untilBetting();
      if (h.host.phase != TablePhase.playing) break;
      h.act(h.toAct, const PlayerAction.allIn());
      h.untilBetting();
      if (h.betting) h.act(h.toAct, const PlayerAction.call());
      h.untilBetting();
    }
    await table(tester, '09_fin_de_partie', uiOf(h, 'Alice', isHost: true));
  });

  testWidgets('connexion', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      _frame(
        PokerLocalApp(
          home: Scaffold(
            appBar: AppBar(title: const Text(Textes.connectingTitle)),
            body: ConnectingView(
              steps: [
                (
                  label: Textes.stepWifi('AndroidShare_4821'),
                  state: StepStatus.done,
                ),
                (label: Textes.stepTable, state: StepStatus.done),
                (label: Textes.stepSecure, state: StepStatus.active),
                (label: Textes.stepLobby, state: StepStatus.pending),
              ],
              onCancel: () {},
            ),
          ),
        ),
      ),
    );
    await _shot(tester, '10_connexion');
  });

  testWidgets('erreur de connexion', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      _frame(
        PokerLocalApp(
          home: Scaffold(
            appBar: AppBar(title: const Text(Textes.connectingTitle)),
            body: ConnectionErrorView(
              title: Textes.connectionFailed,
              message:
                  'Impossible de rejoindre la table. Impossible de '
                  'joindre l’hôte.',
              actions: [
                (label: Textes.retry, icon: Icons.refresh, onPressed: () {}),
                (
                  label: Textes.reconnectWifi,
                  icon: Icons.wifi,
                  onPressed: () {},
                ),
                (
                  label: Textes.enterAddress,
                  icon: Icons.keyboard,
                  onPressed: () {},
                ),
                (label: Textes.quit, icon: Icons.close, onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await _shot(tester, '11_erreur');
  });

  /// Capture d'une animation : l'état choisi par [pick] arrive, et l'image
  /// est prise [at] plus tard.
  Future<void> animated(
    WidgetTester tester,
    String name,
    HostHarness h,
    String pseudo,
    bool Function(TableStatePayload state) pick,
    Duration at,
  ) async {
    final sent = h.links[pseudo]!.sent;
    final i = sent.indexWhere(
      (m) =>
          m.type == MessageType.tableState &&
          pick(TableStatePayload.fromJson(m.payload)),
    );
    Widget body(TableUi ui) => _frame(
      PokerLocalApp(
        home: TableBody(ui: ui, commands: TableCommands.none, haptics: false),
      ),
    );
    usePhoneSize(tester);
    await tester.pumpWidget(body(uiOf(h, pseudo, messages: i)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(body(uiOf(h, pseudo, messages: i + 1)));
    await _shot(tester, name, settle: at);
  }

  bool has(TableStatePayload s, TableEventType type) =>
      s.events.any((e) => e.type == type);

  testWidgets('animation : distribution', (tester) async {
    final h = playingTable(6);
    await animated(
      tester,
      '13_anim_distribution',
      h,
      'Alice',
      (s) => has(s, TableEventType.deal),
      const Duration(milliseconds: 520),
    );
  });

  testWidgets('animation : flop retourné', (tester) async {
    final h = playingTable(4);
    for (var i = 0; i < 8 && h.host.lastTableState!.board.isEmpty; i++) {
      final who = h.toAct;
      final o = h.links[who]!.lastRequest!.options;
      h.act(
        who,
        o.canCheck ? const PlayerAction.check() : const PlayerAction.call(),
      );
      h.untilBetting();
    }
    await animated(
      tester,
      '14_anim_flop',
      h,
      'Alice',
      (s) => has(s, TableEventType.board),
      const Duration(milliseconds: 160),
    );
  });

  testWidgets('animation : ramassage et tapis', (tester) async {
    final h = playingTable(3, seed: 2);
    h.act(h.toAct, const PlayerAction.allIn());
    h.untilBetting();
    h.act(h.toAct, const PlayerAction.call());
    h.untilBetting();
    h.act(h.toAct, const PlayerAction.fold());
    h.untilBetting();
    await animated(
      tester,
      '15_anim_ramassage_tapis',
      h,
      'Alice',
      (s) => has(s, TableEventType.collect),
      const Duration(milliseconds: 200),
    );
  });

  testWidgets('historique des mains', (tester) async {
    usePhoneSize(tester);
    final h = playingTable(4);
    playGame(h, hands: 7);
    final hands = historyOf(h, 'Alice').reversed.map((r) => r.toJson());
    final store = MemoryStore();
    await store.write(
      HandHistoryController.storeKey,
      jsonEncode({
        'hands': [...hands],
      }),
    );
    await tester.pumpWidget(
      _frame(const PokerLocalApp(initialRoute: Routes.history), store: store),
    );
    await _shot(tester, '16_historique');
    await tester.tap(find.textContaining('n° ', findRichText: true).at(1));
    await tester.pumpAndSettle();
    await _shot(tester, '17_historique_detail');
  });

  testWidgets('nouvelle chance : demande et réponse de l’hôte', (tester) async {
    usePhoneSize(tester);
    for (final design in TableDesign.values) {
      final h = playingTable(5);
      final out = bustSomeone(h);
      h.untilBetting();
      Widget body(TableUi ui, List<RebuyAsk> asks) => _frame(
        PokerLocalApp(
          home: TableBody(
            ui: withRebuys(ui, asks: asks),
            commands: TableCommands.none,
            haptics: false,
            design: design,
          ),
        ),
      );
      await tester.pumpWidget(body(uiOf(h, out), const []));
      await _shot(tester, '18_elimine_${design.name}');
      final host = h.ids.keys.firstWhere((p) => p != out);
      await tester.pumpWidget(
        body(uiOf(h, host, isHost: true), [(id: h.ids[out]!, pseudo: out)]),
      );
      await _shot(tester, '19_hote_${design.name}');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }
  });

  testWidgets('couché : mes cartes restent en main', (tester) async {
    usePhoneSize(tester);
    for (final design in TableDesign.values) {
      final h = playingTable(5);
      final who = h.toAct;
      h
        ..act(who, const PlayerAction.fold())
        ..untilBetting();
      await tester.pumpWidget(
        _frame(
          PokerLocalApp(
            home: TableBody(
              ui: uiOf(h, who),
              commands: TableCommands.none,
              haptics: false,
              design: design,
            ),
          ),
        ),
      );
      await _shot(tester, '20_couche_${design.name}');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }
  });

  testWidgets('réglages', (tester) async {
    usePhoneSize(tester);
    final store = MemoryStore();
    await tester.pumpWidget(
      _frame(const PokerLocalApp(initialRoute: '/settings'), store: store),
    );
    await _shot(tester, '12_reglages');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await _shot(tester, '12_reglages_suite');
    expect(SettingsController.storageKey, isNotEmpty);
  });
}
