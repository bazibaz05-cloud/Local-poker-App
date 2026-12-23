import '../textes.dart';

/// Familles de sons que le joueur peut couper une à une.
enum SoundKind {
  /// Radio du saloon.
  radio(Textes.soundRadio, Textes.soundRadioHint),

  /// Musique des créatures du saloon.
  creatures(Textes.soundCreatures, Textes.soundCreaturesHint),

  /// Jetons et cartes.
  table(Textes.soundTable, Textes.soundTableHint),

  /// Dernières secondes de mon minuteur.
  timer(Textes.soundTimer, Textes.soundTimerHint),

  /// Gestes des joueurs.
  gestures(Textes.soundGestures, Textes.soundGesturesHint),

  /// Décor du saloon.
  room(Textes.soundRoom, Textes.soundRoomHint);

  const SoundKind(this.label, this.hint);

  /// Nom affiché.
  final String label;

  /// Ce qu'on y entend.
  final String hint;
}
