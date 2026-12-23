import 'dart:math';

import 'backdrop.dart';
import 'creatures.dart';
import 'hero.dart';
import 'people.dart';
import 'people_gestures.dart';
import 'pixel_props.dart';
import 'raster.dart';
import 'room_acts.dart';
import 'room_props.dart';
import 'scene_state.dart';
import 'universes.dart';

/// Compose une image complète de la salle, du mur aux mains du joueur.
final class RoomScene {
  /// Prépare les calques fixes.
  RoomScene(this.plan, this.look, this.props)
    : frame = Raster(plan.width, plan.height),
      _wall = Raster(plan.width, plan.height),
      backdrop = Backdrop(plan, look),
      hero = Hero(plan, props),
      _creatures = CreatureArt(plan, props) {
    room = RoomProps(plan, backdrop);
    _order = [for (var i = 1; i < plan.chairs.length; i++) i]
      ..sort((a, b) => plan.chairs[a].y.compareTo(plan.chairs[b].y));
  }

  /// Placement.
  final RoomPlan plan;

  /// Couleurs et ambiance.
  final RoomLook look;

  /// Cartes et jetons.
  final Props props;

  /// Image composée.
  final Raster frame;

  /// Décor fixe.
  final Backdrop backdrop;

  /// Mes mains.
  final Hero hero;

  /// Objets du décor.
  late final RoomProps room;

  final Raster _wall;
  final CreatureArt _creatures;
  late final List<int> _order;
  (Creature, Raster)? _universe;

  /// Écart entre deux cartes communes.
  static const _gap = 2;

  /// Vrai si le point ([x], [y]) est sur mes cartes.
  bool onMyCards(num x, num y) =>
      y > plan.hero.y - 56 && (x - plan.cx).abs() < 62;

  /// Vrai si le point est sur l'une de mes mains.
  bool onMyHands(num x, num y) =>
      y > plan.hero.y - 26 && ((x - plan.cx).abs() - 62).abs() < 20;

  /// Secousse verticale de l'image, en pixels.
  int shake(SceneState s, RoomActs acts, double now) {
    if (look.calm) return 0;
    var v = sin(now * 60) * 2 * s.shake;
    if (s.abduction case final fx?) {
      if (fx.creature == Creature.rex) {
        for (final a in const [0.03, 0.1, 0.17]) {
          if (fx.t > a && fx.t < a + 0.03) v += sin(now * 70) * 3;
        }
      }
      if (fx.creature == Creature.worm && fx.t > 0.05 && fx.t < 0.5) {
        v += sin(now * 50) * 1.4;
      }
      if (fx.t > 0.235 && fx.t < 0.3) {
        v += sin(now * 65) * 5 * (1 - span(fx.t, 0.235, 0.3));
      }
    }
    final thump = now - acts.thump;
    if (thump > 0 && thump < 0.4) v += sin(thump * 70) * 4 * (1 - thump / 0.4);
    final burp = acts.strength(Buzz.burp, now);
    if (burp > 0) {
      v += sin(now * 47) * 3 * burp * clip(1.7 - (now - acts.buzzAt));
    }
    return px(v);
  }

  /// Dessine la salle dans [frame].
  void compose(
    SceneState s,
    RoomActs acts,
    double now, {
    required DateTime clock,
  }) {
    final g = frame;
    final calm = look.calm;
    final w = calm ? 0.0 : now;
    final fx = s.abduction;
    final mood = (
      now: now,
      calm: calm,
      music: acts.radio > 0,
      dizzy: acts.strength(Buzz.spin, now),
    );
    // Celui qu'on emporte n'est plus à table dès qu'il est attrapé.
    bool off(int i) => s.poses[i].gone || fx?.seat == i && fx!.t > 0.3;

    _wall.copy(backdrop.wall);
    if (look.mood == Mood.winter) drawSnow(_wall, plan, w);
    _creatures.drawOnWall(_wall, s, w);
    room.drawWall(_wall, s, acts, now, clock, calm: calm);
    if (fx == null || wallFall(fx.t) <= 0) {
      g.copy(_wall);
    } else {
      if (_universe?.$1 != fx.creature) {
        _universe = (fx.creature, paintUniverse(plan, fx.creature));
      }
      drawFallingWall(g, plan, _wall, _universe!.$2, fx.creature, fx.t, w);
    }
    _creatures.drawBehind(g, s);
    room.drawChandelier(g, s, acts, now, calm: calm);
    for (final i in _order) {
      if (fx?.seat == i) continue;
      s.poses[i].gone
          ? drawEmptyChair(g, plan.chairs[i], s.poses[i].relic)
          : drawPerson(g, plan, s, i, mood);
    }
    if (fx != null && fx.seat > 0) {
      if (fx.t > (fx.creature == Creature.worm ? 0.9 : 0.6)) {
        drawEmptyChair(g, plan.chairs[fx.seat], s.poses[fx.seat].relic);
      }
      _creatures.drawGrab(g, s, mood);
    }
    g.image(backdrop.table, 0, 0);
    if (!calm) drawMotes(g, plan, now);
    _slots(g);
    for (final i in _order) {
      if (off(i)) continue;
      final seen = acts.seen[i];
      if (seen == null) {
        drawArms(g, plan, s, i);
        continue;
      }
      final t = now - seen.at;
      drawArms(g, plan, s, i, busy: busyHands(plan, s, i, seen.gesture, t));
      _seenGesture(g, s, i, acts, now, GesturePart.arm);
    }
    for (final i in _order) {
      if (!off(i)) _hiddenCards(g, s, i);
    }
    if (s.dealer >= 0) _button(g, s.dealer);
    for (final i in _order) {
      final spot = plan.chairs[i].stack;
      props.pile(
        g,
        props.chips(s.poses[i].stack),
        spot.x,
        spot.y,
        perColumn: 9,
        style: s.poses[i].style,
      );
    }
    props.pile(g, props.chips(s.pot), plan.cx, plan.potY, perColumn: 6);
    _board(g, s, now);
    for (final i in [..._order, 0]) {
      final spot = plan.chairs[i].bet;
      props.pile(
        g,
        props.chips(s.poses[i].bet),
        spot.x,
        spot.y,
        style: s.poses[i].style,
      );
    }
    for (final i in _order) {
      if (s.poses[i].show != null) _shownCards(g, s, i, now);
    }
    final taken = <Box>[];
    for (final i in _order) {
      if (!off(i)) _plates(g, s, i, taken);
    }
    for (final (n, i) in _order.where((i) => !off(i)).indexed) {
      _blindMark(g, s, i, taken, taken[n]);
    }
    for (final i in _order) {
      if (!off(i)) _seenGesture(g, s, i, acts, now, GesturePart.hand);
    }
    if (s.pot > 0) drawPlate(g, 'POT', '${s.pot}', plan.cx, plan.potY + 1);
    for (final i in _order) {
      if (s.poses[i].peek <= 0.4 || off(i)) continue;
      final c = plan.chairs[i];
      final aside = plan.portrait && c.outer;
      drawEye(
        g,
        c.x + c.side * (aside ? 22 : 26),
        c.y - (aside ? 20 : 14),
        closed: !calm && now % 2.2 < 0.12,
      );
    }
    if (s.seated) _mine(g, s, acts, now, calm: calm);
    _flying(g, s);
    if (fx != null) _creatures.drawInFront(g, s, now, calm: calm);
    if (!calm) room.drawWind(g, acts, now, warm: look.mood == Mood.day);
    if (s.seated) hero.drawSmoke(g, acts, now);
    _buzz(g, acts, now, calm: calm);
    if (fx == null) room.drawHints(g, acts, now, seated: s.seated, calm: calm);
    for (final b in s.bubbles) {
      if (!off(b.seat)) _bubble(g, b, now);
    }
    _showTimer(g, s);
    _banner(g, s, now, calm: calm);
  }

  void _seenGesture(
    Raster g,
    SceneState s,
    int i,
    RoomActs acts,
    double now,
    GesturePart part,
  ) {
    final seen = acts.seen[i];
    if (seen == null) return;
    drawSeenGesture(
      g,
      plan,
      s,
      i,
      seen.gesture,
      t: now - seen.at,
      calm: look.calm,
      part: part,
    );
  }

  int get _boardX => px(plan.cx - (plan.cardW * 5 + _gap * 4) / 2);

  void _slots(Raster g) {
    final c = lighter(feltColors[look.felt], 0.3);
    final w = plan.cardW;
    final h = plan.cardH;
    for (var i = 0; i < 5; i++) {
      final x = _boardX + i * (w + _gap);
      final y = plan.boardY;
      g
        ..rect(x, y, w, 1, c)
        ..rect(x, y + h - 1, w, 1, c)
        ..rect(x, y, 1, h, c)
        ..rect(x + w - 1, y, 1, h, c);
    }
  }

  /// Dos des cartes d'un adversaire ; ils se redressent quand il regarde.
  void _hiddenCards(Raster g, SceneState s, int i) {
    final pose = s.poses[i];
    if (pose.show != null || pose.fold >= 1) return;
    final c = plan.chairs[i].cards;
    final e = ease(pose.fold);
    final l = pose.peek;
    for (var k = 0; k < pose.hole; k++) {
      final x = mixNum(c.x - 11 + k * (8 + l * 3), plan.muck.x - 6 + k * 4, e);
      final y =
          mixNum(c.y - 5 + k, plan.muck.y - 12, e) -
          sin(pose.fold * pi) * 6 -
          l * 9;
      g
        ..withAlpha(
          shadow,
          () => g.rect(x + 1, mixNum(c.y + 3, plan.muck.y - 4, e), 13, 3, 0),
        )
        ..image(props.backOf(13, px(10 + l * 8), pose.style), x, y);
      if (l > 0.3) g.rect(x, y - 1, 13, 1, Ink.paper);
    }
    if (l > 0.3 && pose.hole > 0) drawPeekingHands(g, plan, s, i);
  }

  void _button(Raster g, int seat) {
    final c = plan.chairs[seat];
    final port = plan.portrait;
    final (x, y) = seat == 0
        ? port
              ? (plan.cx + 58, plan.hero.y - 52)
              : (plan.cx + 68, plan.hero.y - 24)
        : c.outer
        ? (c.x + c.side * (port ? 34 : 50), c.y + 24)
        : (c.x + c.side * 21, c.y + 21);
    const red = 0xB5342F;
    g
      ..withAlpha(shadow, () => g.oval(x + 1, y + 2, 6, 4, 0))
      ..oval(x, y + 1, 6, 4.5, 0xC9B48F)
      ..oval(x, y, 6, 4.5, Ink.paper)
      ..rect(x - 2, y - 2, 1, 4, red)
      ..rect(x - 1, y - 2, 2, 1, red)
      ..rect(x - 1, y + 1, 2, 1, red)
      ..rect(x + 1, y - 1, 1, 2, red);
  }

  bool _bright(double now) => look.calm || (now * 4).floor().isOdd;

  void _board(Raster g, SceneState s, double now) {
    final w = plan.cardW;
    final h = plan.cardH;
    final deck = plan.chairs[max(0, s.dealer)].stack;
    for (final (i, c) in s.board.indexed) {
      final a = clip(c.t / 0.5);
      final e = easeOut(a);
      final best = s.glow > 0 && s.winning.contains(c.card);
      final x = mixNum(deck.x, _boardX + i * (w + _gap), e);
      final y =
          mixNum(deck.y - 12, plan.boardY, e) -
          sin(a * pi) * 10 -
          (best ? s.glow * 4 : 0);
      props.flip(
        g,
        c.card,
        x,
        y,
        w,
        h,
        ease(clip((c.t - 0.5) / 0.5)),
        s.poses[0].style,
      );
      if (best) {
        drawGlow(g, x, y, w, h, bright: _bright(now));
      } else if (s.glow > 0) {
        g.withAlpha(0.45 * s.glow, () => g.rect(x, y, w, h, 0x1D2440));
      }
    }
  }

  /// Cartes montrées par un adversaire.
  void _shownCards(Raster g, SceneState s, int i, double now) {
    final pose = s.poses[i];
    final c = plan.chairs[i];
    final q = pose.show!;
    final step = plan.portrait ? 16 : 27;
    final w = 25 + step;
    final x0 = clip(c.x - w / 2, 2, plan.width - w - 2);
    final y = c.y - px(26 * easeOut(q)) + 4;
    for (final (k, card) in pose.cards.take(2).indexed) {
      final x = px(x0 + k * step);
      props.flip(
        g,
        card,
        x,
        y,
        25,
        34,
        ease(clip(q * 1.4 - 0.4 * k)),
        pose.style,
      );
      if (s.glow > 0 && q >= 1 && s.winning.contains(card)) {
        drawGlow(g, x, y, 25, 34, bright: _bright(now));
      }
    }
  }

  String _short(String name, int most) {
    final n = name.toUpperCase();
    return n.length <= most ? n : n.substring(0, most);
  }

  /// Étiquette d'un adversaire, décalée si elle touche une de celles déjà
  /// posées ([taken]).
  void _plates(Raster g, SceneState s, int i, List<Box> taken) {
    final pose = s.poses[i];
    final c = plan.chairs[i];
    final many = plan.portrait && plan.chairs.length > 5;
    final name = _short(pose.name, many ? 5 : 9);
    final amount = pose.away ? 'ABSENT' : '${pose.stack}';
    final w = textWidth(name) + textWidth(amount) + 12;
    final left = px(clip(c.x - w / 2, 2, plan.width - w - 2));
    final wanted = pose.show != null ? c.y + 13 : c.y - 3;
    bool free(int y) => !taken.any(
      (b) =>
          left < b.x + b.w + 1 &&
          b.x < left + w + 1 &&
          y < b.y + b.h + 1 &&
          b.y < y + 12,
    );
    final y = [
      wanted,
      for (var d = 4; d < 40; d += 4) ...[wanted + d, wanted - d],
    ].firstWhere(free, orElse: () => wanted);
    taken.add((x: left, y: y, w: w, h: 11));
    drawPlate(g, name, amount, c.x, y, active: s.turn == i);
  }

  /// Repère de blinde d'un adversaire, au bord de son étiquette ([taken] suit
  /// l'ordre de [_order]) et à côté de celles des autres.
  void _blindMark(Raster g, SceneState s, int i, List<Box> taken, Box plate) {
    if (s.poses[i].show != null || i != s.small && i != s.big) return;
    const w = 17;
    final near = plan.chairs[i].side > 0 ? plate.x : plate.x + plate.w - w;
    final far = plan.chairs[i].side > 0 ? plate.x + plate.w - w : plate.x;
    final spots = [
      (near, plate.y - 11),
      (far, plate.y - 11),
      (near, plate.y + 11),
      (far, plate.y + 11),
    ];
    final (x, y) = spots.firstWhere(
      (p) => !taken.any(
        (b) =>
            p.$1 < b.x + b.w &&
            b.x < p.$1 + w &&
            p.$2 < b.y + b.h &&
            b.y < p.$2 + 11,
      ),
      orElse: () => spots.first,
    );
    drawBlindMark(g, x, y, big: i == s.big);
  }

  void _mine(
    Raster g,
    SceneState s,
    RoomActs acts,
    double now, {
    required bool calm,
  }) {
    final port = plan.portrait;
    hero.style = s.poses[0].style;
    hero.drawGlass(g, acts, now, calm: calm);
    final smoking = acts.puffing(now);
    if (!smoking) hero.drawAshtray(g, acts, now, calm: calm);
    hero
      ..drawStack(g, s, now, calm: calm)
      ..draw(g, s, acts, now, calm: calm);
    if (smoking) hero.drawAshtray(g, acts, now, calm: calm);
    final stack = plan.chairs[0].stack;
    drawPlate(
      g,
      'VOUS',
      '${max(0, s.poses[0].stack - s.selected)}',
      stack.x,
      stack.y + (port ? 3 : 1),
      active: s.turn == 0,
    );
    if (s.small == 0 || s.big == 0) {
      drawBlindMark(
        g,
        port ? 3 : stack.x - 45,
        stack.y + (port ? 16 : 1),
        big: s.big == 0,
      );
    }
    if (s.hold > 0.4) {
      drawEye(
        g,
        stack.x + (port ? 4 : 44),
        stack.y + (port ? 23 : 6),
        closed: !calm && now % 2.2 < 0.12,
      );
    }
  }

  (double, double) _at((ChipPlace, int) spot, int i, int n) {
    final (place, seat) = spot;
    final mine = seat == 0 && place == ChipPlace.stack;
    final (x, y, big, per) = switch (place) {
      ChipPlace.pot => (plan.cx, plan.potY, false, 6),
      ChipPlace.held => (hero.held.x, hero.held.y, true, 10),
      ChipPlace.bet => (
        plan.chairs[seat].bet.x,
        plan.chairs[seat].bet.y,
        false,
        8,
      ),
      ChipPlace.stack => (
        plan.chairs[seat].stack.x,
        plan.chairs[seat].stack.y,
        mine,
        mine ? 10 : 9,
      ),
    };
    final slot = Props.slot(i, n, big: big, perColumn: per);
    return (x + slot.x, y + slot.y);
  }

  void _flying(Raster g, SceneState s) {
    final deck = plan.chairs[max(0, s.dealer)].stack;
    for (final c in s.dealt) {
      final e = easeOut(c.t);
      final to = plan.chairs[c.seat].cards;
      final mine = c.seat == 0;
      final x = mixNum(deck.x, to.x - (mine ? 20 : 6) + c.index * 8, e);
      final y = mixNum(deck.y - 10, to.y - 6, e) - sin(c.t * pi) * 9;
      final z = mine ? e : 0.0;
      final w = px(mixNum(13, 34, z));
      final h = px(mixNum(10, 30, z));
      g.image(
        props.backOf(w, h, s.poses[c.seat].style),
        x + 7 - w / 2,
        y + 5 - h / 2,
      );
    }
    for (final c in s.flying) {
      final (ax, ay) = _at(c.from, c.fromIndex, c.fromCount);
      final (bx, by) = _at(c.to, c.toIndex, c.toCount);
      final e = ease(c.t);
      final x = mixNum(ax, bx, e);
      final y = mixNum(ay, by, e);
      g.withAlpha(shadow, () => g.oval(x + 2, y, 6, 2.5, 0));
      // Un jeton garde le motif de son joueur, à l'aller comme au retour.
      final owner = c.from.$1 == ChipPlace.pot ? c.to.$2 : c.from.$2;
      props.chip(
        g,
        c.value,
        x,
        y - sin(c.t * pi) * c.lift,
        style: s.poses[max(0, owner)].style,
        big: c.from.$1 == ChipPlace.held && c.t < 0.5,
      );
    }
  }

  void _bubble(Raster g, Bubble b, double now) {
    final c = plan.chairs[b.seat];
    final mine = b.seat == 0;
    final opening = min(1, (now - b.from) / 0.15).toDouble();
    final open = look.calm
        ? 1.0
        : opening * clip((b.from + b.length - now) / 0.12);
    final x = mine ? plan.cx + (plan.portrait ? 56 : 112) : c.x;
    final y = mine
        ? (plan.portrait ? plan.boardY + 38 : plan.height - 62)
        : max(2, c.y - px(60 * c.scale) - 15);
    drawBubble(
      g,
      b.text,
      x,
      y + (1 - easeOut(clip(opening))) * 5,
      open: max(0, open),
      hot: b.hot,
      tail: x,
    );
  }

  /// Cinq secondes pour montrer mes cartes.
  void _showTimer(Raster g, SceneState s) {
    if (s.showTimer <= 0) return;
    const w = 62;
    final x = px(plan.cx - w / 2);
    final y = px(plan.hero.y - (plan.portrait ? 66 : 58));
    final n = (s.showTimer * 5).ceil();
    g.rect(x - 2, y - 2, w + 4, 9, 0x2A1F2C);
    for (var i = 0; i < 5; i++) {
      g.rect(
        x + i * 12.6,
        y,
        11,
        5,
        i >= n
            ? 0x5A4150
            : n < 2
            ? 0xE5533D
            : Ink.gold,
      );
    }
  }

  void _banner(Raster g, SceneState s, double now, {required bool calm}) {
    final b = s.banner;
    if (b == null) return;
    final w = min(plan.width - 4, textWidth(b.text) + 22);
    final q = calm ? 1.0 : clip((now - b.from) / 0.25);
    final x = px(plan.cx - w / 2);
    final y = plan.portrait
        ? plan.boardY - 60
        : plan.top - (plan.height > 260 ? 82 : 42);
    final h = px(21 * easeOut(q));
    g
      ..withAlpha(0.4, () => g.rect(x + 2, y + 2, w, h, 0))
      ..rect(x, y, w, h, Ink.gold)
      ..rect(x, y + h - 3, w, 3, 0xD9963A);
    if (q > 0.7) {
      g.text(b.text, plan.cx - textWidth(b.text) / 2, y + 6, 0x3A2030);
    }
    if (!b.hot || calm) return;
    for (var i = 0; i < 26; i++) {
      final v = (now * 0.55 + i * 0.137) % 1;
      if (v >= 0.85) continue;
      final a = i * 2.4;
      final r = 20 + v * 90;
      final sx = plan.cx + cos(a) * r;
      final sy = plan.boardY + 20 + sin(a) * r * 0.6 + v * v * 30;
      g
        ..rect(sx, sy - 1, 1, 3, 0xFFF3C4)
        ..rect(sx - 1, sy, 3, 1, i % 3 == 0 ? 0xE5533D : Ink.gold);
    }
  }

  // Effets du whisky --------------------------------------------------------

  void _elephant(Raster g, double x, double y, int s, double f) {
    const c = 0xFF8FB8;
    const d = 0xD85F92;
    double at(num u) => x + u * s;
    g
      ..oval(x, y, 10, 7, c)
      ..limb(at(-6), y + 4, at(-6), y + 10 + f, 2.4, 2.2, d)
      ..limb(at(5), y + 4, at(5), y + 10 - f, 2.4, 2.2, c)
      ..oval(at(10), y - 4, 6, 5.5, c)
      ..oval(at(7), y - 4, 3.6, 5 + f * 0.6, d)
      ..curve(
        (at(14), y - 3),
        (at(21), y + 2),
        (at(20), y - 7 - f),
        2.2,
        1.3,
        c,
      )
      ..rect(at(12), y - 6, 2, 2, 0x3A2030)
      ..limb(at(-10), y - 1, at(-14), y + 3, 0.6, 0.6, d)
      ..oval(at(-2), y - 9 - f, 7, 3, 0xFFE0EC);
  }

  void _buzz(Raster g, RoomActs acts, double now, {required bool calm}) {
    final w = calm ? 0.0 : now;
    final wide = plan.width;
    final high = plan.height;
    final wild = acts.strength(Buzz.wild, now);
    if (wild > 0) {
      g.tint((w * 45) % 360, 0.7 * wild);
      for (var i = 0; i < 4 && wild > 0.25; i++) {
        final s = i.isOdd ? -1 : 1;
        final v = ((now - acts.buzzAt) * 0.16 + i * 0.27) % 1.3 - 0.15;
        _elephant(
          g,
          s > 0 ? v * wide : wide - v * wide,
          high * (0.16 + i * 0.17) + sin(w * 3 + i) * 9,
          s,
          (sin(w * 9 + i) * 2).roundToDouble(),
        );
      }
      for (var i = 0; i < 18; i++) {
        g.rect(
          (i * 61) % wide + sin(w * 2 + i) * 6,
          high * (1 - (w * 0.3 + i * 0.21) % 1),
          2,
          2,
          const [0xFFD25E, 0x8FE0C8, 0xFF8FB8][i % 3],
        );
      }
      if (!calm) g.ripple((y) => sin(y * 0.06 + now * 3.2) * 5 * wild);
    }
    final spin = acts.strength(Buzz.spin, now);
    for (var i = 0; i < 7 && spin > 0; i++) {
      final a = i / 7 * 2 * pi + w * 2.6;
      final x = plan.cx + cos(a) * wide * 0.34;
      final y = high * 0.3 + sin(a) * high * 0.07;
      final r = px((3 + sin(a)) * spin);
      if (r <= 0) continue;
      g
        ..rect(x - r, y, r * 2 + 1, 1, Ink.gold)
        ..rect(x, y - r, 1, r * 2 + 1, Ink.gold)
        ..rect(x - 1, y - 1, 3, 3, 0xFFF3C4);
    }
    final burp = acts.strength(Buzz.burp, now);
    if (burp <= 0) return;
    final e = now - acts.buzzAt;
    for (var i = 0; i < 22; i++) {
      final v = clip(e * 0.62 - i * 0.018);
      if (v <= 0 || v >= 1) continue;
      final n = (i / 21 - 0.5) * 1.7;
      g.withAlpha(
        0.75 * (1 - v),
        () => g.oval(
          plan.cx + n * wide * v * 0.8 + sin(i * 3 + w * 3) * 4,
          high - 6 - v * high * (0.55 + (i * 7 % 10) * 0.035),
          3 + v * (7 + i % 5),
          3 + v * (6 + i % 4),
          i.isOdd ? 0xB8D86A : 0x8FB84F,
        ),
      );
    }
    final letters = [for (final c in 'BUUURP'.split('')) doubled(textMask(c))];
    final width = letters.fold(0, (n, l) => n + l[0].length + 3);
    var x = plan.cx - width / 2;
    for (final (i, l) in letters.indexed) {
      final y =
          high * 0.52 -
          easeOut(clip(e / 0.25)) * 14 +
          (calm ? 0 : sin(now * 22 + i) * 2 * burp);
      for (final (u, v) in const [(-1, 0), (1, 0), (0, -1), (0, 1), (1, 2)]) {
        g.mask(l, x + u, y + v, 0x2A3A18);
      }
      g.mask(l, x, y, 0xE6F59A);
      x += l[0].length + 3;
    }
  }
}
