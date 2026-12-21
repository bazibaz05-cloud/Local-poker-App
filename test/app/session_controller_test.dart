import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/session/host_session.dart';
import 'package:poker_local/app/session/session_controller.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/connection/session_screen.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/network/network.dart';
import 'package:poker_local/platform/platform_error.dart';
import 'package:poker_local/platform/platform_providers.dart';
import 'package:poker_local/platform/wifi_channel.dart';

import '../network/net_harness.dart';

/// Wi-Fi simulé : échoue tant que [fail] est vrai.
final class FakeWifi extends WifiChannel {
  bool fail = true;
  final List<String> calls = [];

  @override
  bool get isSupported => true;

  @override
  Future<void> connect({
    required String ssid,
    required String? password,
    required WifiSecurity? security,
  }) async {
    calls.add('connect $ssid');
    if (fail) {
      throw const PlatformFailure('USER_REJECTED', 'Connexion refusée.');
    }
  }

  @override
  Future<bool> bindToCurrentWifi() async {
    calls.add('bind');
    return true;
  }

  @override
  Future<void> release() async => calls.add('release');

  /// Pertes du réseau, déclenchées par le test (fermé en fin de test).
  // ignore: close_sinks
  final lostEvents = StreamController<void>.broadcast();

  @override
  Stream<void> get lost => lostEvents.stream;
}

void main() {
  late ProviderContainer container;
  late MemoryStore store;
  late FakeWifi wifi;

  setUp(() {
    store = MemoryStore();
    wifi = FakeWifi();
    addTearDown(wifi.lostEvents.close);
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        wifiChannelProvider.overrideWithValue(wifi),
      ],
    );
    // Garde les vues vivantes pendant le test.
    container
      ..listen(clientViewProvider, (_, _) {})
      ..listen(hostViewProvider, (_, _) {});
  });

  tearDown(() async {
    await container.read(sessionProvider.notifier).end();
    container.dispose();
  });

  SessionController controller() => container.read(sessionProvider.notifier);

  SessionPage page() => sessionPage(
    container.read(sessionProvider),
    container.read(clientViewProvider),
    container.read(hostViewProvider),
  );

  test('l’hôte joue : salon, invité, lancement, table', () async {
    await controller().createTable(
      config: TableConfig(startingStack: 1000),
      network: const HostNetwork(ip: '127.0.0.1'),
      playing: true,
      pseudo: 'Hôte',
    );
    await eventually(() => page() == SessionPage.lobby);
    final host = container.read(sessionProvider).host!;
    final guest = PokerClient();
    addTearDown(guest.close);
    await guest.join(host.loopbackTarget, 'Invité');
    await eventually(
      () => container.read(hostViewProvider)!.lobby.players.length == 2,
    );
    final lobby = container.read(hostViewProvider)!.lobby;
    expect(lobby.players.where((p) => p.isHost).single.pseudo, 'Hôte');
    expect(lobby.canStart, isTrue);

    controller().startGame();
    await eventually(() => page() == SessionPage.table);
    final ui = tableUiOf(
      container.read(sessionProvider),
      container.read(clientViewProvider),
      container.read(hostViewProvider),
    )!;
    expect(ui.isHost, isTrue);
    expect(ui.table.seats, hasLength(2));
    await eventually(
      () => container.read(clientViewProvider)!.myCards?.length == 2,
    );

    // L'hôte-joueur agit quand c'est à lui ; sinon l'invité.
    await eventually(
      () =>
          container.read(clientViewProvider)!.request != null ||
          guest.model.request != null,
    );
    if (container.read(clientViewProvider)!.request != null) {
      expect(controller().act(const PlayerAction.fold()), isTrue);
      await eventually(
        () => container.read(clientViewProvider)!.request == null,
      );
    }

    expect(controller().pause(), isTrue);
    await eventually(() => container.read(hostViewProvider)!.paused);
    expect(controller().resume(), isTrue);
  });

  test('l’hôte ne joue pas : vue de spectateur', () async {
    await controller().createTable(
      config: TableConfig(),
      network: const HostNetwork(ip: '127.0.0.1'),
      playing: false,
      pseudo: '',
    );
    final host = container.read(sessionProvider).host!;
    final a = PokerClient();
    final b = PokerClient();
    addTearDown(a.close);
    addTearDown(b.close);
    await a.join(host.loopbackTarget, 'A');
    await b.join(host.loopbackTarget, 'B');
    expect(page(), SessionPage.lobby);
    controller().startGame();
    await eventually(() => page() == SessionPage.table);
    await eventually(() => container.read(hostViewProvider)!.table != null);
    final ui = tableUiOf(
      container.read(sessionProvider),
      container.read(clientViewProvider),
      container.read(hostViewProvider),
    )!;
    expect(ui.spectator, isTrue);
    expect(ui.myCards, isNull);
  });

  test('QR code avec Wi-Fi : échec, puis « J’ai rejoint le Wi-Fi »', () async {
    final table = await LiveTable.start();
    addTearDown(table.stop);
    final info = JoinInfo(
      ssid: 'Table de Léa',
      password: 'motdepasse',
      security: WifiSecurity.wpa2,
      ip: '127.0.0.1',
      port: table.port,
      tableId: table.host.tableId,
      hostPublicKey: table.identity.publicKey,
    );
    await controller().joinWithInfo(info, 'Zoé');
    expect(page(), SessionPage.wifiFailed);
    expect(container.read(sessionProvider).joining!.wifiError, isNotEmpty);
    expect(wifi.calls, ['connect Table de Léa']);

    await controller().continueWithoutWifi();
    await eventually(() => page() == SessionPage.lobby);
    expect(wifi.calls, contains('bind'));
    // Session enregistrée pour « Reprendre la partie ».
    await eventually(() => store.read(SessionController.savedKey) != null);
    expect(SessionController.readSaved(store)!.pseudo, 'Zoé');

    await controller().end();
    expect(store.read(SessionController.savedKey), isNull);
    expect(page(), SessionPage.ended);
  });

  test('QR code avec Wi-Fi rejoint, puis table injoignable', () async {
    wifi.fail = false;
    final info = JoinInfo(
      ssid: 'Table',
      ip: '127.0.0.1',
      port: 9, // Rien n'écoute ici.
      tableId: 'K7Q2MX',
      hostPublicKey: List.filled(32, 7),
    );
    final done = controller().joinWithInfo(info, 'Zoé');
    await expectLater(done, throwsA(isA<ClientFailure>()));
    await eventually(
      () => page() == SessionPage.failed,
      timeout: const Duration(seconds: 30),
    );
    final attempt = container.read(sessionProvider).joining!;
    expect(attempt.wifi, WifiStep.done);
    // Réessayer garde le Wi-Fi : pas de nouvelle demande au système.
    unawaited(controller().retryJoin().catchError((Object _) {}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(wifi.calls.where((c) => c.startsWith('connect')), hasLength(1));
    expect(wifi.calls, isNot(contains('release')));
    await controller().end();
    expect(wifi.calls.last, 'release');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Wi-Fi de la table perdu : alerte, puis « Se reconnecter au '
      'Wi-Fi »', () async {
    wifi.fail = false;
    final table = await LiveTable.start();
    addTearDown(table.stop);
    final live = table.joinInfo;
    final info = JoinInfo(
      ssid: 'Table',
      password: 'secret12',
      ip: live.ip,
      port: live.port,
      tableId: live.tableId,
      hostPublicKey: live.hostPublicKey,
    );
    await controller().joinWithInfo(info, 'Zoé');
    await eventually(() => page() == SessionPage.lobby);
    expect(container.read(sessionProvider).alert, NetworkAlert.none);
    wifi.lostEvents.add(null);
    await eventually(
      () => container.read(sessionProvider).alert == NetworkAlert.wifiLost,
    );
    expect(await controller().reconnectWifi(), isNull);
    expect(container.read(sessionProvider).alert, NetworkAlert.none);
    expect(wifi.calls.where((c) => c.startsWith('connect')), hasLength(2));
    // Retour au premier plan : la connexion vivante est gardée.
    controller().onAppResumed();
    expect(
      container.read(sessionProvider).client!.status,
      ConnectionStatus.connected,
    );
  });

  test('partie de démonstration : 5 bots et moi', () async {
    await controller().startDemo(pseudo: 'Moi');
    await eventually(() => page() == SessionPage.table);
    final view = container.read(clientViewProvider)!;
    expect(view.game!.seats, hasLength(6));
    expect(container.read(sessionProvider).role, SessionRole.demo);
    await eventually(
      () => container.read(clientViewProvider)!.myCards?.length == 2,
    );
  });

  test(
    'mode développeur : bots ajoutés au salon, exclus, puis partie',
    () async {
      await controller().createTable(
        config: TableConfig(),
        network: const HostNetwork(ip: '127.0.0.1'),
        playing: false,
        pseudo: '',
      );
      for (var i = 0; i < 3; i++) {
        await controller().addBot(fast: true);
      }
      List<LobbyPlayer> players() =>
          container.read(hostViewProvider)!.lobby.players;
      await eventually(() => players().length == 3);
      final pseudos = [for (final p in players()) p.pseudo];
      expect(pseudos, everyElement(startsWith('${Textes.botPrefix} ')));
      expect(pseudos.toSet(), hasLength(3));
      expect(container.read(sessionProvider).bots, hasLength(3));

      // Exclusion d'un bot : retiré du salon et arrêté.
      final kicked = players().first;
      controller().kick(kicked.id);
      await eventually(() => players().length == 2);
      final bots = container.read(sessionProvider).bots;
      expect(bots, hasLength(2));
      expect([for (final b in bots) b.name], isNot(contains(kicked.pseudo)));

      // Les deux bots jouent entre eux ; l'hôte regarde. Le minuteur
      // d'action (30 s) n'a pas le temps d'expirer : ce sont bien les bots
      // qui font avancer la main.
      controller().startGame();
      await eventually(() => page() == SessionPage.table);
      await eventually(() {
        final t = container.read(hostViewProvider)!.table;
        return t != null &&
            (t.handNumber >= 2 ||
                (t.street != null && t.street != Street.preflop));
      }, timeout: const Duration(seconds: 10));
    },
  );

  test('mode développeur : table complète, le bot est refusé', () async {
    await controller().createTable(
      config: TableConfig(maxPlayers: 2),
      network: const HostNetwork(ip: '127.0.0.1'),
      playing: true,
      pseudo: 'Hôte',
    );
    await controller().addBot();
    await expectLater(
      controller().addBot(),
      throwsA(
        isA<ClientFailure>().having(
          (f) => f.code,
          'code',
          ErrorCode.tablePleine,
        ),
      ),
    );
    expect(container.read(sessionProvider).bots, hasLength(1));
    await eventually(
      () => container.read(hostViewProvider)!.lobby.players.length == 2,
    );
  });

  test('démonstration : nombre de bots choisi', () async {
    await controller().startDemo(pseudo: 'Moi', botCount: 2, fastBots: true);
    await eventually(() => page() == SessionPage.table);
    expect(container.read(clientViewProvider)!.game!.seats, hasLength(3));
    expect(container.read(sessionProvider).bots, hasLength(2));
  });

  test('réglages enregistrés', () {
    container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(lastPseudo: 'Zoé', reducedMotion: true));
    final fresh = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(fresh.dispose);
    final settings = fresh.read(settingsProvider);
    expect(settings.lastPseudo, 'Zoé');
    expect(settings.reducedMotion, isTrue);
  });
}
