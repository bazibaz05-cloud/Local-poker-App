/// Ce que l'appli demande à la page web qui l'affiche (sans effet hors
/// navigateur).
library;

export 'browser_page_io.dart'
    if (dart.library.js_interop) 'browser_page_web.dart';
