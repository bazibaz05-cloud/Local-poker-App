import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/device_channel.dart';
import '../../platform/platform_providers.dart';
import '../settings/app_settings.dart';
import 'browser_audio.dart';
import 'sfx.dart';
import 'sound_kind.dart';

/// Lecture des fichiers son. Remplacée par un faux dans les tests.
abstract interface class SoundPlayer {
  /// Précharge les fichiers (noms sans extension).
  Future<void> preload(Iterable<String> files);

  /// Joue un fichier préchargé, au volume donné (0 à 1). Libère le lecteur
  /// après [maxDurationMs].
  void play(String file, double volume, {required int maxDurationMs});

  /// Libère les lecteurs.
  Future<void> dispose();
}

/// Lecteur `audioplayers` : un `AudioPool` préchargé par fichier, en mode
/// faible latence sur Android (PLAN §9.7).
final class PoolSoundPlayer implements SoundPlayer {
  /// Crée le lecteur.
  PoolSoundPlayer({bool? android})
    : _android = android ?? defaultTargetPlatform == TargetPlatform.android;

  final bool _android;
  final Map<String, AudioPool> _pools = {};
  final Set<Timer> _timers = {};
  var _disposed = false;

  /// Contexte audio : iOS « ambient » (respecte le bouton silencieux, se
  /// mélange à la musique) ; Android « jeu », sans prendre le focus audio.
  static AudioContext get audioContext => AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  @override
  Future<void> preload(Iterable<String> files) async {
    try {
      await AudioPlayer.global.setAudioContext(audioContext);
    } on Object catch (e) {
      debugPrint('Sons : contexte audio refusé ($e)');
    }
    for (final file in files) {
      if (_disposed || _pools.containsKey(file)) continue;
      try {
        _pools[file] = await AudioPool.create(
          source: AssetSource(Sfx.assetOf(file)),
          // Plusieurs jetons ou cartes peuvent se chevaucher.
          maxPlayers: file.startsWith('chip') || file == 'card_deal' ? 4 : 2,
          audioContext: audioContext,
          playerMode: _android ? PlayerMode.lowLatency : PlayerMode.mediaPlayer,
        );
      } on Object catch (e) {
        // Pas de son plutôt qu'une erreur (plateforme sans lecteur, tests).
        debugPrint('Sons : $file non chargé ($e)');
      }
    }
  }

  @override
  void play(String file, double volume, {required int maxDurationMs}) {
    final pool = _pools[file];
    if (pool == null || _disposed) return;
    unawaited(() async {
      try {
        final stop = await pool.start(volume: volume);
        // En faible latence, le lecteur ne signale pas la fin du son : on
        // le rend au pool après sa durée maximale.
        late final Timer timer;
        timer = Timer(Duration(milliseconds: maxDurationMs + 100), () {
          _timers.remove(timer);
          unawaited(stop().catchError((Object _) {}));
        });
        _timers.add(timer);
      } on Object catch (e) {
        debugPrint('Sons : lecture de $file impossible ($e)');
      }
    }());
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    for (final pool in _pools.values) {
      try {
        await pool.dispose();
      } on Object {
        // Déjà libéré.
      }
    }
    _pools.clear();
  }
}

/// Lecteur de la version navigateur.
final class BrowserSoundPlayer implements SoundPlayer {
  var _disposed = false;

  @override
  Future<void> preload(Iterable<String> files) async {
    for (final file in files) {
      try {
        await BrowserAudio.instance.load(Sfx.assetOf(file));
      } on Object catch (e) {
        debugPrint('Sons : $file non chargé ($e)');
      }
    }
  }

  @override
  void play(String file, double volume, {required int maxDurationMs}) {
    if (_disposed) return;
    unawaited(() async {
      try {
        await BrowserAudio.instance.play(Sfx.assetOf(file), volume: volume);
      } on Object catch (e) {
        debugPrint('Sons : lecture de $file impossible ($e)');
      }
    }());
  }

  @override
  Future<void> dispose() async => _disposed = true;
}

/// Lecteur muet (tests, captures).
final class SilentSoundPlayer implements SoundPlayer {
  /// Crée le lecteur.
  SilentSoundPlayer();

  /// Fichiers joués, dans l'ordre, avec leur volume.
  final List<(String, double)> played = [];

  @override
  Future<void> preload(Iterable<String> files) async {}

  @override
  void play(String file, double volume, {required int maxDurationMs}) =>
      played.add((file, volume));

  @override
  Future<void> dispose() async {}
}

/// Volume effectif d'un son, ou `null` s'il ne doit pas sortir sur ce
/// téléphone (fonction pure, testée). Comme dans un jeu, le mode silencieux
/// ou vibreur ne coupe rien, sauf si le joueur l'a demandé dans les réglages.
///
/// [kind] : famille du son, que le joueur peut avoir coupée.
double? effectiveVolume(
  AppSettings settings,
  RingerMode ringer, [
  SoundKind? kind,
]) {
  if (settings.mutedSounds.contains(kind)) return null;
  if (!settings.soundOn || settings.volume <= 0) return null;
  if (settings.muteWithRinger && ringer != RingerMode.normal) return null;
  return settings.volume.clamp(0.0, 1.0);
}

/// Joue les sons : variante tirée au hasard, petite variation de volume
/// pour les jetons.
final class SoundService {
  /// Crée le service.
  SoundService(this._player, {Random? random}) : _random = random ?? Random();

  final SoundPlayer _player;
  final Random _random;

  /// Précharge tous les sons (au lancement de l'appli).
  Future<void> preload() =>
      _player.preload([for (final s in Sfx.values) ...s.files]);

  /// Joue [sfx] au volume [volume] (0 à 1).
  void play(Sfx sfx, {required double volume}) {
    if (volume <= 0) return;
    final files = sfx.files;
    final file = files.length == 1
        ? files.single
        : files[_random.nextInt(files.length)];
    // Variation de ±8 % du volume des jetons, pour éviter la répétition.
    final jitter = sfx == Sfx.chipPlace
        ? 0.92 + _random.nextDouble() * 0.16
        : 1.0;
    _player.play(
      file,
      (volume * jitter).clamp(0.0, 1.0),
      maxDurationMs: sfx.maxDurationMs,
    );
  }
}

/// Lecteur de sons de l'appli.
final soundPlayerProvider = Provider<SoundPlayer>((ref) {
  final SoundPlayer player = kIsWeb ? BrowserSoundPlayer() : PoolSoundPlayer();
  ref.onDispose(() => unawaited(player.dispose()));
  return player;
});

/// Service de sons.
final soundServiceProvider = Provider<SoundService>(
  (ref) => SoundService(ref.watch(soundPlayerProvider)),
);

/// Mode de sonnerie du téléphone (Android ; toujours « normal » ailleurs).
final ringerModeProvider = NotifierProvider<RingerModeController, RingerMode>(
  RingerModeController.new,
);

/// Suit le mode de sonnerie : lu au démarrage, puis à chaque changement.
final class RingerModeController extends Notifier<RingerMode> {
  @override
  RingerMode build() {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return RingerMode.normal;
    }
    final device = ref.watch(deviceChannelProvider);
    final sub = device.ringerModeChanges.listen((mode) => state = mode);
    ref.onDispose(sub.cancel);
    unawaited(
      device.ringerMode().then((mode) {
        if (ref.mounted) state = mode;
      }),
    );
    return RingerMode.normal;
  }
}
