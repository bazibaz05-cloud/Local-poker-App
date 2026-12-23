import '../textes.dart';

/// Design de la table, choisi par chaque joueur sur son téléphone. Les
/// joueurs d'une même table peuvent en avoir de différents.
enum TableDesign {
  /// Table d'origine de l'appli, vue de dessus.
  classique(Textes.designClassic, Textes.designClassicHint),

  /// Juste les informations nécessaires, sans animation.
  minimaliste(Textes.designMinimal, Textes.designMinimalHint),

  /// Le minimaliste en pixel art, façon console de poche.
  console(Textes.designConsole, Textes.designConsoleHint),

  /// Combinaisons possibles et chances de gagner.
  debutant(Textes.designBeginner, Textes.designBeginnerHint),

  /// Combos allumés, petite aide et intuition, sans chiffres.
  debutantLight(Textes.designLight, Textes.designLightHint),

  /// Saloon en pixel art, vu par les yeux du joueur.
  realiste(Textes.designRealistic, Textes.designRealisticHint);

  const TableDesign(this.label, this.hint);

  /// Nom affiché.
  final String label;

  /// Description en une ligne.
  final String hint;

  /// Aide les débutants : l'hôte peut l'interdire à sa table.
  bool get helpsBeginners => this == debutant || this == debutantLight;

  /// Ce design, ou le minimaliste si la table l'interdit.
  TableDesign allowed({required bool beginnerDesigns}) =>
      helpsBeginners && !beginnerDesigns ? minimaliste : this;

  /// Réglages propres à ce design.
  List<DesignOption> get options => [
    for (final o in DesignOption.values)
      if (o.designs.contains(this)) o,
  ];
}

const _withAmounts = {
  TableDesign.minimaliste,
  TableDesign.console,
  TableDesign.debutant,
  TableDesign.debutantLight,
};

/// Réglage d'un design : une valeur parmi quelques choix, repérée par son
/// rang. Le premier choix est la valeur par défaut.
enum DesignOption {
  /// Couleurs du minimaliste.
  minimalTheme(
    {TableDesign.minimaliste},
    Textes.optionColors,
    ['Papier', 'Nuit', 'Dos de carte', 'Bordeaux'],
  ),

  /// Palette de la console de poche.
  consolePalette(
    {TableDesign.console},
    Textes.optionPalette,
    ['Prairie', 'Bonbon', 'Océan', 'Nuit'],
  ),

  /// Couleurs du débutant.
  beginnerTheme(
    {TableDesign.debutant},
    Textes.optionColors,
    ['Framboise', 'Lagon', 'Nuit', 'Craie'],
  ),

  /// Couleurs du débutant light.
  lightTheme(
    {TableDesign.debutantLight},
    Textes.optionColors,
    ['Soleil', 'Menthe', 'Corail', 'Nuit'],
  ),

  /// Écriture des chances.
  odds({TableDesign.debutant}, Textes.optionOdds, ['35 %', '1 sur 3']),

  /// Pif signale les tirages (quatre cartes sur cinq).
  draws({TableDesign.debutantLight}, Textes.optionDraws, Textes.noYes),

  /// Montants en jetons ou en grosses blinds.
  amounts(_withAmounts, Textes.optionAmounts, ['Jetons', 'Grosses blinds']),

  /// Cartes à deux ou quatre couleurs.
  suits(_withAmounts, Textes.optionSuits, ['2 couleurs', '4 couleurs']),

  /// Tapis du saloon.
  felt(
    {TableDesign.realiste},
    Textes.optionFelt,
    ['Rouge', 'Bleu', 'Vert', 'Prune'],
  ),

  /// Dos des cartes du saloon.
  cardBack(
    {TableDesign.realiste},
    Textes.optionCardBack,
    ['Pétrole', 'Corail', 'Violet', 'Encre'],
  ),

  /// Heure et saison derrière la fenêtre.
  mood({TableDesign.realiste}, Textes.optionMood, ['Hiver', 'Jour', 'Nuit']),

  /// Musique des créatures.
  music(
    {TableDesign.realiste},
    Textes.optionMusic,
    ['Style des sagas', 'Airs classiques', 'Aucune'],
  ),

  /// Effets du whisky.
  whisky({TableDesign.realiste}, Textes.optionWhisky, Textes.yesNo);

  const DesignOption(this.designs, this.label, this.choices);

  /// Designs concernés.
  final Set<TableDesign> designs;

  /// Nom affiché.
  final String label;

  /// Choix proposés, dans l'ordre.
  final List<String> choices;
}

/// Choix du joueur pour les [DesignOption] (immuable). Seules les valeurs
/// différentes du premier choix sont gardées.
final class DesignChoices {
  /// Crée les choix.
  const DesignChoices([this._values = const {}]);

  /// Lit les choix enregistrés ; ce qui est inconnu ou hors limites est
  /// ignoré.
  factory DesignChoices.fromJson(Object? json) {
    var result = const DesignChoices();
    if (json is! Map) return result;
    for (final option in DesignOption.values) {
      final value = json[option.name];
      if (value is int) result = result.withChoice(option, value);
    }
    return result;
  }

  final Map<DesignOption, int> _values;

  /// Rang du choix fait pour [option].
  int operator [](DesignOption option) => _values[option] ?? 0;

  /// Copie avec un autre choix pour [option].
  DesignChoices withChoice(DesignOption option, int index) {
    if (index < 0 || index >= option.choices.length) return this;
    final next = {..._values, option: index};
    if (index == 0) next.remove(option);
    return DesignChoices(Map.unmodifiable(next));
  }

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    for (final MapEntry(:key, :value) in _values.entries) key.name: value,
  };

  @override
  bool operator ==(Object other) =>
      other is DesignChoices &&
      other._values.length == _values.length &&
      _values.entries.every((e) => other._values[e.key] == e.value);

  @override
  int get hashCode => Object.hashAllUnordered([
    for (final e in _values.entries) Object.hash(e.key, e.value),
  ]);
}
