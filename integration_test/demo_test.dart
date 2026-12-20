// Test d'intégration : à lancer sur un vrai téléphone ou un émulateur,
// `flutter test integration_test`. Il joue une partie de démonstration
// complète depuis l'accueil (serveur local, bots, chiffrement, interface).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:poker_local/app/app.dart';
import 'package:poker_local/app/settings/local_store.dart';
import 'package:poker_local/app/settings/settings_controller.dart';
import 'package:poker_local/app/sound/sound_service.dart';
import 'package:poker_local/app/textes.dart';

/// Fait avancer l'interface jusqu'à ce que [done] soit vrai.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 60),
  String reason = '',
}) async {
  final end = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('Délai dépassé : $reason');
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

bool _visible(Finder finder) => finder.evaluate().isNotEmpty;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('démonstration : de l’accueil à plusieurs mains jouées', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryStore()),
          soundPlayerProvider.overrideWithValue(SilentSoundPlayer()),
        ],
        child: const PokerLocalApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining(Textes.demoGame));
    await pumpUntil(
      tester,
      () => _visible(find.textContaining('Main n°')),
      reason: 'table affichée',
    );

    // Je joue trois fois : parole ou suivre quand c'est possible.
    for (var turn = 0; turn < 3; turn++) {
      await pumpUntil(
        tester,
        () => _visible(find.text(Textes.fold)),
        timeout: const Duration(seconds: 120),
        reason: 'mon tour n° ${turn + 1}',
      );
      final check = find.textContaining(Textes.check);
      final call = find.textContaining(Textes.call('').trim());
      await tester.tap(
        _visible(check)
            ? check.first
            : (_visible(call) ? call.first : find.text(Textes.fold)),
      );
      await pumpUntil(
        tester,
        () => !_visible(find.text(Textes.fold)),
        reason: 'action envoyée',
      );
    }

    // Quitter la table.
    await tester.tap(find.byTooltip(Textes.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.closeTable));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Textes.closeTable).last);
    await pumpUntil(
      tester,
      () => _visible(find.textContaining(Textes.demoGame)),
      reason: 'retour à l’accueil',
    );
  });
}
