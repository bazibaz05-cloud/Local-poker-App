// Compile la version navigateur et la range dans assets/web/, d'où l'appli
// hôte la sert aux joueurs sans l'appli. À lancer avant de compiler l'appli
// Android, Windows ou Linux :
//
//   dart run tool/build_web.dart
import 'dart:io';

/// Variantes du moteur que la page ne charge pas (voir
/// web/flutter_bootstrap.js), et fichiers fournis par les assets de l'appli.
bool _skipped(String path) =>
    path.startsWith('canvaskit/') &&
        path != 'canvaskit/canvaskit.js' &&
        path != 'canvaskit/canvaskit.wasm' ||
    path.startsWith('assets/assets/') ||
    path.startsWith('.');

Future<void> main() async {
  final target = Directory('assets/web');
  // Sinon la page précédente serait compilée dans la nouvelle.
  for (final file in target.listSync().whereType<File>()) {
    if (file.path.endsWith('.gz')) file.deleteSync();
  }
  final build = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
      '--no-web-resources-cdn',
      '--no-wasm-dry-run',
    ],
    mode: ProcessStartMode.inheritStdio,
    runInShell: true,
  );
  final code = await build.exitCode;
  if (code != 0) exit(code);

  final root = Directory('build/web').absolute;
  var total = 0;
  for (final file in root.listSync(recursive: true).whereType<File>()) {
    final path = file.absolute.path
        .substring(root.path.length + 1)
        .replaceAll(r'\', '/');
    if (_skipped(path)) continue;
    final bytes = GZipCodec(level: 9).encode(file.readAsBytesSync());
    // Même nom que webAssetOf (lib/app/web/web_page_files.dart).
    File('${target.path}/${path.replaceAll('/', '__')}.gz')
        .writeAsBytesSync(bytes);
    total += bytes.length;
  }
  stdout.writeln(
    'Version navigateur : ${(total / 1e6).toStringAsFixed(1)} Mo '
    'dans ${target.path}.',
  );
}
