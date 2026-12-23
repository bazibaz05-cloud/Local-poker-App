/// Fichier de la version navigateur, tel que l'hôte l'envoie.
final class WebPageFile {
  /// Crée le fichier.
  const WebPageFile(this.bytes, {this.gzipped = false});

  /// Contenu, compressé si [gzipped].
  final List<int> bytes;

  /// Vrai si [bytes] est au format gzip.
  final bool gzipped;
}

/// Trouve un fichier de la page par son chemin (`main.dart.js`), ou `null`.
typedef WebPageLoader = Future<WebPageFile?> Function(String path);

/// Page d'accueil servie pour `/`.
const webPageIndex = 'index.html';

/// Type de contenu d'un fichier de la page, d'après son extension.
String webContentType(String path) => switch (path.split('.').last) {
  'html' => 'text/html; charset=utf-8',
  'js' => 'text/javascript; charset=utf-8',
  'json' => 'application/json; charset=utf-8',
  'wasm' => 'application/wasm',
  'png' => 'image/png',
  'ttf' => 'font/ttf',
  'otf' => 'font/otf',
  'wav' => 'audio/wav',
  'mp3' => 'audio/mpeg',
  'mp4' => 'video/mp4',
  _ => 'application/octet-stream',
};
