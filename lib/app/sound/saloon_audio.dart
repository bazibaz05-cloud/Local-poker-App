import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/table/designs/realistic/room_sound.dart';
import '../settings/settings_controller.dart';
import 'browser_audio.dart';
import 'sound_kind.dart';
import 'sound_service.dart';

/// Lecteur des sons du design réaliste, tenu à jour par les réglages.
abstract interface class SaloonPlayer implements RoomAudio {
  /// Le réglage du son a changé : la musique en cours suit tout de suite.
  void refresh();

  /// Libère les lecteurs.
  void dispose();
}

/// Sons du design réaliste, avec les lecteurs du téléphone.
final class SaloonAudio implements SaloonPlayer {
  /// Crée le lecteur ; [volume] lit le volume d'une famille de sons au
  /// moment de jouer (`null` : son coupé).
  SaloonAudio(this.volume);

  /// Volume réglé, ou `null` si le son est coupé.
  final double? Function(SoundKind kind) volume;

  /// Quelques lecteurs réutilisés à tour de rôle pour les bruits.
  static const _voices = 5;

  final List<AudioPlayer> _players = [];
  int _next = 0;
  AudioPlayer? _musicPlayer;
  RoomMusic? _music;

  /// Morceau lancé sur le lecteur (`null` : arrêté ou son coupé).
  RoomMusic? _playing;
  static const _musicLevel = 0.8;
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
    // Sans suivi de la position : il interrogerait le lecteur à chaque image,
    // pour rien, tant que la musique joue.
    final player = AudioPlayer()..positionUpdater = null;
    unawaited(
      _safely(() => player.setAudioContext(PoolSoundPlayer.audioContext)),
    );
    return player;
  }

  @override
  void play(RoomSound sound, {double volume = 1}) {
    final level = this.volume(sound.kind);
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
  void refresh() {
    if (_music != null) _start(_music, _speed);
  }

  @override
  void music(RoomMusic? music, {double speed = 1}) {
    if (music == _music && speed == _speed) return;
    _start(music, speed);
  }

  void _start(RoomMusic? music, double speed) {
    if (_disposed) return;
    _music = music;
    _speed = speed;
    // À la suite : un arrêt ne doit pas doubler le départ suivant.
    _queue = _queue.then(
      (_) => _safely(() async {
        if (_disposed) return;
        final level = music == null ? null : volume(music.kind);
        if (music != _music) return;
        final player = _musicPlayer ??= _player();
        if (music == _playing && level != null) {
          await player.setVolume(level * _musicLevel);
          return;
        }
        _playing = level == null ? null : music;
        await player.stop();
        if (music == null || level == null) return;
        try {
          await player.setReleaseMode(
            music.loop ? ReleaseMode.loop : ReleaseMode.stop,
          );
          await player.play(
            AssetSource('sounds/${music.file}'),
            volume: level * _musicLevel,
          );
          if (speed != 1) await player.setPlaybackRate(speed);
        } on Object {
          // Le prochain appel doit relancer le morceau.
          _playing = null;
          rethrow;
        }
      }),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    for (final p in [..._players, ?_musicPlayer]) {
      unawaited(_safely(p.dispose));
    }
  }
}

/// Sons du design réaliste dans un navigateur.
final class BrowserSaloonAudio implements SaloonPlayer {
  /// Crée le lecteur ; [volume] : voir [SaloonAudio.volume].
  BrowserSaloonAudio(this.volume);

  /// Volume réglé, ou `null` si le son est coupé.
  final double? Function(SoundKind kind) volume;

  RoomMusic? _music;
  double _speed = 1;
  BrowserSound? _playing;

  /// Numéro du dernier départ : un morceau chargé trop tard ne part pas.
  int _start = 0;
  bool _disposed = false;

  @override
  void play(RoomSound sound, {double volume = 1}) {
    final level = this.volume(sound.kind);
    if (level == null || _disposed || volume <= 0) return;
    unawaited(
      _open('sounds/${sound.file}', (level * volume).clamp(0, 1), false, 1),
    );
  }

  @override
  void music(RoomMusic? music, {double speed = 1}) {
    if (_disposed || music == _music && speed == _speed) return;
    _music = music;
    _speed = speed;
    unawaited(_restart());
  }

  Future<void> _restart() async {
    final start = ++_start;
    _playing?.stop();
    _playing = null;
    final music = _music;
    final level = music == null ? null : volume(music.kind);
    if (music == null || level == null) return;
    final sound = await _open(
      'sounds/${music.file}',
      level * SaloonAudio._musicLevel,
      music.loop,
      _speed,
    );
    if (start == _start) {
      _playing = sound;
      // Le prochain appel doit relancer le morceau.
      if (sound == null) _music = null;
    } else {
      sound?.stop();
    }
  }

  Future<BrowserSound?> _open(
    String asset,
    double volume,
    bool loop,
    double speed,
  ) async {
    try {
      return await BrowserAudio.instance.play(
        asset,
        volume: volume,
        loop: loop,
        speed: speed,
      );
    } on Object catch (e) {
      debugPrint('Salon : son impossible ($e)');
      return null;
    }
  }

  @override
  void refresh() {
    final music = _music;
    final level = music == null ? null : volume(music.kind);
    final playing = _playing;
    if (level != null && playing != null) {
      playing.volume = level * SaloonAudio._musicLevel;
    } else {
      unawaited(_restart());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _start++;
    _playing?.stop();
  }
}

/// Lecteur des sons du design réaliste.
final saloonAudioProvider = Provider.autoDispose<RoomAudio>((ref) {
  double? volume(SoundKind kind) => effectiveVolume(
    ref.read(settingsProvider),
    ref.read(ringerModeProvider),
    kind,
  );
  final SaloonPlayer audio = kIsWeb
      ? BrowserSaloonAudio(volume)
      : SaloonAudio(volume);
  ref
    ..listen(settingsProvider, (before, after) {
      if (before?.soundOn != after.soundOn ||
          before?.volume != after.volume ||
          before?.muteWithRinger != after.muteWithRinger ||
          !setEquals(before?.mutedSounds, after.mutedSounds)) {
        audio.refresh();
      }
    })
    ..listen(ringerModeProvider, (_, _) => audio.refresh())
    ..onDispose(audio.dispose);
  return audio;
});
