import 'dart:math';

import '../../../../network/protocol/player_style.dart';
import '../../../style/style_looks.dart';
import 'pixel_props.dart';
import 'raster.dart';
import 'room_acts.dart';
import 'scene_state.dart';

/// Le joueur vu de ses yeux : ses mains, ses cartes, ses jetons, son verre et
/// son cigare.
final class Hero {
  /// Crée le joueur.
  Hero(this.plan, this.props);

  /// Placement.
  final RoomPlan plan;

  /// Cartes et jetons.
  final Props props;

  /// Mon apparence : couleur de mes mains et de mes manches, mes cartes, mes
  /// jetons.
  PlayerStyle style = const PlayerStyle();

  int get _skin => StyleLooks.color(style, StylePart.skin);
  int get _shade => blend(_skin, 0x7A2F38, 0.5);
  int get _light => lighter(_skin, 0.6);
  int get _sleeve => StyleLooks.color(style, StylePart.outfitColor);

  int get _w => plan.width;
  int get _h => plan.height;

  /// Jetons que je tiens.
  Spot get held {
    final s = plan.chairs[0].stack;
    return plan.portrait
        ? (x: s.x + 30, y: s.y - 30)
        : (x: s.x + 4, y: s.y - 44);
  }

  /// Mes cartes et mes mains.
  void draw(
    Raster g,
    SceneState s,
    RoomActs acts,
    double now, {
    required bool calm,
  }) {
    final me = s.poses[0];
    final x = plan.hero.x;
    final y = plan.hero.y;
    const w = 42;
    final show = me.show;
    final fold = me.fold;
    final raised = show != null || fold > 0 || me.hole < 2
        ? 0.0
        : easeOut(s.hold);
    if (me.hole > 0 && fold < 1) {
      if (fold > 0) {
        final e = ease(fold);
        for (var i = 0; i < me.hole; i++) {
          final k = 1 - e * 0.6;
          g.image(
            props.backOf(px(w * k), px(38 * k), style),
            mixNum(x - 37 + i * 32, plan.muck.x - 10 + i * 5, e),
            mixNum(y - 40, plan.muck.y - 14, e) - sin(fold * pi) * 10,
          );
        }
      } else if (show == null) {
        // Couché : cartes estompées, sauf quand je les regarde.
        g.withAlpha(
          me.kept ? 0.45 + 0.55 * raised : 1,
          () => _heldCards(g, me, raised, x, y, w),
        );
      } else {
        for (var i = 0; i < min(2, me.cards.length); i++) {
          final card = me.cards[i];
          final top = y - (plan.portrait ? 54 : 44) - s.glow * 3;
          props.flip(
            g,
            card,
            x - 40 + i * 42,
            top,
            38,
            54,
            ease(clip(show * 1.4 - 0.4 * i)),
            style,
          );
          if (s.glow > 0 && s.winning.contains(card)) {
            drawGlow(
              g,
              x - 40 + i * 42,
              top,
              38,
              54,
              bright: calm || (now * 4).floor().isOdd,
            );
          }
        }
      }
    }
    _hands(g, s, acts, now, raised, show ?? 0, calm: calm);
  }

  void _heldCards(Raster g, Pose me, double raised, int x, int y, int w) {
    final f = px(raised * 44);
    for (var i = 0; i < me.hole; i++) {
      final left = x - 37 + i * 32;
      final bottom = y - (i == 0 ? 0 : 1);
      final lift = px(raised * 5);
      g.withAlpha(shadow, () => g.rect(left - 1, bottom - 2, w + 4, 4, 0));
      if (f < 34) {
        g.image(
          props.backOf(w, 40, style),
          left,
          bottom - 40 - raised * 2,
          from: (0, 0, w, 40 - lift),
        );
      }
      if (f <= 3) continue;
      final top = bottom - lift - f;
      g.rect(
        left - 1,
        top - 2,
        w + 2,
        2,
        darker(StyleLooks.color(style, StylePart.backColor), 0.4),
      );
      if (i < me.cards.length) {
        g.image(props.face(me.cards[i], w, 56), left, top, from: (0, 0, w, f));
      } else {
        g.rect(left, top, w, f, Ink.paper);
      }
      g
        ..rect(left - 1, top + 1, 1, f - 1, i == 0 ? Ink.paper : 0xA8957C)
        ..rect(left + w, top + 1, 1, f - 1, 0xE4D3AE)
        ..withAlpha(
          0.16,
          () => g.rect(left - 1, bottom - lift - 9, w + 2, 9, 0x3A1D3C),
        )
        ..withAlpha(
          0.25,
          () => g.rect(left - 1, bottom - lift - 4, w + 2, 4, 0x3A1D3C),
        )
        ..rect(left, bottom - lift, w, 1, 0x8A6A5C);
    }
  }

  void _hands(
    Raster g,
    SceneState s,
    RoomActs acts,
    double now,
    double raised,
    double show, {
    required bool calm,
  }) {
    final me = s.poses[0];
    final x = plan.hero.x;
    final y = plan.hero.y;
    final knock = me.tap > 0 ? -sin(me.tap * pi * 2).abs() * 7 : 0.0;
    final open = show > 0 ? easeOut(show) : 0;
    final dx = 48 + open * 18 + (1 - raised) * 12;
    final bet = plan.chairs[0].bet;
    final chips = held;
    final gesture = acts.gestureOn(now);
    for (final k in const [-1, 1]) {
      if (gesture != null && (k < 0 ? gesture.left : gesture.right)) continue;
      double hx = x + k * dx;
      var hy = y - 4 + (1 - raised) * 6;
      if (k < 0) {
        hx = mixNum(hx, chips.x + (plan.portrait ? 16 : 18), s.grab);
        hy = mixNum(hy, chips.y + 12, s.grab);
        hx = mixNum(hx, bet.x - 6, me.arm * 0.8);
        hy = mixNum(hy, bet.y + 14, me.arm * 0.8);
      } else {
        if (acts.sipping(now) || acts.puffing(now)) continue;
        hy += knock;
      }
      final ex = x + k * (dx + 34);
      final ey = _h + 26;
      g
        ..limb(ex, ey, hx + k * 9, hy + 13, 15, 11, darker(_sleeve, 0.4))
        ..limb(ex - 1, ey, hx + k * 8, hy + 12, 13, 9.5, _sleeve)
        ..limb(
          ex - 5,
          ey - 4,
          hx + k * 6 - 3,
          hy + 9,
          5,
          4,
          lighter(_sleeve, 0.2),
        )
        ..limb(hx + k * 9, hy + 11, hx + k * 5, hy + 7, 9.5, 9, Ink.paper)
        ..oval(hx + k * 3, hy + 1, 11, 10, _shade)
        ..oval(hx + k * 3 - 1, hy, 10, 9, _skin);
      // Doigts repliés derrière, pouce sur le bord de la carte.
      for (var q = 0; q < 3; q++) {
        final from = hx + k * (5 - q);
        final to = hx - k * (3 - q);
        g
          ..limb(from, hy - 4 + q * 4, to, hy - 9 + q * 5, 3.6, 3.2, _shade)
          ..limb(from, hy - 5 + q * 4, to, hy - 10 + q * 5, 3, 2.6, _skin)
          ..rect(to - 1, hy - 12 + q * 5, 2, 1, _light);
      }
      final ty = hy - 1 - raised * 3;
      g
        ..limb(hx + k * 2, hy + 6, hx - k * 10, ty, 4.6, 3.8, _shade)
        ..limb(hx + k * 2, hy + 5, hx - k * 10, ty - 1, 3.8, 3.1, _skin)
        ..oval(hx - k * 11, ty - 2, 2, 1.6, _light);
      if (k > 0 && me.tap > 0 && knock > -2) {
        g
          ..rect(hx - 20, hy + 8, 4, 1, Ink.paper)
          ..rect(hx - 18, hy - 14, 1, 4, Ink.paper);
      }
    }
    if (gesture != null) _gesture(g, gesture, now - acts.gestureAt, calm: calm);
  }

  /// Mon tapis : les jetons choisis au curseur se soulèvent un à un.
  void drawStack(Raster g, SceneState s, double now, {required bool calm}) {
    final purse = props.purse(s.poses[0].stack);
    final base = plan.chairs[0].stack;
    final up = held;
    var left = s.selected;
    final all = s.selected > 0 && s.selected >= s.poses[0].stack;
    final picked = [
      for (final v in purse)
        if (all || v <= left)
          () {
            left -= v;
            return true;
          }()
        else
          false,
    ];
    // Un montant plus petit que tous les jetons soulève quand même le dernier.
    if (s.selected > 0 && purse.isNotEmpty && !picked.contains(true)) {
      picked[picked.length - 1] = true;
    }
    if (s.lifts.length != purse.length) {
      s.lifts = List.filled(purse.length, 0);
    }
    final count = picked.where((p) => p).length;
    final rest = purse.length - count;
    var j = 0;
    var r = 0;
    final chips = <({int value, double x, double y, bool up, int row})>[];
    for (final (i, v) in purse.indexed) {
      final target = picked[i] ? 1.0 : 0.0;
      var lift = s.lifts[i] + (target - s.lifts[i]) * (calm ? 1 : 0.3);
      if (lift < 0.01) lift = 0;
      s.lifts[i] = lift;
      final slot = Props.slot(
        picked[i] ? j++ : r++,
        picked[i] ? count : rest,
        big: true,
        perColumn: 10,
      );
      final q = lift;
      chips.add((
        value: v,
        x: mixNum(base.x, up.x, q) + slot.x,
        y: mixNum(base.y, up.y, q) + slot.y - sin(q * pi) * 8,
        up: picked[i],
        row: slot.row,
      ));
    }
    if (rest > 0) {
      g.withAlpha(
        shadow,
        () => g.oval(base.x + 3, base.y - 1, (rest / 10).ceil() * 9, 4, 0),
      );
    }
    final bob = calm ? 0.0 : sin(now * 3.3);
    for (final lifted in const [false, true]) {
      for (final row in const [0, 1]) {
        for (final c in chips) {
          if (c.up != lifted || c.row != row) continue;
          props.chip(
            g,
            c.value,
            c.x,
            c.y + (lifted ? bob : 0),
            big: true,
            style: style,
          );
        }
      }
    }
    if (count > 0) {
      drawPlate(
        g,
        '+${s.selected}',
        '',
        up.x,
        up.y - 3 * min(10, count) - 22,
        active: true,
      );
    }
  }

  void _arm(Raster g, num ex, num hx, num hy) => g
    ..limb(ex, _h + 26, hx, hy + 12, 15, 11, darker(_sleeve, 0.4))
    ..limb(ex - 1, _h + 26, hx - 1, hy + 11, 13, 9.5, _sleeve)
    ..limb(hx, hy + 11, hx, hy + 7, 9.5, 9, Ink.paper);

  /// Main ouverte ; [side] : côté du pouce.
  void _palm(
    Raster g,
    num x,
    num y,
    double side, {
    double spread = 1,
    double tilt = 0,
  }) {
    g
      ..oval(x, y, 10, 10.5, _shade)
      ..oval(x - 1, y - 1, 9, 9.5, _skin);
    for (var i = 0; i < 4; i++) {
      final u = (i - 1.5) * 4.6;
      final a = -pi / 2 + (i - 1.5) * 0.15 * spread + tilt;
      final l = 15 - (i - 1.4).abs() * 2;
      g
        ..limb(
          x + u,
          y - 5,
          x + u + cos(a) * l,
          y - 5 + sin(a) * l,
          3,
          2.5,
          _shade,
        )
        ..limb(
          x + u - 0.6,
          y - 5,
          x + u - 0.6 + cos(a) * (l - 1),
          y - 5 + sin(a) * (l - 1),
          2.2,
          1.8,
          _skin,
        )
        ..rect(x + u + cos(a) * l - 1, y - 5 + sin(a) * l - 1, 2, 2, _light);
    }
    g
      ..limb(x + side * 6, y + 3, x + side * 15, y - 5, 3.6, 2.7, _shade)
      ..limb(x + side * 6, y + 2, x + side * 14.5, y - 6, 2.8, 2, _skin);
  }

  void _gesture(Raster g, Gesture k, double e, {required bool calm}) {
    final q = ease(clip(min(e / 0.4, (k.length - e) / 0.35)));
    final cx = plan.cx;
    final y0 = plan.hero.y;
    final move = calm ? 0 : 1;
    final right = cx + 60;
    final up = plan.portrait ? 56 : 62;
    switch (k) {
      case Gesture.thumb:
        final x = right - q * 4;
        final y = mixNum(y0 - 2, y0 - up, q) - move * sin(e * 6).abs() * 3 * q;
        _arm(g, cx + 94, x + 3, y);
        g
          ..limb(x + 3, y - 4, x + 4, y - 6 - 12 * q, 5.4, 4.6, _shade)
          ..limb(x + 2, y - 4, x + 3, y - 6 - 12 * q, 4.4, 3.7, _skin)
          ..rect(x + 2, y - 9 - 12 * q, 3, 3, _light)
          ..oval(x + 2, y + 2, 11, 10, _shade)
          ..oval(x + 1, y + 1, 10, 9, _skin);
        for (var i = 0; i < 4; i++) {
          final from = x - 9 + (i == 3 ? 2 : 0);
          final fy = y - 4 + i * 4.2;
          g
            ..limb(from, fy, x + 3, fy, 2.9, 2.7, _shade)
            ..limb(from, fy - 0.8, x + 2, fy - 0.8, 2.1, 2, _skin);
        }
      case Gesture.wave:
        final sway = sin(e * 9) * move * q;
        final x = right + sway * 9;
        final y = mixNum(y0 - 2, y0 - up, q);
        _arm(g, cx + 94, x + 3, y + 2);
        _palm(g, x, y, -1, spread: 1.3, tilt: sway * 0.22);
      case Gesture.drum:
        final x = cx - 58;
        final y = y0 - 6 - q * 4;
        final t = e - 0.4;
        _arm(g, cx - 94, x - 6, y + 4);
        g
          ..oval(x, y, 10, 9, _shade)
          ..oval(x - 1, y - 1, 9, 8, _skin);
        for (var i = 0; i < 4; i++) {
          final c = t - i * 0.085;
          final playing = c > 0 && t < 2 && !calm;
          final l = playing
              ? max(0, sin(c % 0.5 / 0.5 * pi * 2 + pi / 2))
              : 0.2;
          final u = x + 8 - i * 5;
          final tip = y - 15 + (i - 1.5).abs() - l * 5;
          g
            ..limb(u, y - 4, u + 1, tip, 3.1, 2.6, _shade)
            ..limb(u - 0.6, y - 5, u + 0.4, tip - 0.5, 2.3, 1.9, _skin);
          if (l < 0.05 && playing) g.rect(u - 1, y - 20, 3, 1, Ink.paper);
        }
        g.limb(x + 8, y + 3, x + 15, y - 2, 3.2, 2.6, _skin);
      case Gesture.chip:
        final x = right - q * 2;
        final y = mixNum(y0 - 2, y0 - 34, q);
        _arm(g, cx + 94, x + 6, y + 5);
        g
          ..oval(x, y, 12, 9, _shade)
          ..oval(x - 1, y - 1, 11, 8, _skin);
        final v = clip((e - 0.45) / 2.6) * 7;
        final at = v % 2 < 1 ? v % 1 : 1 - v % 1;
        for (var i = 0; i < 4; i++) {
          final n = (at * 3 - i).abs() < 0.6 ? 2 : 0;
          final u = x - 9 + i * 6;
          g
            ..limb(u, y - 4, u - 1, y - 12 - n, 3.2, 2.8, _shade)
            ..limb(u - 0.6, y - 5, u - 1.6, y - 12.5 - n, 2.4, 2, _skin);
        }
        g.limb(x - 9, y + 4, x - 16, y, 3.2, 2.6, _skin);
        if (q > 0.8) {
          final u = x - 10 + at * 18;
          final r = max(1.5, cos(v * pi).abs() * 7);
          final cy = y - 17 - sin(v * pi * 3).abs() * 3;
          g
            ..oval(u, cy + 1, r + 0.5, 6, 0x7A2A20)
            ..oval(u, cy, r, 6, 0xE0523E)
            ..oval(u, cy, r * 0.55, 3.4, Ink.paper);
        }
      case Gesture.clap:
        final c = e > 0.35 && e < 2.05 && !calm
            ? sin((e - 0.42) / 0.27 * pi).abs()
            : 0.6;
        final apart = 9 + c * 16;
        final y = mixNum(y0 - 2, y0 - up + 6, q);
        for (final n in const [-1, 1]) {
          final x = mixNum(cx + n * 60, cx + n * apart, q);
          _arm(g, cx + n * 94, x + n * 4, y + 3);
          _palm(g, x, y, -n * 0.6, spread: 0.3, tilt: -n * 0.18);
        }
        if (c < 0.15 && q > 0.9) {
          for (final n in const [-1, 0, 1]) {
            g.limb(cx + n * 7, y - 26, cx + n * 12, y - 33, .8, .8, 0xFFF3C4);
          }
        }
      case Gesture.fist:
        final y = e < 0.45
            ? mixNum(y0 - 2, y0 - 48, ease(clip(e / 0.4)))
            : e < 0.62
            ? mixNum(y0 - 48, y0 - 16, pow(span(e, 0.45, 0.62), 2))
            : mixNum(y0 - 16, y0 - 2, span(e, 1.2, 1.7));
        final x = right - 8;
        _arm(g, cx + 94, x + 5, y + 2);
        g
          ..oval(x, y, 11, 10, _shade)
          ..oval(x - 1, y - 1, 10, 9, _skin);
        for (var i = 0; i < 4; i++) {
          g
            ..oval(x - 7 + i * 4.6, y - 6, 2.8, 3.2, _shade)
            ..oval(x - 7.4 + i * 4.6, y - 6.6, 2.2, 2.5, _skin);
        }
        g
          ..limb(x - 8, y - 1, x - 1, y + 3, 3, 2.6, _shade)
          ..limb(x - 8, y - 2, x - 1, y + 2, 2.3, 2, _skin);
        final c = span(e, 0.62, 0.95);
        if (c > 0 && c < 1 && !calm) {
          for (var i = 0; i < 8; i++) {
            final a = i * pi / 4;
            g.limb(
              x + cos(a) * (13 + c * 8),
              y + sin(a) * (8 + c * 6),
              x + cos(a) * (16 + c * 14),
              y + sin(a) * (10 + c * 10),
              0.8,
              0.8,
              Ink.paper,
            );
          }
        }
    }
  }

  /// Verre de whisky, porté à la bouche pendant une gorgée.
  void drawGlass(Raster g, RoomActs acts, double now, {required bool calm}) {
    final o = plan.glass;
    final e = now - acts.sip;
    final drinking = acts.sipping(now);
    const length = RoomActs.sipLength;
    final q = drinking
        ? pow(clip(min(e / 0.4, (length - e) / 0.4)), 0.7).toDouble()
        : 0.0;
    final gulp = drinking && q > 0.9 && !calm
        ? sin((e - 0.45) * 10.8).abs() * 3
        : 0;
    final x = o.x - q * (o.x - plan.cx) * 0.45;
    final y = o.y - q * 22 - gulp;
    final level = drinking
        ? 1 - span(e, 0.45, 1.65)
        : span(e, length + 0.4, length + 1.4);
    const w = 15;
    const h = 17;
    if (q < 0.05) {
      g.withAlpha(shadow, () => g.oval(x + 10, y + h, 10, 3, 0));
    }
    g
      ..withAlpha(0.19, () => g.rect(x, y, w, h, 0xFFFFFF))
      ..rect(x, y, 1, h, 0xF4FBFF)
      ..rect(x + w - 1, y, 1, h, 0xC8DCE4)
      ..rect(x, y + h - 2, w, 2, 0xE4F0F4);
    final f = px(12 * level);
    if (f > 0) {
      g
        ..rect(x + 1, y + h - 2 - f, w - 2, f, 0xC8702E)
        ..rect(x + 1, y + h - 2 - f, w - 2, 2, 0xF0A850)
        ..withAlpha(0.67, () => g.rect(x + 4, y + h - 1 - f, 4, 4, 0xFFE0B0));
    }
    g.withAlpha(0.5, () => g.oval(x + w / 2, y, w / 2, 2, 0xF4FBFF));
    if (q > 0.05) {
      g
        ..limb(x + w + 3, y + h / 2 + 3, _w * 0.8, _h + 20, 7, 11, _sleeve)
        ..oval(x + w, y + h / 2, 6, 7, _shade)
        ..oval(x + w - 1, y + h / 2 - 1, 5, 6, _skin);
      for (var i = 0; i < 3; i++) {
        g.rect(x + w - 7, y + 3 + i * 4, 6, 3, _skin);
      }
    }
  }

  void _cigar(Raster g, num x, num y, double a, double length, double ember) {
    double at(num n) => x + cos(a) * n;
    double yt(num n) => y + sin(a) * n;
    g
      ..limb(x, y, at(length), yt(length), 2.6, 2.6, 0x4E2C1C)
      ..limb(x, y - 1, at(length), yt(length) - 1, 1.5, 1.5, 0x7D4A2C)
      ..limb(at(6), yt(6), at(8), yt(8), 2.7, 2.7, 0xE8B84A)
      ..oval(at(length), yt(length), 2.6, 2.6, 0xA8A2A0);
    if (ember > 0.05) {
      g
        ..withAlpha(
          0.3 * ember,
          () => g.oval(at(length + 1), yt(length + 1), 9, 8, 0xFF9A3C),
        )
        ..oval(
          at(length + 1),
          yt(length + 1),
          2.1,
          2.1,
          ember > 0.4 ? 0xFFCF6B : 0xE5533D,
        );
    }
  }

  /// Cendrier et cigare, posé ou porté à la bouche.
  void drawAshtray(Raster g, RoomActs acts, double now, {required bool calm}) {
    final x = plan.ashtray.x + 13;
    final y = plan.ashtray.y + 6;
    final e = now - acts.puff;
    final taken = acts.puffing(now);
    final length = 8 + acts.cigar * 3.2;
    g
      ..withAlpha(shadow, () => g.oval(x + 2, y + 4, 14, 5, 0))
      ..oval(x, y + 2, 13, 5, 0x6D8A94)
      ..oval(x, y, 13, 5, 0xA9C4CC)
      ..oval(x, y, 10, 3.4, 0x3A4A54);
    for (var i = 0; i < 4; i++) {
      g.rect(x - 6 + i * 4, y - 1 + i % 2, 2, 1, 0x8A8688);
    }
    if (!taken) {
      if (acts.cigar <= 0) return;
      _cigar(g, x + 11, y - 3, pi + 0.12, length, 0);
      if (calm) return;
      for (var i = 0; i < 9; i++) {
        final v = (now * 0.22 + i / 9) % 1;
        g.withAlpha(
          0.4 * (1 - v),
          () => g.oval(
            x + 10 - length + sin(v * 9 + now) * 6 * v,
            y - 5 - v * 42,
            1 + v * 2.6,
            1 + v * 2.2,
            0xD8D4DC,
          ),
        );
      }
      return;
    }
    final q = ease(clip(min(e / 0.55, (RoomActs.puffLength - e) / 0.5)));
    final ember = span(e, 0.75, 1.1) * (1 - span(e, 1.65, 1.8));
    final hx = mixNum(x, plan.cx + 30, q);
    final hy = mixNum(y, _h - 24, q);
    _cigar(
      g,
      hx - 4,
      hy + 4,
      mixNum(pi + 0.12, -1.95, q),
      length + 7,
      0.25 + ember * 0.75,
    );
    _arm(g, plan.cx + 96, hx + 7, hy + 3);
    g
      ..oval(hx + 7, hy + 3, 10, 9, _shade)
      ..oval(hx + 6, hy + 2, 9, 8, _skin);
    for (final n in const [0, 1]) {
      g.limb(
        hx + 6,
        hy + n * 5,
        hx - 5,
        hy - 1 + n * 5,
        2.9,
        2.4,
        n == 1 ? _shade : _skin,
      );
    }
  }

  /// Fumée soufflée : des volutes, ou des ronds une bouffée sur deux.
  void drawSmoke(Raster g, RoomActs acts, double now) {
    const length = 6.5;
    final e = now - acts.puff - RoomActs.puffLength;
    if (e < 0 || e > length) return;
    final cx = plan.cx;
    if (acts.cigar.isEven) {
      for (var i = 0; i < 4; i++) {
        final v = (e - i * 0.45) / 3.6;
        if (v <= 0 || v >= 1) continue;
        final rx = 5 + v * 30;
        final ry = 2.5 + v * 13;
        final x = cx + sin(i * 2 + v * 3) * 8;
        final y = _h * 0.84 - v * _h * 0.68;
        g.withAlpha(0.72 * (1 - v), () {
          for (var a = 0.0; a < 2 * pi; a += 0.16) {
            g.oval(
              x + cos(a) * rx,
              y + sin(a) * ry,
              1.4 + v * 1.6,
              1.2 + v * 1.2,
              0xE6E2EA,
            );
          }
        });
      }
      return;
    }
    final fade = 1 - span(e, length * 0.45, length);
    for (var i = 0; i < 46; i++) {
      final v = clip((e - i * 0.028) / (3.4 + (i % 5) * 0.55));
      if (v <= 0 || v >= 1) continue;
      final side = (i * 37) % 46 / 23 - 1;
      final o = 1 - pow(1 - v, 2.2);
      g.withAlpha(
        0.34 * (1 - v) * fade,
        () => g.oval(
          cx + side * o * _w * 0.42 + sin(now * 0.9 + i) * 5,
          _h * 0.88 - o * _h * (0.45 + (i % 7) * 0.06),
          4 + o * (11 + i % 6),
          3 + o * (8 + i % 5),
          i % 3 == 0 ? 0xF2EEF4 : 0xD8D4DC,
        ),
      );
    }
  }
}
