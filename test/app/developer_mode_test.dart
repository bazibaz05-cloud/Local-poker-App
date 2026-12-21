// Mode développeur : réglages, démonstration sur l'accueil, bouton
// « Ajouter un bot » du salon. La logique des bots (ajout, exclusion,
// partie) est testée dans `session_controller_test.dart`.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/session/host_session.dart';
import 'package:poker_local/app/settings/app_settings.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/settings/settings_screen.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/home/home_screen.dart';
import 'package:poker_local/features/lobby/lobby_view.dart';
import 'package:poker_local/network/network.dart';

import 'ui_fixtures.dart';

void main() {
  group('réglages', () {
    test('valeurs par défaut, JSON et bornes du nombre de bots', () {
      const d = AppSettings();
      expect(d.developerMode, isFalse);
      expect(d.demoBots, 5);
      expect(d.fastBots, isFalse);

      final s = d.copyWith(developerMode: true, demoBots: 3, fastBots: true);
      expect(AppSettings.fromJson(s.toJson()), s);
      expect(AppSettings.fromJson({'demoBots': 12}).demoBots, 7);
      expect(AppSettings.fromJson({'demoBots': 0}).demoBots, 1);
      expect(AppSettings.fromJson({'demoBots': 'x'}).demoBots, 5);
      expect(d.copyWith(demoBots: 9).demoBots, 7);
      // Anciens réglages, sans les champs du mode développeur.
      expect(AppSettings.fromJson({'soundOn': false}).developerMode, isFalse);
    });

    testWidgets('le mode développeur affiche ses options et les enregistre', (
      tester,
    ) async {
      usePhoneSize(tester);
      final store = MemoryStore();
      await tester.pumpWidget(testApp(const SettingsScreen(), store: store));
      await tester.scrollUntilVisible(find.text(Textes.developerMode), 200);
      expect(find.text(Textes.fastBots), findsNothing);
      expect(find.text(Textes.demoBots), findsNothing);

      await tester.tap(find.text(Textes.developerMode));
      await tester.pump();
      await tester.scrollUntilVisible(find.text(Textes.demoBots), 200);
      expect(find.text(Textes.fastBots), findsOneWidget);
      expect(find.text(Textes.botCount(5)), findsOneWidget);

      await tester.tap(find.text(Textes.fastBots));
      await tester.pump();
      final saved = jsonDecode(store.read(SettingsController.storageKey)!);
      expect(saved, containsPair('developerMode', true));
      expect(saved, containsPair('fastBots', true));
    });
  });

  group('accueil (version installée)', () {
    testWidgets('démonstration seulement en mode développeur', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(testApp(const HomeScreen(debugBuild: false)));
      expect(find.textContaining(Textes.demoGame), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      container
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(developerMode: true, demoBots: 3));
      await tester.pump();
      expect(find.textContaining(Textes.demoGame), findsOneWidget);
      expect(find.textContaining(Textes.demoHint(3)), findsOneWidget);
    });

    test('textes au singulier et au pluriel', () {
      expect(Textes.demoHint(1), 'Vous contre 1 bot, sur ce téléphone');
      expect(Textes.botCount(7), '7 bots');
    });
  });

  group('salon de l’hôte', () {
    testWidgets('« Ajouter un bot » : en mode développeur, grisé si complet', (
      tester,
    ) async {
      usePhoneSize(tester);
      final session = (await tester.runAsync(
        () => HostSession.start(
          config: TableConfig(maxPlayers: 3),
          network: const HostNetwork(ip: '127.0.0.1'),
          loopbackOnly: true,
        ),
      ))!;
      addTearDown(() => tester.runAsync(session.close));

      var added = 0;
      Widget lobbyView(LobbyStatePayload lobby, {VoidCallback? onAddBot}) =>
          testApp(
            Scaffold(
              body: HostLobbyView(
                session: session,
                lobby: lobby,
                myId: null,
                onStart: () {},
                onKick: (_) {},
                onAddBot: onAddBot,
              ),
            ),
          );
      final empty = session.host.lobbyState;

      // Mode développeur désactivé : pas de bouton.
      await tester.pumpWidget(lobbyView(empty));
      await tester.pump();
      expect(find.text(Textes.addBot), findsNothing);

      await tester.pumpWidget(lobbyView(empty, onAddBot: () => added++));
      await tester.pump();
      await tester.scrollUntilVisible(find.text(Textes.addBot), 200);
      await tester.tap(find.text(Textes.addBot));
      expect(added, 1);

      // Salon complet : le bouton est grisé.
      final full = LobbyStatePayload(
        phase: empty.phase,
        players: [
          for (var i = 0; i < 3; i++)
            LobbyPlayer(
              id: 'p$i',
              pseudo: '${Textes.botPrefix} $i',
              connected: true,
              isHost: false,
            ),
        ],
        maxPlayers: 3,
        config: empty.config,
        canStart: true,
        hostPlays: false,
      );
      await tester.pumpWidget(lobbyView(full, onAddBot: () => added++));
      await tester.pump();
      await tester.scrollUntilVisible(find.text(Textes.addBot), 200);
      final button = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(Textes.addBot),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(button.onPressed, isNull);
    });
  });
}
