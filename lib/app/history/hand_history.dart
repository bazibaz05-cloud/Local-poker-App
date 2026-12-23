import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../network/network.dart';
import '../session/session_controller.dart';
import '../settings/local_store.dart';
import '../settings/settings_controller.dart';
import 'hand_record.dart';
import 'hand_recorder.dart';

/// Historique des mains de cet appareil, de la plus récente à la plus
/// ancienne.
final handHistoryProvider =
    NotifierProvider<HandHistoryController, List<HandRecord>>(
      HandHistoryController.new,
    );

/// Enregistre les mains de la session en cours, sur l'appareil seulement.
final class HandHistoryController extends Notifier<List<HandRecord>> {
  /// Clé de stockage.
  static const storeKey = 'hand_history';

  /// Nombre de mains gardées.
  static const maxHands = 100;

  LocalStore get _store => ref.read(localStoreProvider);

  @override
  List<HandRecord> build() {
    final (client, host) = ref.watch(
      sessionProvider.select((s) => (s.client, s.host)),
    );
    if (client != null) {
      final model = client.model;
      final recorder = HandRecorder(
        tableId: () => client.session?.tableId ?? '',
        myId: () => model.playerId,
        onRecord: _add,
      );
      if (model.table case final t?) {
        if (model.hole case final hole?) recorder.deal(hole);
        // Mes cartes de cette main compteront dès le prochain instantané.
        recorder.table(t);
      }
      _follow(
        client.events.listen((event) {
          if (event case MessageReceived(:final change)) {
            switch (change.payload) {
              case final DealPrivatePayload dealt:
                recorder.deal(dealt);
              case final TableStatePayload table:
                recorder.table(table);
            }
          }
        }),
      );
    } else if (host != null) {
      final table = host.host;
      final recorder = HandRecorder(
        tableId: () => table.tableId,
        onRecord: _add,
      );
      _follow(table.states.listen(recorder.table));
    }
    return _read();
  }

  void _follow(StreamSubscription<void> subscription) =>
      ref.onDispose(() => unawaited(subscription.cancel()));

  List<HandRecord> _read() {
    final items = readJsonObject(_store, storeKey)?['hands'];
    if (items is! List) return const [];
    final hands = <HandRecord>[];
    for (final item in items) {
      try {
        hands.add(HandRecord.fromJson(item));
      } on FormatException {
        // Main illisible : les autres restent.
      }
    }
    return List.unmodifiable(hands);
  }

  void _add(HandRecord hand) {
    final known = state.any((h) => h.sameHand(hand));
    // Après une reconnexion, la version complète déjà gardée est meilleure.
    if (known && hand.partial) return;
    final next = known
        ? [for (final h in state) h.sameHand(hand) ? hand : h]
        : [hand, ...state.take(maxHands - 1)];
    state = List.unmodifiable(next);
    unawaited(
      _store.write(
        storeKey,
        jsonEncode({
          'hands': [for (final h in next) h.toJson()],
        }),
      ),
    );
  }

  /// Efface tout l'historique.
  Future<void> clear() {
    state = const [];
    return _store.remove(storeKey);
  }
}
