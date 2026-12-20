import 'package:flutter_test/flutter_test.dart';
import 'package:poker_local/main.dart';

void main() {
  testWidgets("L'écran provisoire affiche le nom de l'appli", (tester) async {
    await tester.pumpWidget(const PokerLocalPlaceholder());
    expect(find.text('Poker Local'), findsOneWidget);
  });
}
