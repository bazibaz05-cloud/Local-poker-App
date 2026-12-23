import '../util/json_fields.dart';

/// Types d'événements publics transportés dans `TABLE_STATE`.
///
/// Ils servent à déclencher animations et sons ; l'état qui fait foi reste
/// l'instantané.
enum TableEventType {
  /// Début d'une main (bouton, blinds).
  handStart('HAND_START'),

  /// Nouveau niveau de blinds appliqué à cette main.
  levelUp('LEVEL_UP'),

  /// Le minuteur de niveau est écoulé : le niveau suivant s'appliquera à la
  /// prochaine main.
  levelNext('LEVEL_NEXT'),

  /// Blind postée.
  blinds('BLINDS'),

  /// Distribution des cartes privées (ordre des sièges).
  deal('DEAL'),

  /// Un joueur se couche.
  fold('FOLD'),

  /// Un joueur parle (check).
  check('CHECK'),

  /// Un joueur suit.
  call('CALL'),

  /// Un joueur mise.
  bet('BET'),

  /// Un joueur relance.
  raise('RAISE'),

  /// Mise non suivie rendue.
  uncalled('RETURN'),

  /// Les mises du tour vont au pot.
  collect('COLLECT'),

  /// Cartes montrées (abattage, ou tapis avant la fin).
  reveal('REVEAL'),

  /// Un joueur choisit de montrer ses cartes après la main.
  show('SHOW'),

  /// Cartes communes retournées.
  board('BOARD'),

  /// Mains évaluées à l'abattage.
  showdown('SHOWDOWN'),

  /// Pot attribué.
  award('AWARD'),

  /// Fin de la main.
  handEnd('HAND_END'),

  /// Joueur éliminé.
  eliminated('ELIMINATED'),

  /// Les jetons d'un joueur exclu sont partagés entre les autres.
  chipsShared('CHIPS_SHARED'),

  /// Un joueur éliminé revient avec de nouveaux jetons.
  rebuy('REBUY'),

  /// L'hôte a refusé une nouvelle chance.
  rebuyRefused('REBUY_REFUSED'),

  /// Fin de la partie.
  gameOver('GAME_OVER'),

  /// Partie mise en pause par l'hôte.
  pause('PAUSE'),

  /// Reprise après une pause.
  resume('RESUME'),

  /// Temps écoulé : action automatique.
  timeout('TIMEOUT'),

  /// La banque de temps du joueur s'enclenche.
  timeBank('TIME_BANK'),

  /// Joueur marqué absent.
  absent('ABSENT'),

  /// Joueur de retour.
  back('BACK'),

  /// Joueur déconnecté.
  disconnected('DISCONNECTED'),

  /// Joueur reconnecté.
  reconnected('RECONNECTED');

  const TableEventType(this.wire);

  /// Nom de transport.
  final String wire;

  static final Map<String, TableEventType> _byWire = {
    for (final t in values) t.wire: t,
  };

  /// Type correspondant, ou `null` s'il est inconnu (événement d'une
  /// version plus récente, ignoré).
  static TableEventType? tryFromWire(String wire) => _byWire[wire];
}

/// Événement public : un type et des champs propres au type.
final class TableEvent {
  /// Crée un événement.
  const TableEvent(this.type, [this.data = const {}]);

  /// Lit un événement ; `null` si son type est inconnu.
  static TableEvent? tryFromJson(Object? item) {
    final json = jsonItem(item);
    final type = TableEventType.tryFromWire(json.reqString('t', maxLength: 32));
    if (type == null) return null;
    return TableEvent(type, Map.unmodifiable({...json}..remove('t')));
  }

  /// Type de l'événement.
  final TableEventType type;

  /// Champs (siège, montant, cartes…).
  final JsonMap data;

  /// Siège concerné, s'il y en a un.
  int? get seat => switch (data['seat']) {
    final int s => s,
    _ => null,
  };

  /// Parts d'un pot ou d'un partage (vide pour les autres événements).
  List<({int seat, int amount})> get shares => [
    if (data['shares'] case final List<Object?> items)
      for (final item in items)
        if (item case {'seat': final int seat, 'amount': final int amount})
          (seat: seat, amount: amount),
  ];

  /// Représentation JSON.
  JsonMap toJson() => {'t': type.wire, ...data};

  @override
  String toString() => 'TableEvent(${type.wire}, $data)';
}
