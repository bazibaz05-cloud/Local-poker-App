import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

/// Espace fine insécable, séparateur des milliers en français.
const _thinSpace = '\u202F';

/// Montant en jetons, avec séparateur des milliers (« 12 500 »).
String formatChips(int amount) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer(negative ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(_thinSpace);
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Blinds au format « 50/100 ».
String formatBlinds(BlindLevel level) =>
    '${formatChips(level.smallBlind)}/${formatChips(level.bigBlind)}';

/// Durée au format « 04:12 » (ou « 1:04:12 » au-delà d'une heure).
String formatClock(int milliseconds) {
  final total = (max(0, milliseconds) / 1000).ceil();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// Durée courte en français (« 30 s », « 2 min », « 1 min 30 »).
String formatDuration(Duration d) {
  final seconds = d.inSeconds;
  if (seconds < 60) return '$seconds s';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '$m min' : '$m min ${s.toString().padLeft(2, '0')}';
}

/// Initiales d'un pseudo pour l'avatar (« JD » pour « Jean-Do »).
String initialsOf(String pseudo) {
  final words = pseudo
      .trim()
      .split(RegExp(r'[\s_\-.]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  String first(String w) => String.fromCharCodes(w.runes.take(1)).toUpperCase();
  if (words.length == 1) {
    final runes = words.first.runes.toList();
    return String.fromCharCodes(runes.take(2)).toUpperCase();
  }
  return first(words[0]) + first(words[1]);
}
