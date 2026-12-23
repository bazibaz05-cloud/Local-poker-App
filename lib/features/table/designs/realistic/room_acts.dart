import '../../../../network/network.dart' show TableGesture;

/// Gestes de mes mains.
enum Gesture {
  /// Pouce levé.
  thumb('Pouce levé', 2.2, left: false),

  /// Saluer.
  wave('Saluer', 2.4, left: false),

  /// Tambouriner.
  drum('Tambouriner', 2.8, right: false),

  /// Rouler un jeton.
  chip('Rouler un jeton', 3.6, left: false),

  /// Applaudir.
  clap('Applaudir', 2.4),

  /// Taper du poing.
  fist('Taper du poing', 1.7, left: false);

  const Gesture(this.label, this.length, {this.left = true, this.right = true});

  /// Nom affiché.
  final String label;

  /// Durée, en secondes.
  final double length;

  /// Occupe la main gauche.
  final bool left;

  /// Occupe la main droite.
  final bool right;
}

/// Effet du dernier verre de whisky.
enum Buzz {
  /// Délire.
  wild(6.5),

  /// Tête qui tourne.
  spin(8),

  /// Rot.
  burp(3);

  const Buzz(this.length);

  /// Durée, en secondes.
  final double length;
}

/// Objets du décor qui répondent au toucher.
enum RoomObject {
  /// Fenêtre.
  window('Ouvrir la fenêtre'),

  /// Chat.
  cat('Caresser le chat'),

  /// Radio.
  radio('Changer la station de radio'),

  /// Coucou.
  cuckoo('Faire sortir le coucou'),

  /// Tableau.
  painting('Changer le tableau'),

  /// Bouteille.
  bottle('Faire tomber une bouteille'),

  /// Verre.
  glass('Boire le whisky'),

  /// Chandelier.
  chandelier('Pousser le chandelier'),

  /// Cigare.
  cigar('Fumer le cigare'),

  /// Tableau noir.
  slate('Lire le tableau des statistiques');

  const RoomObject(this.label);

  /// Ce que fait un toucher.
  final String label;
}

/// Mes jeux avec le décor, qui restent sur mon téléphone, et les gestes des
/// autres. Les instants sont en secondes sur l'horloge de la scène.
final class RoomActs {
  static const _never = -99.0;

  /// Durée d'une gorgée.
  static const sipLength = 2.1;

  /// Durée d'une bouffée.
  static const puffLength = 2.3;

  /// Fenêtre ouverte à.
  double window = _never;

  /// Chat caressé à.
  double cat = _never;

  /// Coucou sorti à.
  double cuckoo = _never;

  /// Tableau changé à.
  double paintedAt = _never;

  /// Tableau affiché (0 à 2).
  int painting = 0;

  /// Bouffée commencée à.
  double puff = _never;

  /// Bouffées restantes.
  int cigar = 5;

  /// Geste en cours.
  Gesture? gesture;

  /// Geste commencé à.
  double gestureAt = _never;

  /// Coup de poing à.
  double thump = _never;

  /// Gorgée commencée à.
  double sip = _never;

  /// Verres bus.
  int glasses = 0;

  /// Effet du dernier verre.
  Buzz? buzz;

  /// Effet commencé à.
  double buzzAt = _never;

  /// Station de radio (0 : éteinte).
  int radio = 0;

  /// Chandelier poussé à.
  double swing = _never;

  /// Bouteilles tombées : numéro → instant.
  final Map<int, double> broken = {};

  /// Dernier geste vu chez chaque adversaire : place → geste et instant.
  final Map<int, ({TableGesture gesture, double at})> seen = {};

  /// Objets déjà essayés : ils ne brillent plus.
  final Set<RoomObject> tried = {};

  /// Je suis en train de boire.
  bool sipping(double now) => now - sip < sipLength;

  /// Je suis en train de fumer.
  bool puffing(double now) => now - puff < puffLength;

  /// Force de l'effet [kind] (0 à 1).
  double strength(Buzz kind, double now) {
    if (buzz != kind) return 0;
    final e = now - buzzAt;
    if (e < 0 || e > kind.length) return 0;
    final up = e / 0.7;
    final down = (kind.length - e) / 1.3;
    final v = up < down ? up : down;
    return v > 1 ? 1 : v;
  }

  /// Geste visible à [now].
  Gesture? gestureOn(double now) {
    final g = gesture;
    return g != null && now - gestureAt < g.length ? g : null;
  }
}
