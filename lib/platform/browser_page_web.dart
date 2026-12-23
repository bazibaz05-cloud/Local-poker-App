import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Gestes après lesquels un navigateur accepte de lancer un son ou une vidéo.
const _gestures = ['pointerup', 'touchend', 'click', 'keydown'];

/// Appelle [action] à chaque geste de l'utilisateur, avant l'appli.
void onUserGesture(void Function() action) {
  final listener = ((web.Event _) => action()).toJS;
  for (final type in _gestures) {
    web.window.addEventListener(
      type,
      listener,
      web.AddEventListenerOptions(capture: true, passive: true),
    );
  }
}

/// Garde l'écran allumé, ou rend la main au système.
///
/// L'API de verrouillage d'écran est réservée aux pages https, et l'hôte
/// sert la sienne en http : on lit une petite vidéo muette en boucle, qui a le
/// même effet. Elle ne peut démarrer qu'au premier geste.
void keepPageAwake(bool on) {
  _awake = on;
  if (on) {
    _play();
  } else {
    _video?.pause();
  }
}

bool _awake = false;
web.HTMLVideoElement? _video;

void _play() {
  if (!_awake) return;
  var video = _video;
  if (video == null) {
    video = _video = web.HTMLVideoElement()
      ..loop = true
      ..setAttribute('playsinline', '')
      ..setAttribute('aria-hidden', 'true')
      ..style.cssText =
          'position:fixed;width:1px;height:1px;opacity:0.01;'
          'pointer-events:none';
    web.document.body?.append(video);
    onUserGesture(_play);
    unawaited(_load(video));
  }
  if (!video.paused || video.src.isEmpty) return;
  unawaited(video.play().toDart.then((_) {}, onError: (Object _) {}));
}

/// Donne la vidéo à lire depuis la mémoire : Safari exige sinon un serveur qui
/// envoie les fichiers par morceaux.
Future<void> _load(web.HTMLVideoElement video) async {
  try {
    final response = await web.window.fetch('veille.mp4'.toJS).toDart;
    if (!response.ok) return;
    final data = await response.arrayBuffer().toDart;
    final blob = web.Blob([data].toJS, web.BlobPropertyBag(type: 'video/mp4'));
    video.src = web.URL.createObjectURL(blob);
    _play();
  } on Object {
    // Sans elle, l'écran s'éteint selon les réglages du téléphone.
  }
}

/// Fait vibrer le téléphone selon [pattern] (vibration, pause, vibration…, en
/// millisecondes). Safari ne le permet pas.
void vibratePage(List<int> pattern) {
  try {
    web.window.navigator.vibrate([for (final ms in pattern) ms.toJS].toJS);
  } on Object {
    // Le navigateur ne sait pas vibrer.
  }
}
