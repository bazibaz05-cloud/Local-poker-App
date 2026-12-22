import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/table/designs/realistic/room_sound.dart';
import '../settings/settings_controller.dart';
import 'sound_service.dart';

/// Sons du design réaliste, avec les lecteurs du téléphone.
final class SaloonAudio implements RoomAudio {
  /// Crée le lecteur ; [volume] lit le volume au moment de jouer (`null` :
  /// son coupé).
  SaloonAudio(this.volume);

  /// Volume réglé, ou `null` si le son est coupé.
  final double? Function() volume;

  /// Quelques lecteurs réutilisés à tour de rôle pour les bruits.
  static const _voices = 5;

  final List<AudioPlayer> _players = [];
  int _next = 0;
  AudioPlayer? _musicPlayer;
  RoomMusic? _music;
  double _speed = 1;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  Future<void> _safely(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      // Pas de son plutôt qu'une erreur.
      debugPrint('Salon : son impossible ($e)');
    }
  }

  AudioPlayer _player() {
    final player = AudioPlayer();
    unawaited(
      _safely(() => player.setAudioContext(PoolSoundPlayer.audioContext)),
    );
    return player;
  }

  @override
  void play(RoomSound sound, {double volume = 1}) {
    final level = this.volume();
    if (level == null || _disposed || volume <= 0) return;
    if (_players.length < _voices) _players.add(_player());
    final player = _players[_next++ % _players.length];
    unawaited(
      _safely(
        () => player.play(
          AssetSource('sounds/${sound.file}'),
          volume: (level * volume).clamp(0, 1),
        ),
      ),
    );
  }

  @override
  void music(RoomMusic? music, {double speed = 1}) {
    if (_disposed || music == _music && speed == _speed) return;
    _music = music;
    _speed = speed;
    // À la suite : un arrêt ne doit pas doubler le départ suivant.
    _queue = _queue.then(
      (_) => _safely(() async {
        if (_disposed) return;
        final level = volume();
        if (music != _music) return;
        final player = _musicPlayer ??= _player();
        await player.stop();
        if (music == null || level == null) return;
        await player.setReleaseMode(
          music.loop ? ReleaseMode.loop : ReleaseMode.stop,
        );
        await player.play(
          AssetSource('sounds/${music.file}'),
          volume: level * 0.8,
        );
        if (speed != 1) await player.setPlaybackRate(speed);
      }),
    );
  }

  /// Libère les lecteurs.
  void dispose() {
    _disposed = true;
    for (final p in [..._players, ?_musicPlayer]) {
      unawaited(_safely(p.dispose));
    }
  }
}

/// Lecteur des sons du design réaliste.
final saloonAudioProvider = Provider.autoDispose<RoomAudio>((ref) {
  final audio = SaloonAudio(
    () => effectiveVolume(
      ref.read(settingsProvider),
      ref.read(ringerModeProvider),
    ),
  );
  ref.onDispose(audio.dispose);
  return audio;
});
