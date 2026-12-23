import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poker_local/app/app.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/features/connection/connecting_view.dart';
import 'package:poker_local/features/lobby/manual_join_screen.dart';

import 'ui_fixtures.dart';

Widget app(MemoryStore store) => ProviderScope(
  overrides: [localStoreProvider.overrideWithValue(store)],
  child: const PokerLocalApp(),
);

void main() {
  testWidgets('accueil : boutons et mention des jetons fictifs', (
    tester,
  ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(app(MemoryStore()));
    expect(find.text(Textes.createTable), findsOneWidget);
    expect(find.text(Textes.joinTable), findsOneWidget);
    expect(find.text(Textes.fakeChips), findsOneWidget);
    // Pas de session enregistrée : pas de bouton « Reprendre ».
    expect(find.textContaining(Textes.resumeGame), findsNothing);
  });

  testWidgets('accueil : « Reprendre » si une session est enregistrée', (
    tester,
  ) async {
    usePhoneSize(tester);
    final store = MemoryStore({
      'session': jsonEncode({
        'host': '192.168.43.1',
        'port': 8765,
        'tableId': 'K7Q2MX',
        'hostPubKey': 'AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE',
        'playerId': 'p1',
        'playerToken': 'tok-123456789012',
        'pseudo': 'Zoé',
        'savedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    });
    await tester.pumpWidget(app(store));
    expect(find.textContaining('Zoé'), findsOneWidget);
  });

  testWidgets('création : le pseudo est exigé si l’hôte joue', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(app(MemoryStore()));
    await tester.tap(find.text(Textes.createTable));
    await tester.pumpAndSettle();
    expect(find.text(Textes.createTitle), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(Textes.next),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(Textes.next));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.next));
    await tester.pumpAndSettle();
    expect(find.text(Textes.createTitle), findsOneWidget);
    expect(find.text(Textes.invalidPseudo), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextField, Textes.pseudo),
      'Léa',
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text(Textes.next),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(Textes.next));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.next));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(Textes.networkTitle), findsOneWidget);
    expect(find.text(Textes.sameWifiOption), findsOneWidget);
  });

  testWidgets('création : le pseudo garde la main pendant la frappe', (
    tester,
  ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(app(MemoryStore()));
    await tester.tap(find.text(Textes.createTable));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, Textes.pseudo);
    await tester.scrollUntilVisible(
      field,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.showKeyboard(field);
    for (final text in ['B', 'Bi', 'Billy']) {
      tester.testTextInput.enterText(text);
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: field,
        matching: find.byType(EditableText),
      );
      final focus = tester.widget<EditableText>(input).focusNode;
      expect(focus.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
    }
    expect(find.text('Billy'), findsOneWidget);
  });

  testWidgets('saisie manuelle : erreurs affichées', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(testApp(const ManualJoinScreen()));
    await tester.enterText(
      find.widgetWithText(TextField, Textes.pseudo),
      'Zoé',
    );
    await tester.enterText(
      find.widgetWithText(TextField, Textes.ipAddress),
      '192.168',
    );
    await tester.tap(find.text(Textes.join));
    await tester.pump();
    expect(find.text(Textes.invalidIp), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, Textes.ipAddress),
      '192.168.43.1',
    );
    await tester.tap(find.text(Textes.join));
    await tester.pump();
    expect(find.text(Textes.invalidCode), findsOneWidget);
    // Le port par défaut est prérempli.
    expect(find.text('8765'), findsOneWidget);
  });

  testWidgets('réglages : animations réduites enregistrées', (tester) async {
    usePhoneSize(tester);
    final store = MemoryStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text(Textes.settings));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(Textes.reducedMotion), 200);
    await tester.ensureVisible(find.text(Textes.reducedMotion));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.reducedMotion));
    await tester.pump();
    final saved = jsonDecode(store.read(SettingsController.storageKey)!) as Map;
    expect(saved['reducedMotion'], isTrue);
  });

  testWidgets('écran de connexion : étapes', (tester) async {
    usePhoneSize(tester);
    var cancelled = false;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ConnectingView(
            steps: const [
              (label: Textes.stepTable, state: StepStatus.done),
              (label: Textes.stepSecure, state: StepStatus.active),
              (label: Textes.stepLobby, state: StepStatus.pending),
            ],
            onCancel: () => cancelled = true,
          ),
        ),
      ),
    );
    expect(find.text(Textes.stepSecure), findsOneWidget);
    await tester.tap(find.text(Textes.quit));
    expect(cancelled, isTrue);
  });
}
