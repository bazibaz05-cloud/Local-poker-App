import 'dart:math';

import '../util/json_fields.dart';

/// Ce qu'un joueur personnalise : un choix parmi [count], repéré par son
/// rang. Le nom sert de clé sur le réseau ; les choix nouveaux s'ajoutent à la
/// fin.
enum StylePart {
  /// Peau.
  skin(6),

  /// Coiffure.
  hair(8),

  /// Couleur des cheveux et de la barbe.
  hairColor(8),

  /// Barbe et moustache.
  beard(4),

  /// Lunettes, cache-œil, boucles d'oreilles.
  accessory(5),

  /// Chapeau.
  hat(7),

  /// Tenue.
  outfit(5),

  /// Couleur de la tenue.
  outfitColor(10),

  /// Motif du dos des cartes.
  back(8),

  /// Couleur du dos des cartes.
  backColor(8),

  /// Motif des jetons.
  chip(5),

  /// Couleur des marques des jetons.
  chipColor(8);

  const StylePart(this.count);

  /// Nombre de choix.
  final int count;
}

/// Apparence d'un joueur : son personnage, le dos de ses cartes et ses
/// jetons (immuable). Tout ce qui n'est pas précisé garde le premier choix.
final class PlayerStyle {
  /// Crée l'apparence ; seuls les choix différents du premier sont gardés.
  const PlayerStyle([this._values = const {}]);

  /// Lit l'apparence. Ce qui est inconnu ou hors limites, par exemple venu
  /// d'une version plus récente, est ignoré.
  factory PlayerStyle.fromJson(JsonMap json) {
    final values = <StylePart, int>{};
    for (final part in StylePart.values) {
      final value = json[part.name];
      if (value is int && value > 0 && value < part.count) values[part] = value;
    }
    return PlayerStyle(Map.unmodifiable(values));
  }

  /// Tire une apparence au hasard.
  factory PlayerStyle.random(Random random) => PlayerStyle(
    Map.unmodifiable({
      for (final part in StylePart.values)
        if (random.nextInt(part.count) case final v when v > 0) part: v,
    }),
  );

  /// Apparence du siège [seat] quand son joueur n'a rien choisi.
  factory PlayerStyle.ofSeat(int seat) => _seats[seat % _seats.length];

  static const _seats = [
    PlayerStyle({
      StylePart.skin: 3,
      StylePart.hair: 1,
      StylePart.accessory: 4,
      StylePart.outfitColor: 1,
    }),
    PlayerStyle({
      StylePart.skin: 1,
      StylePart.hairColor: 4,
      StylePart.beard: 1,
      StylePart.hat: 1,
      StylePart.outfit: 1,
      StylePart.outfitColor: 2,
    }),
    PlayerStyle({
      StylePart.skin: 2,
      StylePart.hair: 2,
      StylePart.hairColor: 5,
      StylePart.hat: 2,
      StylePart.outfit: 2,
      StylePart.outfitColor: 3,
    }),
    PlayerStyle({
      StylePart.skin: 4,
      StylePart.beard: 2,
      StylePart.accessory: 1,
      StylePart.outfit: 3,
      StylePart.outfitColor: 4,
    }),
    PlayerStyle({
      StylePart.skin: 3,
      StylePart.hair: 2,
      StylePart.hairColor: 6,
      StylePart.outfit: 2,
      StylePart.outfitColor: 5,
    }),
    PlayerStyle({
      StylePart.skin: 1,
      StylePart.hair: 1,
      StylePart.hairColor: 2,
      StylePart.outfitColor: 7,
    }),
    PlayerStyle({
      StylePart.skin: 4,
      StylePart.beard: 1,
      StylePart.hat: 1,
      StylePart.outfit: 1,
      StylePart.outfitColor: 6,
    }),
    PlayerStyle({
      StylePart.skin: 5,
      StylePart.hair: 5,
      StylePart.outfit: 4,
      StylePart.outfitColor: 4,
    }),
  ];

  final Map<StylePart, int> _values;

  /// Rang du choix fait pour [part].
  int operator [](StylePart part) => _values[part] ?? 0;

  /// Copie avec un autre choix pour [part].
  PlayerStyle withChoice(StylePart part, int index) {
    if (index < 0 || index >= part.count) return this;
    final next = {..._values, part: index};
    if (index == 0) next.remove(part);
    return PlayerStyle(Map.unmodifiable(next));
  }

  /// Représentation JSON.
  JsonMap toJson() => {
    for (final MapEntry(:key, :value) in _values.entries) key.name: value,
  };

  @override
  bool operator ==(Object other) =>
      other is PlayerStyle &&
      StylePart.values.every((p) => other[p] == this[p]);

  @override
  int get hashCode =>
      Object.hashAll([for (final p in StylePart.values) this[p]]);
}

/// `SET_STYLE` (client → hôte) : mon apparence, ou `null` pour celle de mon
/// siège.
final class SetStylePayload {
  /// Crée le contenu.
  const SetStylePayload({required this.style});

  /// Lit le contenu.
  factory SetStylePayload.fromJson(JsonMap json) =>
      SetStylePayload(style: styleFromWire(json));

  /// Apparence choisie.
  final PlayerStyle? style;

  /// Représentation JSON.
  JsonMap toJson() => {'style': ?style?.toJson()};
}

/// Lit le champ facultatif `style` de [json].
PlayerStyle? styleFromWire(JsonMap json) {
  final style = json.optMap('style');
  return style == null ? null : PlayerStyle.fromJson(style);
}
