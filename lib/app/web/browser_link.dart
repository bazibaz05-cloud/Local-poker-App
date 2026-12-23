import 'package:flutter/foundation.dart';

import '../../network/network.dart';

/// Vrai si cette page web vient d'un hôte du réseau local : elle peut alors
/// ouvrir une connexion vers lui. Une page https n'en a pas le droit, elle ne
/// propose que la partie de démonstration.
bool get servedByHost => kIsWeb && Uri.base.isScheme('http');

/// Table désignée par l'adresse de la page (QR code « Navigateur »), ou
/// `null`.
JoinInfo? get browserJoinInfo {
  if (!servedByHost) return null;
  try {
    return JoinInfo.fromWebUri(Uri.base);
  } on FormatException {
    return null;
  }
}

/// Vrai si l'appli doit s'ouvrir sur l'entrée à la table du lien : [saved]
/// n'est pas une place à cette table.
bool opensOnJoin(SavedSession? saved) {
  final info = browserJoinInfo;
  return info != null && info.tableId != saved?.tableId;
}
