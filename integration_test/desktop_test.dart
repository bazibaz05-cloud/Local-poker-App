// Ce que seul un vrai ordinateur (Windows ou Linux) vérifie : canal natif, réglages, et une
// table hébergée sur le PC, rejointe par son adresse sur le réseau local.
//
//   flutter test integration_test/desktop_test.dart -d windows

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/session/host_session.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/features/lobby/manual_join_screen.dart';
import 'package:poker_local/network/network.dart';
import 'package:poker_local/platform/local_address.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('canal natif : écran gardé allumé', (tester) async {
    const channel = MethodChannel('poker_local/device');
    // Une exception (canal absent) ferait échouer le test.
    await channel.invokeMethod<void>('keepScreenOn', true);
    await channel.invokeMethod<void>('keepScreenOn', false);
  });

  testWidgets('réglages enregistrés sur le PC', (tester) async {
    final store = await PrefsStore.open();
    await store.write('essai_ordinateur', 'oui');
    try {
      expect(store.read('essai_ordinateur'), 'oui');
    } finally {
      await store.remove('essai_ordinateur');
    }
  });

  testWidgets('table du PC rejointe par le réseau local', (tester) async {
    await tester.runAsync(() async {
      final address = (await listLocalAddresses()).first.address;
      final session = await HostSession.start(
        config: TableConfig(),
        network: HostNetwork(ip: address),
      );
      final guest = PokerClient();
      try {
        // Comme un téléphone : adresse, port et code de vérification.
        final target = checkManualJoin(
          ip: address,
          port: '${session.port}',
          code: session.verificationText,
        ).target!;
        await guest.join(target, 'Téléphone');
        expect(
          session.host.lobbyState.players.map((p) => p.pseudo),
          contains('Téléphone'),
        );
      } finally {
        await guest.close();
        await session.close();
      }
    });
  });
}
