import 'dart:io';

import 'package:flutter/services.dart';

/// Charge les vraies polices de l'appli : sans elles, chaque lettre est un
/// carré et les largeurs ne veulent rien dire.
Future<void> loadAppFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  final material =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  final families = <String, List<String>>{
    for (final f in ['Roboto', 'FlutterTest'])
      f: [
        for (final w in ['Regular', 'Medium', 'Bold'])
          '$material/Roboto-$w.ttf',
      ],
    'MaterialIcons': ['$material/MaterialIcons-Regular.otf'],
  };
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.ttf')) continue;
    families.putIfAbsent(name.split('-').first, () => []).add(f.path);
  }
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    files.map(file).forEach(loader.addFont);
    await loader.load();
  }
}
