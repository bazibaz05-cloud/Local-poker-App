import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/settings/app_settings.dart';
import 'package:poker_local/app/settings/table_design.dart';
import 'package:poker_local/features/table/designs/design_model.dart';
import 'package:poker_local/features/table/designs/seat_says.dart';

import '../ui_fixtures.dart';

void main() {
  group('Choix des designs', () {
    test('le design et ses options se gardent dans les réglages', () {
      final settings = const AppSettings().copyWith(
        design: TableDesign.console,
        designChoices: const DesignChoices()
            .withChoice(DesignOption.consolePalette, 2)
            .withChoice(DesignOption.suits, 1),
      );
      final read = AppSettings.fromJson(settings.toJson());
      expect(read, settings);
      expect(read.design, TableDesign.console);
      expect(read.designChoices[DesignOption.consolePalette], 2);
      expect(read.designChoices[DesignOption.felt], 0);
    });

    test('l’hôte peut interdire les deux designs débutant', () {
      for (final d in TableDesign.values) {
        expect(d.allowed(beginnerDesigns: true), d);
      }
      expect(
        [
          for (final d in TableDesign.values)
            if (d.allowed(beginnerDesigns: false) != d) d,
        ],
        [TableDesign.debutant, TableDesign.debutantLight],
      );
    });

    test('un enregistrement abîmé redonne les valeurs de départ', () {
      final read = AppSettings.fromJson(const {
        'design': 'inconnu',
        'designChoices': {'felt': 99, 'mood': 'x', 'autre': 1, 'suits': 1},
      });
      expect(read.design, const AppSettings().design);
      expect(read.designChoices[DesignOption.felt], 0);
      expect(read.designChoices[DesignOption.mood], 0);
      expect(read.designChoices[DesignOption.suits], 1);
    });

    test('un choix hors limites est ignoré', () {
      const choices = DesignChoices();
      expect(choices.withChoice(DesignOption.felt, 4), choices);
      expect(choices.withChoice(DesignOption.felt, -1), choices);
    });

    test('montants en grosses blinds', () {
      expect(formatBigBlinds(250, 20), '12,5 BB');
      expect(formatBigBlinds(40, 20), '2 BB');
    });
  });

  test('la dernière action de chacun suit la main', () {
    final h = playingTable(3);
    var states = tableStatesOf(h, 'Alice');
    SeatSays follow() {
      var says = SeatSays.fromSnapshot(states.first);
      for (var i = 1; i < states.length; i++) {
        says = says.after(states[i - 1], states[i]);
      }
      return says;
    }

    expect(
      [for (var s = 0; s < 3; s++) follow()[s]?.kind].whereType<SayKind>(),
      [SayKind.blind, SayKind.blind],
    );
    final first = states.last.turn!.seat;
    h.act(h.toAct, const PlayerAction.fold());
    states = tableStatesOf(h, 'Alice');
    expect(follow()[first]?.kind, SayKind.fold);
    playOut(h, stop: () => h.host.game!.hand!.board.length == 3);
    states = tableStatesOf(h, 'Alice');
    // Nouveau tour : il ne reste que le couché.
    expect(follow()[first]?.kind, SayKind.fold);
    for (var s = 0; s < 3; s++) {
      if (s != first) expect(follow()[s], isNull);
    }
  });
}
