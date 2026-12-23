/// Sons dans un navigateur. `audioplayers` y ouvre un contexte audio par
/// lecteur, ce que Safari sur iPhone limite et garde muet ; ici, un seul
/// contexte, réveillé au premier geste.
library;

export 'browser_audio_io.dart'
    if (dart.library.js_interop) 'browser_audio_web.dart';
