import '../../network/protocol/player_style.dart';

/// Couleurs `0xRRGGBB` et noms des choix de chaque [StylePart].
abstract final class StyleLooks {
  static const _skins = [
    0xE2A57E, 0xF2C5A2, 0xF6D8BC, 0xC98A5E, 0x9A6444, 0x6B4230, //
  ];

  static const _hairs = [
    0x33233A, 0x5F3B28, 0xB5652F, 0xE0B04A, 0xD9D4CC, 0xD8526B, //
    0x3F8F9A, 0x7A55B8,
  ];

  static const _outfits = [
    0x3B6F8A, 0xD99A3C, 0x5A6F8C, 0x3E4456, 0x4F8A6A, 0x7A4460, //
    0x8A4038, 0xC9475C, 0xE6D8B8, 0x6A4AA0,
  ];

  static const _backs = [
    0x1F6F78, 0xD9503F, 0x6A4AA0, 0x39404F, 0x2F7A4D, 0x2B5FA8, //
    0xC23A78, 0xB9772B,
  ];

  /// Le premier garde la marque propre à chaque valeur de jeton.
  static const _marks = [
    0xFDF3DC, 0xE8B84A, 0x3FB8B4, 0xE8709A, 0x8FC94F, 0x9A78E0, //
    0xE0523E, 0x1E2030,
  ];

  /// Couleurs de [part], `null` si ce n'est pas une couleur.
  static List<int>? colorsOf(StylePart part) => switch (part) {
    StylePart.skin => _skins,
    StylePart.hairColor => _hairs,
    StylePart.outfitColor => _outfits,
    StylePart.backColor => _backs,
    StylePart.chipColor => _marks,
    _ => null,
  };

  /// Couleur choisie dans [style] pour [part].
  static int color(PlayerStyle style, StylePart part) =>
      colorsOf(part)![style[part]];

  /// Couleur des marques des jetons, `null` pour celle de chaque valeur.
  static int? markOf(PlayerStyle style) => style[StylePart.chipColor] == 0
      ? null
      : color(style, StylePart.chipColor);

  /// Nom de [part].
  static String labelOf(StylePart part) => switch (part) {
    StylePart.skin => 'Peau',
    StylePart.hair => 'Coiffure',
    StylePart.hairColor => 'Couleur des cheveux',
    StylePart.beard => 'Barbe',
    StylePart.accessory => 'Accessoire',
    StylePart.hat => 'Chapeau',
    StylePart.outfit => 'Tenue',
    StylePart.outfitColor => 'Couleur de la tenue',
    StylePart.back => 'Motif du dos',
    StylePart.backColor => 'Couleur du dos',
    StylePart.chip => 'Motif des jetons',
    StylePart.chipColor => 'Couleur des marques',
  };

  /// Noms des choix de [part], dans l'ordre.
  static List<String> choicesOf(StylePart part) => switch (part) {
    StylePart.skin => const [
      'Mate', 'Claire', 'Très claire', 'Hâlée', 'Brune', 'Foncée', //
    ],
    StylePart.hair => const [
      'Courts', 'Bouclés', 'Mèche', 'Longs', 'Crête', 'Chignon', 'Afro', //
      'Chauve',
    ],
    StylePart.hairColor => const [
      'Noir', 'Brun', 'Roux', 'Blond', 'Gris', 'Rose', 'Turquoise', //
      'Violet',
    ],
    StylePart.beard => const ['Aucune', 'Moustache', 'Barbe', 'Bouc'],
    StylePart.accessory => const [
      'Aucun', 'Lunettes', 'Lunettes noires', 'Cache-œil', 'Boucles', //
    ],
    StylePart.hat => const [
      'Aucun', 'Casquette', 'Casque audio', 'Cow-boy', 'Haut-de-forme', //
      'Couronne', 'Bandana',
    ],
    StylePart.outfit => const [
      'Tee-shirt', 'Costume', 'Capuche', 'Pull', 'Hawaïenne', //
    ],
    StylePart.outfitColor => const [
      'Bleu', 'Ocre', 'Gris bleu', 'Anthracite', 'Vert', 'Prune', //
      'Brique', 'Rouge', 'Crème', 'Violet',
    ],
    StylePart.back => const [
      'Losanges', 'Damier', 'Rayures', 'Pois', 'Cœur', 'Étoile', 'Crâne', //
      'Chat',
    ],
    StylePart.backColor => const [
      'Pétrole', 'Corail', 'Violet', 'Encre', 'Vert', 'Bleu', 'Rose', //
      'Ocre',
    ],
    StylePart.chip => const [
      'Classique', 'Anneau', 'Damier', 'Étoile', 'Plein', //
    ],
    StylePart.chipColor => const [
      'Selon la valeur', 'Or', 'Turquoise', 'Rose', 'Vert', 'Violet', //
      'Rouge', 'Noir',
    ],
  };
}
