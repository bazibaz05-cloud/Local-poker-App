import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/session/host_session.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/app/web/web_page_files.dart';
import 'package:poker_local/features/lobby/lobby_view.dart';
import 'package:poker_local/network/network.dart';

import 'ui_fixtures.dart';

/// Assets en mémoire.
final class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);

  final Map<String, List<int>> files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = files[key];
    if (bytes == null) throw FlutterError('absent : $key');
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

void main() {
  Future<HostSession> open(
    WidgetTester tester, {
    WebPageLoader? webPage,
    String? ssid,
  }) async {
    final session = (await tester.runAsync(
      () => HostSession.start(
        config: TableConfig(),
        network: HostNetwork(
          ip: '192.168.1.20',
          ssid: ssid,
          password: ssid == null ? null : 'motdepasse',
          security: ssid == null ? null : WifiSecurity.wpa2,
        ),
        webPage: webPage,
      ),
    ))!;
    addTearDown(() => tester.runAsync(session.close));
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: HostLobbyView(
            session: session,
            lobby: session.host.lobbyState,
            myId: null,
            onStart: () {},
            onKick: (_) {},
          ),
        ),
      ),
    );
    return session;
  }

  testWidgets('salon : entrer par un navigateur', (tester) async {
    final session = await open(
      tester,
      webPage: (_) async => null,
      ssid: 'Salon',
    );
    expect(find.text(Textes.scanToJoin), findsOneWidget);
    await tester.tap(find.text(Textes.joinWithBrowser));
    await tester.pump();
    expect(find.text(Textes.scanToJoin), findsNothing);
    expect(find.text(Textes.browserWifiStep('Salon')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('http://192.168.1.20:${session.port}'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(session.verificationText), findsOneWidget);
  });

  testWidgets('salon : pas de navigateur sans la page embarquée', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(Textes.scanToJoin), findsOneWidget);
    expect(find.text(Textes.joinWithBrowser), findsNothing);
  });

  test('fichiers de la page : embarqués, ou partagés avec l’appli', () async {
    final page = webPageFrom(
      _Bundle({
        webAssetOf('canvaskit/canvaskit.wasm'): [1, 2],
        'assets/sounds/fold.wav': [3],
        'assets/autre.txt': [4],
      }),
    );
    final engine = await page('canvaskit/canvaskit.wasm');
    expect(engine!.bytes, [1, 2]);
    expect(engine.gzipped, isTrue);
    final sound = await page('assets/assets/sounds/fold.wav');
    expect(sound!.bytes, [3]);
    expect(sound.gzipped, isFalse);
    expect(await page('assets/assets/autre.txt'), isNull);
    expect(await page('index.html'), isNull);
  });
}
