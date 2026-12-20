import 'package:flutter/widgets.dart';

/// Point d'entrée provisoire : l'interface arrive en phase 4. La couche
/// réseau (lib/network) se teste déjà avec `flutter test` et
/// `dart run tool/simulate.dart`.
void main() {
  runApp(const PokerLocalPlaceholder());
}

/// Écran d'attente affiché tant que l'interface n'est pas écrite.
class PokerLocalPlaceholder extends StatelessWidget {
  /// Crée l'écran d'attente.
  const PokerLocalPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xFF0B5D2E),
        child: Center(
          child: Text(
            'Poker Local',
            style: TextStyle(fontSize: 32, color: Color(0xFFFFFFFF)),
          ),
        ),
      ),
    );
  }
}
