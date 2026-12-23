import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poker_local/app/router.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/app/widgets/desktop.dart';
import 'package:poker_local/platform/local_address.dart';

import 'ui_fixtures.dart';

void main() {
  test('agrandissement de la table selon la fenêtre', () {
    const design = TableDesign.minimaliste;
    expect(desktopTableZoom(const Size(420, 600), design), 1);
    expect(desktopTableZoom(const Size(1800, 1040), design), 2);
    expect(desktopTableZoom(const Size(1800, 520), design), 1);
    expect(
      desktopTableZoom(const Size(1800, 1110), TableDesign.classique),
      1.5,
    );
    expect(desktopTableZoom(const Size(1800, 1040), TableDesign.realiste), 1);
  });

  testWidgets('la table garde son état quand la fenêtre change', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    Future<Size> sizeIn(Size window) async {
      tester.view.physicalSize = window;
      await tester.pumpWidget(
        testApp(
          DesktopTableZoom(
            design: TableDesign.minimaliste,
            child: SizedBox.expand(key: key),
          ),
        ),
      );
      await tester.pump();
      return key.currentContext!.size!;
    }

    expect(await sizeIn(const Size(1800, 1040)), const Size(900, 520));
    final element = key.currentContext;
    expect(await sizeIn(const Size(600, 500)), const Size(600, 500));
    expect(key.currentContext, same(element));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'rejoindre : sans scanner sur un ordinateur',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.pushNamed(context, Routes.join),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      final desktop = defaultTargetPlatform == TargetPlatform.windows;
      expect(find.text(Textes.scanQr), desktop ? findsNothing : findsOneWidget);
      expect(
        find.text(Textes.ipAddress),
        desktop ? findsOneWidget : findsNothing,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.android,
    }),
  );

  test('adresses : Wi-Fi d’abord, cartes virtuelles en dernier', () {
    final names = [
      const LocalAddress('vEthernet (WSL)', '172.20.0.1'),
      const LocalAddress('VirtualBox Host-Only', '192.168.56.1'),
      const LocalAddress('Ethernet', '192.168.1.20'),
      const LocalAddress('Wi-Fi', '192.168.1.21'),
    ]..sort(compareLocalAddresses);
    expect(names.map((a) => a.interfaceName), [
      'Wi-Fi',
      'Ethernet',
      'VirtualBox Host-Only',
      'vEthernet (WSL)',
    ]);
  });
}
