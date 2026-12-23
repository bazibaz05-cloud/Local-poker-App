import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../network/network.dart';

/// Nom, dans `assets/web/`, d'un fichier de la page. Un dossier d'assets ne
/// contient pas ses sous-dossiers : le chemin est aplati.
String webAssetOf(String path) => 'assets/web/${path.replaceAll('/', '__')}.gz';

/// Lit la version navigateur embarquée par `tool/build_web.dart`.
///
/// Les sons et les polices ne sont pas embarqués deux fois : ils viennent des
/// assets de cette appli.
WebPageLoader webPageFrom(AssetBundle bundle) => (path) async {
  final page = await _bytes(bundle, webAssetOf(path));
  if (page != null) return WebPageFile(page, gzipped: true);
  const shared = ['assets/assets/sounds/', 'assets/assets/fonts/'];
  if (!shared.any(path.startsWith)) return null;
  final asset = await _bytes(bundle, path.substring('assets/'.length));
  return asset == null ? null : WebPageFile(asset);
};

Future<Uint8List?> _bytes(AssetBundle bundle, String key) async {
  try {
    final data = await bundle.load(key);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } on Object {
    // Fichier absent.
    return null;
  }
}

/// Version navigateur, ou `null` si l'appli a été compilée sans elle.
final webPageProvider = FutureProvider<WebPageLoader?>((ref) async {
  final page = webPageFrom(rootBundle);
  return await page(webPageIndex) == null ? null : page;
});
