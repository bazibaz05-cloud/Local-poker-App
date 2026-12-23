import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Card;

import '../../../../app/settings/table_design.dart';
import '../../../../app/textes.dart';
import '../../../../network/network.dart' show TableGesture;
import '../design_model.dart';
import '../design_widgets.dart';
import 'director.dart';
import 'pixel_props.dart';
import 'room_acts.dart';
import 'room_scene.dart';
import 'room_sound.dart';
import 'saloon_stats.dart';
import 'scene_state.dart';
import 'stats_board.dart';

/// Ce que le design réaliste demande au téléphone : sons et statistiques.
/// Absent, il est muet et n'enregistre rien.
final class SaloonServices {
  /// Crée les services.
  const SaloonServices({
    this.audio,
    this.loadStats,
    this.saveStats,
    this.radioMuted = false,
  });

  /// Sons.
  final RoomAudio? audio;

  /// Lit les statistiques enregistrées.
  final Map<String, Object?>? Function()? loadStats;

  /// Enregistre les statistiques.
  final void Function(Map<String, Object?> json)? saveStats;

  /// La radio est coupée dans les réglages.
  final bool radioMuted;
}

/// Couleurs de la barre de commandes.
abstract final class SaloonColors {
  /// Fond.
  static const background = Color(0xFF142B2E);

  /// Barre.
  static const bar = Color(0xFF1D3D40);

  /// Trait sous la scène.
  static const edge = Color(0xFF0B1A1C);

  /// Bouton.
  static const button = Color(0xFF28524F);

  /// Bas d'un bouton.
  static const buttonEdge = Color(0xFF17383A);

  /// Texte.
  static const ink = Color(0xFFFBEED3);

  /// Texte discret.
  static const soft = Color(0xFFB9CFC4);

  /// Action principale.
  static const hot = Color(0xFFD9432F);

  /// Bas d'une action principale.
  static const hotEdge = Color(0xFF962D20);

  /// Texte de la barre.
  static const text = TextStyle(
    fontFamily: 'VT323',
    fontSize: 22,
    height: 1.1,
    color: ink,
  );
}

/// Design « réaliste » : un salon en pixel art vu de ma chaise, animé.
class RealisticDesign extends StatefulWidget {
  /// Crée le design.
  const RealisticDesign({
    required this.model,
    this.services = const SaloonServices(),
    super.key,
  });

  /// Modèle.
  final DesignModel model;

  /// Sons et statistiques.
  final SaloonServices services;

  @override
  State<RealisticDesign> createState() => _RealisticDesignState();
}

class _RealisticDesignState extends State<RealisticDesign>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _frameTime = 1 / 30;

  /// Rythme réduit quand les animations sont coupées.
  static const _calmFrameTime = 1 / 5;

  late final Ticker _ticker;
  late SceneDirector _director;
  late final SaloonStats _stats;
  final _acts = RoomActs();
  final _random = Random();
  final _damper = SoundDamper();
  final _screen = _Screen();
  final _timers = <Timer>{};
  RoomScene? _scene;

  /// Numéro du dernier geste vu, par siège.
  final _seenGestures = <int, int>{};
  Object? _sceneKey;

  /// Horloge de la scène, en secondes.
  double _now = 0;
  double _drawn = -1;

  /// Durée du dernier dessin, en secondes.
  double _cost = 0;
  final _watch = Stopwatch();
  bool _decoding = false;
  double _playedFor = 0;
  double _scale = 1;

  DesignModel get _model => widget.model;
  bool get _calm => _model.reducedMotion;
  int _choice(DesignOption o) => _model.choices[o];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _stats = SaloonStats(widget.services.loadStats?.call());
    _direct();
    // Les gestes d'avant mon arrivée ne sont pas rejoués.
    for (final MapEntry(:key, :value) in _model.ui.gestures.entries) {
      _seenGestures[key] = value.serial;
    }
    _ticker = createTicker(_tick);
    unawaited(_ticker.start());
  }

  Props _props() => Props(
    back: backColors[_choice(DesignOption.cardBack)],
    fourColors: _model.fourColors,
    denominations: [
      for (final c in _model.ui.config.chipSet.denominations) c.value,
    ],
  );

  void _direct() {
    _director = SceneDirector(_model, _props())
      ..onWin = (() => _sound(RoomSound.cash))
      ..onAbduction = _abduction;
    _director.state.history = _stats.current.history;
    _scene = null;
  }

  @override
  void didUpdateWidget(RealisticDesign old) {
    super.didUpdateWidget(old);
    final before = old.model;
    if (_stats.update(before.ui, _model.ui)) _save();
    final seats = SceneDirector.seatOrder(_model);
    if (seats.join(',') != _director.order.join(',')) {
      _direct();
      _acts.seen.clear();
    } else {
      _director.update(_model, _now);
      _director.state.history = _stats.current.history;
    }
    _watchGestures();
    if (_model.table.handNumber != before.table.handNumber) {
      _acts.broken.clear();
    }
    if (_model.looking != before.looking) {
      _sound(_model.looking ? RoomSound.lift : RoomSound.drop);
    }
    if (_model.sizing && before.sizing && _model.amount != before.amount) {
      _sound(RoomSound.chip);
    }
    _drawn = -1;
  }

  void _save() => widget.services.saveStats?.call(_stats.toJson());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tune();
    } else {
      widget.services.audio?.music(null);
      _saveTime();
    }
  }

  void _saveTime() {
    final seconds = _playedFor.floor();
    if (seconds <= 0) return;
    _playedFor -= seconds;
    _stats.add(Tally.seconds, seconds);
    _save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTime();
    widget.services.audio?.music(null);
    for (final t in _timers) {
      t.cancel();
    }
    _ticker.dispose();
    _screen.dispose();
    _stats.dispose();
    super.dispose();
  }

  // Images ------------------------------------------------------------------

  void _tick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6;
    // Sur un téléphone lent, le dessin prend au plus 40 % du temps : sinon les
    // sons et les touchers attendraient leur tour.
    final step = max(
      (_calm ? _calmFrameTime : _frameTime) - 0.004,
      min(_cost * 2.5, 0.5),
    );
    if (_drawn >= 0 && now - _now < step) return;
    final dt = min(0.1, now - _now);
    _now = now;
    if (!_model.ended && _model.me != null && !_model.table.paused) {
      _playedFor += dt;
    }
    final wasAbducting = _director.state.abduction != null;
    _director.advance(now, dt, _model.clock.value);
    if (wasAbducting && _director.state.abduction == null) _tune();
    _draw();
  }

  void _draw() {
    final scene = _scene;
    // Le téléphone n'a pas fini l'image d'avant : on saute celle-ci.
    if (scene == null || _decoding) return;
    _drawn = _now;
    final s = _director.state;
    _watch
      ..reset()
      ..start();
    scene.compose(s, _acts, _now, clock: DateTime.now());
    _watch.stop();
    _cost = _watch.elapsedMicroseconds / 1e6;
    final frame = scene.frame;
    final spin = _calm ? 0.0 : _acts.strength(Buzz.spin, _now);
    final e = _now - _acts.buzzAt;
    final effect = (
      shift: scene.shake(s, _acts, _now),
      angle: sin(e * 1.5) * 0.17 * spin,
      zoom: 1 + 0.3 * spin,
      ghost: sin(e * 1.1) * 0.06 * spin,
    );
    _decoding = true;
    ui.decodeImageFromPixels(
      frame.pixels.buffer.asUint8List(),
      frame.width,
      frame.height,
      ui.PixelFormat.rgba8888,
      (image) {
        _decoding = false;
        mounted ? _screen.show(image, effect) : image.dispose();
      },
    );
  }

  /// Taille de la scène : des pixels assez gros pour se voir, et de quoi
  /// loger tout le monde.
  void _fit(Size size) {
    final w = size.width;
    final h = size.height;
    if (w < 40 || h < 40) return;
    final portrait = h > w;
    final fit =
        min(w / (portrait ? 186 : 340), h / (portrait ? 318 : 216)) * 0.86;
    final scale = max(0.5, fit);
    final width = (w / scale).ceil();
    var height = (h / scale).ceil();
    if (portrait && height <= width) height = width + 1;
    _scale = scale;
    final look = (
      felt: _choice(DesignOption.felt),
      back: _choice(DesignOption.cardBack),
      mood: Mood.values[_choice(DesignOption.mood)],
      calm: _calm,
    );
    final key = (
      width,
      height,
      look,
      _model.fourColors,
      _director.order.length,
    );
    if (_scene != null && key == _sceneKey) return;
    _sceneKey = key;
    final props = _props();
    _director.props = props;
    _scene = RoomScene(
      RoomPlan(width, height, max(1, _director.order.length - 1)),
      look,
      props,
    );
    _drawn = -1;
  }

  // Sons --------------------------------------------------------------------

  void _sound(RoomSound sound, {double volume = 1}) {
    final audio = widget.services.audio;
    if (audio == null) return;
    final v = volume * _damper.volumeOf(sound, _now);
    if (v > 0) audio.play(sound, volume: v);
  }

  void _abduction(int place, Creature creature, double seconds) {
    if (place == 0) {
      _stats.takenAway(creature);
      _save();
    }
    final music = RoomMusic.of(creature, _choice(DesignOption.music));
    widget.services.audio?.music(
      music,
      speed: SceneDirector.abductionLength / seconds,
    );
  }

  /// Remet la musique de la radio.
  void _tune() => widget.services.audio?.music(
    _acts.radio == 0 ? null : RoomMusic.stations[_acts.radio - 1],
  );

  void _later(double seconds, VoidCallback action) {
    late final Timer timer;
    timer = Timer(Duration(milliseconds: (seconds * 1000).round()), () {
      _timers.remove(timer);
      if (mounted) action();
    });
    _timers.add(timer);
  }

  // Jeux avec le décor -------------------------------------------------------

  /// Adversaires qui peuvent réagir.
  List<int> get _audience => [
    for (var i = 1; i < _director.order.length; i++)
      if (!_director.state.poses[i].gone && _director.state.poses[i].peek < 0.1)
        i,
  ]..shuffle(_random);

  void _react(List<String> words, {double after = 0.5}) => _later(after, () {
    final who = _audience;
    if (who.isEmpty || _director.abducting) return;
    _director.chat(who.first, words[_random.nextInt(words.length)]);
  });

  void _touch(RoomObject object, {int? bottle}) {
    if (_director.abducting) return;
    final a = _acts;
    a.tried.add(object);
    _drawn = -1;
    switch (object) {
      case RoomObject.window:
        a
          ..window = _now
          ..swing = _now;
        _sound(RoomSound.wind);
      case RoomObject.cat:
        a.cat = _now;
        _sound(RoomSound.cat);
      case RoomObject.radio:
        a.radio = (a.radio + 1) % 3;
        _sound(RoomSound.click);
        _tune();
        _director.announce(
          a.radio == 0
              ? 'Radio coupée'
              : widget.services.radioMuted
              ? Textes.radioMuted
              : 'Radio : ${RoomMusic.stations[a.radio - 1].title}',
          length: 2,
        );
      case RoomObject.cuckoo:
        a.cuckoo = _now;
        _sound(RoomSound.cuckoo);
      case RoomObject.painting:
        a
          ..painting = (a.painting + 1) % 3
          ..paintedAt = _now;
        _sound(RoomSound.click);
      case RoomObject.bottle:
        final count = _scene?.backdrop.bottles.length ?? 0;
        final left = [
          for (var i = 0; i < count; i++)
            if (!a.broken.containsKey(i)) i,
        ];
        if (left.isEmpty) return;
        a.broken[bottle ?? left[_random.nextInt(left.length)]] = _now;
        _later(0.45, () => _sound(RoomSound.glass));
        _react(const ['Hé !', 'Doucement !', 'Mon whisky !']);
      case RoomObject.glass:
        _drink();
      case RoomObject.cigar:
        _smoke();
      case RoomObject.chandelier:
        a.swing = _now;
        _sound(RoomSound.chandelier);
        final blinds = _model.ui.blinds;
        final left = _director.state.levelLeft;
        _director.announce(
          [
            'Blindes ${_model.chips(blinds.smallBlind)}'
                '-${_model.chips(blinds.bigBlind)}',
            if (left.isNotEmpty) 'encore $left',
          ].join(' '),
          length: 2.2,
        );
      case RoomObject.slate:
        _sound(RoomSound.lift);
        unawaited(
          showStatsBoard(
            context,
            stats: _stats,
            model: _model,
            onClear: () {
              _stats.clear();
              _director.state.history = _stats.current.history;
              _save();
            },
          ),
        );
    }
  }

  void _drink() {
    final a = _acts;
    if (!_director.state.seated ||
        _now - a.sip < RoomActs.sipLength + 1.6 ||
        a.puffing(_now)) {
      return;
    }
    a
      ..gesture = null
      ..sip = _now;
    _model.commands.gesture(TableGesture.drink);
    _later(0.45, () => _sound(RoomSound.gulp));
    _later(RoomActs.sipLength, () {
      a.glasses++;
      _stats.add(Tally.whisky);
      _save();
      final kind = Buzz.values[(a.glasses - 1) % Buzz.values.length];
      _sound(switch (kind) {
        Buzz.wild => RoomSound.delirium,
        Buzz.spin => RoomSound.dizzy,
        Buzz.burp => RoomSound.burp,
      });
      if (kind == Buzz.burp) {
        a.swing = _now;
        _model.commands.gesture(TableGesture.burp);
      }
      // « Oui » est le premier choix de l'option.
      if (_choice(DesignOption.whisky) != 0) return;
      a
        ..buzz = kind
        ..buzzAt = _now;
    });
  }

  void _smoke() {
    final a = _acts;
    if (!_director.state.seated ||
        _now - a.puff < RoomActs.puffLength + 1.4 ||
        a.sipping(_now)) {
      return;
    }
    if (a.cigar <= 0) a.cigar = 5;
    a
      ..gesture = null
      ..puff = _now;
    _model.commands.gesture(TableGesture.smoke);
    _sound(RoomSound.lighter);
    _later(RoomActs.puffLength, () {
      a.cigar--;
      _stats.add(Tally.puffs);
      _save();
      _sound(RoomSound.exhale);
    });
  }

  void _gesture(Gesture k) {
    final a = _acts;
    if (!_director.state.seated ||
        _director.abducting ||
        a.gestureOn(_now) != null ||
        a.sipping(_now) ||
        a.puffing(_now)) {
      return;
    }
    final at = _now;
    a
      ..gesture = k
      ..gestureAt = at;
    _model.commands.gesture(TableGesture.values.byName(k.name));
    _gestureSounds(k, (seconds, action) {
      _later(seconds, () {
        if (a.gesture == k && a.gestureAt == at) action();
      });
    });
  }

  /// Bruits du geste [k], au bon moment.
  void _gestureSounds(
    Gesture k,
    void Function(double seconds, VoidCallback action) then, {
    double volume = 1,
  }) {
    void at(double seconds, RoomSound sound) =>
        then(seconds, () => _sound(sound, volume: volume));
    switch (k) {
      case Gesture.drum:
        for (var n = 0; n < 16; n++) {
          at(0.4 + (n ~/ 4) * 0.5 + (n % 4) * 0.085, RoomSound.tap);
        }
      case Gesture.clap:
        for (var n = 0; n < 6; n++) {
          at(0.42 + n * 0.27, RoomSound.clap);
        }
      case Gesture.chip:
        for (var n = 0; n < 7; n++) {
          at(0.6 + n * 0.38, RoomSound.chip);
        }
      case Gesture.fist:
        then(0.62, () => _acts.thump = _now);
        at(0.62, RoomSound.thump);
      case Gesture.thumb || Gesture.wave:
    }
  }

  // Gestes des autres --------------------------------------------------------

  /// Volume des bruits faits par les autres.
  static const _theirVolume = 0.6;

  /// Montre les gestes arrivés depuis la dernière mise à jour.
  void _watchGestures() {
    final gestures = _model.ui.gestures;
    for (final MapEntry(key: seat, value: g) in gestures.entries) {
      if (_seenGestures[seat] == g.serial) continue;
      _seenGestures[seat] = g.serial;
      final place = _director.order.indexOf(seat);
      if (place > 0) _seeGesture(place, g.gesture);
    }
  }

  void _seeGesture(int place, TableGesture gesture) {
    if (_director.state.poses[place].gone) return;
    final at = _now;
    _acts.seen[place] = (gesture: gesture, at: at);
    void then(double seconds, VoidCallback action) => _later(seconds, () {
      if (_acts.seen[place]?.at == at) action();
    });
    void sound(double seconds, RoomSound sound) =>
        then(seconds, () => _sound(sound, volume: _theirVolume));
    switch (gesture) {
      case TableGesture.smoke:
        sound(0, RoomSound.lighter);
        sound(RoomActs.puffLength, RoomSound.exhale);
      case TableGesture.drink:
        sound(0.45, RoomSound.gulp);
      case TableGesture.burp:
        sound(0, RoomSound.burp);
        if (!_director.abducting) _director.chat(place, 'Burp !');
      case _:
        _gestureSounds(
          Gesture.values.byName(gesture.name),
          then,
          volume: _theirVolume,
        );
    }
  }

  // Toucher -----------------------------------------------------------------

  bool get _canLook =>
      _model.ui.myCards != null &&
      _director.state.seated &&
      !_model.myCardsShown;

  void _down(PointerDownEvent event) {
    final scene = _scene;
    if (scene == null) return;
    final x = event.localPosition.dx / _scale;
    final y = event.localPosition.dy / _scale;
    if (_canLook && scene.onMyCards(x, y)) {
      _model.actions.look(looking: true);
      return;
    }
    if (_director.abducting) return;
    for (final t in scene.room.targets(_acts, seated: _director.state.seated)) {
      final b = t.box;
      if (x >= b.x - 3 &&
          x <= b.x + b.w + 3 &&
          y >= b.y - 3 &&
          y <= b.y + b.h + 3) {
        // Ouvrir un panneau pendant le toucher bloquerait le relâchement.
        scheduleMicrotask(() => _touch(t.object, bottle: t.bottle));
        return;
      }
    }
    if (_director.state.seated && scene.onMyHands(x, y)) {
      _gesture(Gesture.values[_random.nextInt(Gesture.values.length)]);
    }
  }

  void _up(PointerEvent _) {
    if (_model.looking) _model.actions.look(looking: false);
  }

  // Vue ---------------------------------------------------------------------

  String get _description {
    final m = _model;
    final board = m.table.board;
    return [
      for (final s in m.opponents)
        [
          s.pseudo,
          '${m.chips(s.stack)} jetons',
          m.noteOf(s),
        ].where((t) => t.isNotEmpty).join(', '),
      'Pot ${m.chips(m.table.potTotal)}',
      if (board.isNotEmpty) board.map((c) => c.labelFr).join(', '),
    ].join('. ');
  }

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
    style: SaloonColors.text,
    child: ColoredBox(
      color: SaloonColors.background,
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                _fit(constraints.biggest);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Semantics(
                      container: true,
                      label: _description,
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _down,
                        onPointerUp: _up,
                        onPointerCancel: _up,
                        child: ClipRect(
                          child: CustomPaint(
                            painter: _ScreenPainter(_screen, _scale),
                          ),
                        ),
                      ),
                    ),
                    _cards(constraints.biggest),
                    _top(),
                    DesignAnnouncer(model: _model),
                  ],
                );
              },
            ),
          ),
          _Bar(model: _model),
        ],
      ),
    ),
  );

  /// Mes cartes pour les lecteurs d'écran ; le toucher passe à la scène.
  Widget _cards(Size size) {
    final cards = _model.ui.myCards;
    if (cards == null) return const SizedBox.shrink();
    final width = min(size.width, 124 * _scale);
    return Positioned(
      left: (size.width - width) / 2,
      width: width,
      bottom: 0,
      height: min(size.height, 70 * _scale),
      child: Semantics(
        button: true,
        label: _model.raised
            ? 'Vos cartes : ${cards.map((c) => c.labelFr).join(', ')}'
            : 'Vos cartes, cachées',
        hint: 'Maintenir pour voir',
        onTap: () => _model.actions.look(looking: !_model.looking),
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _top() => Positioned(
    left: 8,
    right: 2,
    top: 4,
    child: Row(
      children: [
        Flexible(
          child: ColoredBox(
            color: const Color(0xD9142B2E),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: ClockBuilder(
                model: _model,
                builder: (context, clock) =>
                    FitText(_plain(_model.headline(clock))),
              ),
            ),
          ),
        ),
        const Spacer(),
        ColoredBox(
          color: const Color(0xD9142B2E),
          child: Row(
            children: [
              if (_director.state.seated) _gestures(),
              DesignMenu(model: _model, color: SaloonColors.ink),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _gestures() => PopupMenuButton<VoidCallback>(
    tooltip: Textes.gestures,
    padding: EdgeInsets.zero,
    icon: const Icon(
      Icons.back_hand_outlined,
      color: SaloonColors.ink,
      size: 22,
    ),
    onSelected: (action) => action(),
    itemBuilder: (context) => [
      for (final g in Gesture.values)
        PopupMenuItem(value: () => _gesture(g), child: Text(g.label)),
      for (final o in RoomObject.values)
        PopupMenuItem(value: () => _touch(o), child: Text(o.label)),
    ],
  );
}

String _plain(String s) => SceneDirector.plainText(s);

/// Déformation de l'image entière.
typedef _Effect = ({int shift, double angle, double zoom, double ghost});

/// Dernière image prête à l'écran.
class _Screen extends ChangeNotifier {
  ui.Image? image;
  _Effect effect = (shift: 0, angle: 0, zoom: 1, ghost: 0);

  void show(ui.Image next, _Effect e) {
    image?.dispose();
    image = next;
    effect = e;
    notifyListeners();
  }

  @override
  void dispose() {
    image?.dispose();
    image = null;
    super.dispose();
  }
}

class _ScreenPainter extends CustomPainter {
  _ScreenPainter(this.screen, this.scale) : super(repaint: screen);

  final _Screen screen;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final image = screen.image;
    if (image == null) return;
    final e = screen.effect;
    final source = Offset.zero & Size(image.width + 0.0, image.height + 0.0);
    final target = Offset.zero & (source.size * scale);
    final paint = Paint()..filterQuality = FilterQuality.none;
    void draw(double angle, double zoom, double opacity) {
      canvas
        ..save()
        ..translate(size.width / 2, size.height / 2)
        ..rotate(angle)
        ..scale(zoom)
        ..translate(-size.width / 2, -size.height / 2 + e.shift * scale)
        ..drawImageRect(
          image,
          source,
          target,
          paint..color = Color.fromRGBO(0, 0, 0, opacity),
        )
        ..restore();
    }

    draw(e.angle, e.zoom, 1);
    if (e.zoom > 1.001) {
      draw(e.angle + e.ghost, e.zoom * 1.03, 0.38 * min(1, (e.zoom - 1) / 0.3));
    }
  }

  @override
  bool shouldRepaint(_ScreenPainter old) =>
      old.screen != screen || old.scale != scale;
}

/// Barre de commandes sous la scène.
class _Bar extends StatelessWidget {
  const _Bar({required this.model});

  final DesignModel model;

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    final buttons = model.buttons;
    final sizing = model.sizing && model.request != null;
    final height = landscape ? 42.0 : 50.0;
    final actions = SizedBox(
      height: height,
      child: buttons.isEmpty
          ? Center(child: _status())
          : Row(
              children: [
                for (final (i, b) in buttons.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    flex: b.wide ? 2 : 1,
                    child: _SaloonButton(
                      label: _plain(b.label),
                      hot: b.role == ButtonRole.primary,
                      onTap: b.onTap,
                    ),
                  ),
                ],
              ],
            ),
    );
    // La place du curseur reste réservée : la scène garde sa taille.
    final sizer = SizedBox(
      height: height,
      child: sizing
          ? Row(
              children: [
                Expanded(
                  child: AmountSlider(
                    model: model,
                    color: SaloonColors.hot,
                    track: const Color(0xFF3A6464),
                  ),
                ),
                for (final p in amountPresets(model)) ...[
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 54,
                    child: _SaloonButton(label: p.label, onTap: p.onTap),
                  ),
                ],
              ],
            )
          : buttons.isEmpty
          ? null
          : Center(child: _status()),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: SaloonColors.bar,
        border: Border(top: BorderSide(color: SaloonColors.edge, width: 3)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(10, landscape ? 4 : 6, 10, 6),
        child: landscape
            ? Row(
                children: [
                  Expanded(flex: 5, child: sizer),
                  const SizedBox(width: 10),
                  Expanded(flex: 6, child: actions),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [sizer, const SizedBox(height: 6), actions],
              ),
      ),
    );
  }

  Widget _status() {
    final m = model;
    if (m.showChoice == ShowChoice.asking) {
      return ClockBuilder(
        model: m,
        builder: (context, clock) =>
            FitText('Montrer vos cartes ? ${clock.showSeconds ?? ''}'),
      );
    }
    if (m.request == null) {
      return FitText(
        _plain(m.waitingText),
        style: const TextStyle(color: SaloonColors.soft),
      );
    }
    return ClockBuilder(
      model: m,
      builder: (context, clock) => FitText(
        [
          Textes.yourTurn,
          if (clock.turnSeconds case final s?) '$s s',
          if (clock.bank) Textes.timeBank,
        ].join(' · '),
      ),
    );
  }
}

class _SaloonButton extends StatelessWidget {
  const _SaloonButton({
    required this.label,
    required this.onTap,
    this.hot = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: hot ? SaloonColors.hot : SaloonColors.button,
      child: InkWell(
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          onTap();
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: hot ? SaloonColors.hotEdge : SaloonColors.buttonEdge,
                width: 3,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: FitText(
                label,
                style: SaloonColors.text.copyWith(
                  color: hot ? Colors.white : SaloonColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
