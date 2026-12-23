import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import '../../platform/browser_page_web.dart';

/// Lecture en cours.
final class BrowserSound {
  BrowserSound._(this._source, this._gain);

  final web.AudioBufferSourceNode _source;
  final web.GainNode _gain;

  /// Change le volume (0 à 1).
  set volume(double value) => _gain.gain.value = value;

  /// Arrête la lecture.
  void stop() => _source.stop();
}

/// Moteur audio du navigateur : un seul contexte pour toute l'appli.
final class BrowserAudio {
  BrowserAudio._() {
    onUserGesture(() {
      if (_context.state != 'running') {
        unawaited(
          _context.resume().toDart.then((_) {}, onError: (Object _) {}),
        );
      }
    });
  }

  /// Moteur partagé.
  static final BrowserAudio instance = BrowserAudio._();

  final web.AudioContext _context = web.AudioContext();
  final Map<String, Future<web.AudioBuffer>> _buffers = {};

  Future<web.AudioBuffer> _buffer(String asset) =>
      _buffers[asset] ??= () async {
        try {
          final data = await rootBundle.load('assets/$asset');
          // Copie : le décodage vide le tampon qu'on lui donne.
          final bytes = Uint8List.fromList(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          return await _context.decodeAudioData(bytes.buffer.toJS).toDart;
        } on Object {
          // Le prochain essai recharge le fichier.
          unawaited(_buffers.remove(asset));
          rethrow;
        }
      }();

  /// Charge un fichier de `assets/`.
  Future<void> load(String asset) => _buffer(asset);

  /// Joue un fichier de `assets/` ; `null` tant que le navigateur attend un
  /// geste, sauf en boucle : la musique part alors au premier geste.
  Future<BrowserSound?> play(
    String asset, {
    required double volume,
    bool loop = false,
    double speed = 1,
  }) async {
    final buffer = await _buffer(asset);
    // Un bruit lancé dans un contexte en veille sortirait bien plus tard.
    if (_context.state != 'running' && !loop) return null;
    final gain = _context.createGain()..gain.value = volume;
    final source = _context.createBufferSource()
      ..buffer = buffer
      ..loop = loop
      ..playbackRate.value = speed;
    source.connect(gain);
    gain.connect(_context.destination);
    source.start();
    return BrowserSound._(source, gain);
  }
}
