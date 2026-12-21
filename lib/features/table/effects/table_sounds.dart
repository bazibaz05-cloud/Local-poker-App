import '../../../app/settings/app_settings.dart';
import '../../../app/sound/sound_service.dart';
import '../../../platform/device_channel.dart';
import 'table_plan.dart';

/// Volume d'un son de la table sur ce téléphone, ou `null` s'il n'y sort
/// pas (fonction pure, testée) : réglages, mode silencieux d'Android et
/// répartition des sons (D8). En démonstration, tout sort ici ; à une
/// vraie table, les sons des bots de ce téléphone ([botSeats]) aussi.
double? cueVolume(
  SoundCue cue, {
  required AppSettings settings,
  required RingerMode ringer,
  required int? mySeat,
  required bool isHost,
  bool demo = false,
  Set<int> botSeats = const {},
}) {
  final volume = effectiveVolume(settings, ringer);
  if (volume == null) return null;
  final here = shouldPlay(
    cue,
    mySeat: mySeat,
    isHost: isHost,
    allSoundsHere: settings.allSoundsHere || demo,
    botSeats: botSeats,
  );
  return here ? volume : null;
}
