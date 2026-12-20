import 'package:flutter_test/flutter_test.dart';
import 'package:poker_local/network/network.dart';

/// Simulations courtes (la longue tourne avec `dart run tool/simulate.dart`).
void main() {
  test('chaos : 6 bots, 120 mains, aucun invariant violé', () async {
    final report = await SimulationRunner.run(
      const SimulationOptions(
        seed: 3,
        hands: 120,
        chaos: true,
        timeScale: 0.005,
        maxDuration: Duration(minutes: 3),
      ),
    );
    expect(report.ledger.violations, isEmpty, reason: report.format());
    expect(report.ledger.hands, greaterThanOrEqualTo(120));
    expect(report.ledger.showdowns, greaterThan(0));
    expect(report.ledger.audited, greaterThan(1000));
    expect(report.ledger.chaos, isNotEmpty);
    expect(report.reconnections, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('sans chaos, jetons de 5 : 4 bots, 60 mains', () async {
    final report = await SimulationRunner.run(
      const SimulationOptions(
        bots: 4,
        seed: 11,
        hands: 60,
        chipUnit: 5,
        timeScale: 0.005,
        maxDuration: Duration(minutes: 2),
      ),
    );
    expect(report.ledger.violations, isEmpty, reason: report.format());
    expect(report.ledger.hands, greaterThanOrEqualTo(60));
    expect(report.ledger.expectedErrors, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
