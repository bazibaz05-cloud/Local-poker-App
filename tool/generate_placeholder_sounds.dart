// Génère les sons de remplacement de `assets/sounds/` : bips et bruits brefs
// synthétisés en Dart pur, sans rien télécharger.
//
//   dart run tool/generate_placeholder_sounds.dart [dossier]
//
// Format : WAV PCM 16 bits, mono, 44,1 kHz. Le hasard est à graine fixe :
// deux exécutions produisent les mêmes fichiers. Remplacez librement ces
// fichiers par de vrais enregistrements de même nom.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const sampleRate = 44100;

/// Son en construction : échantillons flottants dans [-1, 1].
final class Track {
  Track(double seconds) : samples = Float64List((seconds * sampleRate).ceil());

  final Float64List samples;

  double get seconds => samples.length / sampleRate;

  /// Ajoute une sinusoïde amortie (attaque brève, décroissance
  /// exponentielle de constante [decay] secondes).
  void tone(
    double start,
    double frequency, {
    double gain = 0.5,
    double decay = 0.1,
    double attack = 0.002,
    double length = 1,
    double sweepTo = 0,
  }) {
    final from = (start * sampleRate).round();
    final count = (length * sampleRate).round();
    var phase = 0.0;
    for (var i = 0; i < count && from + i < samples.length; i++) {
      final t = i / sampleRate;
      final f = sweepTo == 0
          ? frequency
          : frequency + (sweepTo - frequency) * (t / length);
      phase += 2 * math.pi * f / sampleRate;
      final env = math.min(1, t / attack) * math.exp(-t / decay);
      samples[from + i] += gain * env * math.sin(phase);
    }
  }

  /// Ajoute un bruit filtré (passe-bas à un pôle, coefficient [smooth] entre
  /// 0 et 1 : plus il est grand, plus le son est sourd).
  void noise(
    double start,
    double length,
    math.Random random, {
    double gain = 0.4,
    double smooth = 0.5,
    double attack = 0.003,
    double decay = 0.05,
    double smoothTo = -1,
  }) {
    final from = (start * sampleRate).round();
    final count = (length * sampleRate).round();
    var last = 0.0;
    for (var i = 0; i < count && from + i < samples.length; i++) {
      final t = i / sampleRate;
      final a = smoothTo < 0
          ? smooth
          : smooth + (smoothTo - smooth) * (t / length);
      last = a * last + (1 - a) * (random.nextDouble() * 2 - 1);
      final env = math.min(1, t / attack) * math.exp(-t / decay);
      samples[from + i] += gain * env * last;
    }
  }

  /// Clic de jeton : bruit très bref et résonance aiguë.
  void chipClick(
    double start,
    double pitch,
    math.Random random, {
    double gain = 1,
  }) {
    noise(start, 0.012, random, gain: 0.5 * gain, smooth: 0.1, decay: 0.003);
    tone(start, pitch, gain: 0.35 * gain, decay: 0.025, length: 0.12);
    tone(start, pitch * 1.52, gain: 0.15 * gain, decay: 0.015, length: 0.08);
  }

  /// Fondu de fin et normalisation à [peak].
  Int16List render({double peak = 0.85}) {
    final fade = math.min(samples.length, (0.01 * sampleRate).round());
    for (var i = 0; i < fade; i++) {
      samples[samples.length - 1 - i] *= i / fade;
    }
    var max = 0.0;
    for (final s in samples) {
      max = math.max(max, s.abs());
    }
    final scale = max == 0 ? 0.0 : peak / max;
    return Int16List.fromList([
      for (final s in samples) (s * scale * 32767).round().clamp(-32768, 32767),
    ]);
  }
}

/// Fichier WAV PCM 16 bits mono.
Uint8List wav(Int16List pcm) {
  final data = pcm.buffer.asUint8List(pcm.offsetInBytes, pcm.lengthInBytes);
  final header = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + data.length, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, data.length, Endian.little);
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(data))
      .takeBytes();
}

/// Sons à produire : nom → recette.
Map<String, Track Function(math.Random random)> recipes = {
  'chip_place_1': (r) => Track(0.2)
    ..chipClick(0, 3100, r)
    ..chipClick(0.045, 3400, r, gain: 0.45),
  'chip_place_2': (r) => Track(0.22)
    ..chipClick(0, 2700, r)
    ..chipClick(0.06, 2950, r, gain: 0.4),
  'chip_place_3': (r) => Track(0.25)
    ..chipClick(0, 3600, r)
    ..chipClick(0.035, 3300, r, gain: 0.5)
    ..chipClick(0.09, 3500, r, gain: 0.25),
  'chips_stack': (r) {
    final t = Track(0.55);
    var at = 0.0;
    for (var i = 0; i < 7; i++) {
      t.chipClick(at, 2600 + r.nextDouble() * 1400, r, gain: 1 - i * 0.08);
      at += 0.045 + r.nextDouble() * 0.035;
    }
    return t;
  },
  'card_deal': (r) => Track(0.16)
    ..noise(
      0,
      0.16,
      r,
      gain: 0.6,
      smooth: 0.55,
      smoothTo: 0.85,
      attack: 0.03,
      decay: 0.05,
    ),
  'card_flip': (r) => Track(0.2)
    ..noise(0, 0.08, r, gain: 0.5, smooth: 0.4, attack: 0.01, decay: 0.03)
    ..noise(0.07, 0.05, r, gain: 0.7, smooth: 0.2, attack: 0.001, decay: 0.008)
    ..tone(0.07, 900, gain: 0.15, decay: 0.02, length: 0.06),
  'check_knock': (r) => Track(0.3)
    ..tone(0, 170, gain: 0.8, decay: 0.045, length: 0.12, sweepTo: 120)
    ..noise(0, 0.02, r, gain: 0.3, smooth: 0.7, decay: 0.006)
    ..tone(0.13, 165, gain: 0.7, decay: 0.045, length: 0.12, sweepTo: 115)
    ..noise(0.13, 0.02, r, gain: 0.25, smooth: 0.7, decay: 0.006),
  'fold': (r) => Track(0.35)
    ..noise(
      0,
      0.35,
      r,
      gain: 0.55,
      smooth: 0.3,
      smoothTo: 0.95,
      attack: 0.02,
      decay: 0.12,
    ),
  'all_in': (r) {
    final t = Track(0.75);
    for (final (i, f) in [220.0, 277.18, 329.63, 440.0].indexed) {
      t.tone(
        i * 0.06,
        f,
        gain: 0.3,
        decay: 0.35,
        attack: 0.02,
        length: 0.7,
        sweepTo: f * 1.5,
      );
    }
    for (var i = 0; i < 5; i++) {
      t.chipClick(0.02 + i * 0.05, 2800 + i * 150, r, gain: 0.5);
    }
    return t;
  },
  'pot_win': (r) {
    final t = Track(1.15);
    for (final (i, f) in [523.25, 659.25, 783.99, 1046.5].indexed) {
      t
        ..tone(i * 0.13, f, gain: 0.35, decay: 0.3, attack: 0.005, length: 0.9)
        ..tone(i * 0.13, f * 2, gain: 0.08, decay: 0.15, length: 0.5);
    }
    return t;
  },
  'timer_alert': (r) => Track(0.15)
    ..tone(0, 1046.5, gain: 0.6, decay: 0.2, attack: 0.004, length: 0.15)
    ..tone(0, 2093, gain: 0.12, decay: 0.08, length: 0.15),
  'level_up': (r) => Track(0.95)
    ..tone(0, 659.25, gain: 0.45, decay: 0.35, attack: 0.005, length: 0.5)
    ..tone(0.18, 880, gain: 0.45, decay: 0.45, attack: 0.005, length: 0.77)
    ..tone(0.18, 1318.5, gain: 0.1, decay: 0.2, length: 0.5),
};

void main(List<String> args) {
  final dir = Directory(args.isEmpty ? 'assets/sounds' : args.first)
    ..createSync(recursive: true);
  for (final (i, entry) in recipes.entries.indexed) {
    final track = entry.value(math.Random(1000 + i));
    final file = File('${dir.path}/${entry.key}.wav')
      ..writeAsBytesSync(wav(track.render()));
    stdout.writeln(
      '${file.path} : ${track.seconds.toStringAsFixed(2)} s, '
      '${file.lengthSync()} octets',
    );
  }
}
