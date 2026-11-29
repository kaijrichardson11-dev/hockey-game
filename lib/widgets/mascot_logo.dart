import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

/// The crest for a mascot built with the Team Builder: a shield in the club's
/// colours, with a band across the top and a trim just inside its edge, and the
/// mascot's motif on it in white with a dark outline, as on a hockey crest.
/// Drawn in code on a 100 x 100 canvas, so it stays sharp at any size.
class MascotLogo extends StatelessWidget {
  const MascotLogo(this.mascot, {super.key, this.size = 96});
  final Mascot mascot;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _CrestPainter(mascot),
      );
}

class _CrestPainter extends CustomPainter {
  const _CrestPainter(this.mascot);
  final Mascot mascot;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final palette = paletteOf(mascot);
    // The dark edge, then the club colour inside it.
    canvas.drawPath(_shield(0), _fill(palette[1]));
    canvas.drawPath(_shield(3), _fill(palette[0]));
    // A band across the top, in the lighter tint.
    canvas.save();
    canvas.clipPath(_shield(3));
    canvas.drawRect(const Rect.fromLTRB(0, 12, 100, 31), _fill(palette[2]));
    canvas.restore();
    // A thin trim just inside the edge.
    canvas.drawPath(_shield(7), _line(palette[3], 1.6));
    _motif(canvas, mascot.icon, palette[1]);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CrestPainter oldDelegate) =>
      oldDelegate.mascot != mascot;
}

const _white = 0xFFFFFFFF;

Paint _fill(int color) => Paint()
  ..color = Color(color)
  ..isAntiAlias = true;

Paint _line(int color, double width) => Paint()
  ..color = Color(color)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..isAntiAlias = true;

/// A crest shield, [inset] in from the outer edge.
Path _shield(double inset) {
  final l = 14 + inset;
  final r = 86 - inset;
  final t = 12 + inset;
  final b = 94 - inset;
  return Path()
    ..moveTo(l, t)
    ..lineTo(r, t)
    ..lineTo(r, 50)
    ..quadraticBezierTo(r - 2, b - 14, 50, b)
    ..quadraticBezierTo(l + 2, b - 14, l, 50)
    ..close();
}

Path _poly(List<(double, double)> points) {
  final path = Path()..moveTo(points.first.$1, points.first.$2);
  for (final (x, y) in points.skip(1)) {
    path.lineTo(x, y);
  }
  return path..close();
}

Path _circle(double x, double y, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

Path _ellipse(double x, double y, double rx, double ry) => Path()
  ..addOval(Rect.fromCenter(
      center: Offset(x, y), width: rx * 2, height: ry * 2));

/// A white shape with a dark outline.
void _shape(Canvas c, Path p, int outline) {
  c.drawPath(p, _line(outline, 3.4));
  c.drawPath(p, _fill(_white));
}

/// A white bar of [width], with a dark outline. For arms, lines and rings.
void _bar(Canvas c, Path p, double width, int outline) {
  c.drawPath(p, _line(outline, width + 3.4));
  c.drawPath(p, _line(_white, width));
}

/// A detail in the dark colour.
void _dark(Canvas c, Path p, int outline) => c.drawPath(p, _fill(outline));

/// A thin dark line across a white shape.
void _groove(Canvas c, Path p, double width, int outline) =>
    c.drawPath(p, _line(outline, width));

Offset _at(double cx, double cy, double r, double angle) =>
    Offset(cx + r * math.cos(angle), cy + r * math.sin(angle));

/// Draws the motif called [icon] in white on the crest. Each of the
/// thirty-two motifs is its own silhouette, so no two crests look the same.
void _motif(Canvas c, String icon, int deep) {
  switch (icon) {
    case 'mountain': // Avalanche: two snowy peaks.
      _shape(c, _poly(const [(14, 74), (38, 32), (52, 56), (60, 44), (86, 74)]),
          deep);
      _dark(c, _poly(const [(38, 32), (30, 46), (38, 42), (44, 48), (50, 40)]),
          deep);
      _dark(c, _poly(const [(60, 44), (56, 52), (62, 50), (68, 56), (74, 50)]),
          deep);
    case 'crown': // Royals.
      _shape(c,
          _poly(const [
            (24, 70), (20, 34), (38, 50), (50, 28), (62, 50), (80, 34), (76, 70),
          ]),
          deep);
      _shape(c, _poly(const [(24, 70), (76, 70), (76, 78), (24, 78)]), deep);
      for (final (x, y) in const [(20.0, 34.0), (50.0, 28.0), (80.0, 34.0)]) {
        _dark(c, _circle(x, y, 3.5), deep);
      }
    case 'paw': // Wolves: a wolf's head.
      _shape(
          c,
          Path()
            ..moveTo(30, 44)
            ..lineTo(42, 36)
            ..lineTo(58, 36)
            ..lineTo(70, 44)
            ..quadraticBezierTo(78, 62, 62, 72)
            ..lineTo(50, 78)
            ..lineTo(38, 72)
            ..quadraticBezierTo(22, 62, 30, 44)
            ..close(),
          deep);
      _dark(c, _ellipse(40, 52, 3.5, 2.5), deep);
      _dark(c, _ellipse(60, 52, 3.5, 2.5), deep);
      _dark(c, _poly(const [(46, 66), (54, 66), (50, 72)]), deep);
    case 'bear': // Bears: a bear's head with round ears.
      _shape(c, _circle(30, 38, 8), deep);
      _shape(c, _circle(70, 38, 8), deep);
      _shape(c, _circle(50, 52, 20), deep);
      _shape(c, _ellipse(50, 64, 9, 7), deep);
      _dark(c, _circle(43, 46, 2.8), deep);
      _dark(c, _circle(57, 46, 2.8), deep);
      _dark(c, _ellipse(50, 60, 3, 2.4), deep);
    case 'wings': // Hawks: a head with a hooked beak, and wings.
      _shape(c, _poly(const [(18, 70), (36, 50), (44, 60), (40, 76)]), deep);
      _shape(c, _poly(const [(82, 70), (64, 50), (56, 60), (60, 76)]), deep);
      _shape(c, _circle(50, 44, 14), deep);
      _shape(c, _poly(const [(58, 38), (74, 44), (70, 50), (62, 50)]), deep);
      _dark(c, _circle(44, 40, 2.8), deep);
    case 'bolt': // Storm: a lightning bolt.
      _shape(c,
          _poly(const [
            (58, 22), (30, 56), (48, 56), (40, 80), (70, 44), (52, 44), (62, 22),
          ]),
          deep);
    case 'anchor': // Pirates.
      _bar(c, _circle(50, 28, 5), 3, deep);
      _bar(c, Path()..moveTo(50, 35)..lineTo(50, 74), 5, deep);
      _bar(c, Path()..moveTo(36, 44)..lineTo(64, 44), 5, deep);
      _bar(c, Path()..addArc(const Rect.fromLTWH(26, 46, 48, 38), 0, math.pi),
          5, deep);
    case 'sword': // Knights.
      _shape(c, _poly(const [(50, 16), (57, 24), (57, 60), (43, 60), (43, 24)]),
          deep);
      _shape(c, _poly(const [(30, 60), (70, 60), (70, 67), (30, 67)]), deep);
      _shape(c, _poly(const [(46, 67), (54, 67), (54, 80), (46, 80)]), deep);
      _dark(c, _circle(50, 84, 4), deep);
    case 'pickaxe': // Miners.
      _bar(c, Path()..addArc(const Rect.fromLTWH(20, 22, 60, 40), math.pi, math.pi),
          8, deep);
      _bar(c, Path()..moveTo(50, 40)..lineTo(50, 82), 6, deep);
    case 'axe': // Lumberjacks: a double-bitted axe.
      _bar(c, Path()..moveTo(50, 30)..lineTo(50, 84), 6, deep);
      _shape(c, _poly(const [(24, 34), (46, 30), (50, 46), (46, 58), (24, 54), (30, 44)]),
          deep);
      _shape(c, _poly(const [(76, 34), (54, 30), (50, 46), (54, 58), (76, 54), (70, 44)]),
          deep);
    case 'arrow': // Falcons: a falcon with its wings swept back.
      _shape(c, _poly(const [(42, 46), (18, 56), (20, 62), (44, 58)]), deep);
      _shape(c, _poly(const [(58, 46), (82, 56), (80, 62), (56, 58)]), deep);
      _shape(c,
          _poly(const [(50, 20), (58, 44), (56, 66), (50, 78), (44, 66), (42, 44)]),
          deep);
      _dark(c, _circle(50, 36, 2.6), deep);
    case 'comet': // Comets.
      _shape(c, _poly(const [(52, 46), (14, 78), (24, 84), (64, 54)]), deep);
      _shape(c, _circle(62, 38, 14), deep);
    case 'volcano': // Volcanoes: a cone, a crater, lava and rocks.
      _shape(c,
          _poly(const [(14, 78), (40, 44), (44, 40), (56, 40), (60, 44), (86, 78)]),
          deep);
      _dark(c, _ellipse(50, 40, 8, 3), deep);
      _groove(c, Path()..moveTo(46, 44)..lineTo(38, 70), 3, deep);
      _groove(c, Path()..moveTo(54, 44)..lineTo(62, 68), 3, deep);
      for (final (x, y, r) in const [(40.0, 28.0, 4.5), (58.0, 24.0, 4.0), (50.0, 17.0, 3.5)]) {
        _shape(c, _circle(x, y, r), deep);
      }
    case 'spiral': // Tornadoes: a funnel with bands across it.
      _shape(c, _poly(const [(30, 24), (70, 24), (56, 78), (44, 78)]), deep);
      for (final (y, w) in const [(36.0, 24.0), (50.0, 16.0), (62.0, 9.0)]) {
        _groove(
            c,
            Path()
              ..moveTo(50 - w, y)
              ..lineTo(50 + w, y),
            2.6,
            deep);
      }
    case 'fin': // Sharks: a fin above the water.
      _shape(c, _poly(const [(26, 72), (42, 24), (54, 48), (70, 72)]), deep);
      _shape(c, _poly(const [(14, 70), (86, 70), (86, 82), (14, 82)]), deep);
    case 'horseshoe': // Stallions.
      _bar(c,
          Path()
            ..addArc(
                Rect.fromCenter(center: const Offset(50, 50), width: 44, height: 44),
                0,
                math.pi),
          9, deep);
      _dark(c, _circle(34, 62, 2.4), deep);
      _dark(c, _circle(66, 62, 2.4), deep);
    case 'lighthouse': // Beacons.
      _shape(c, _poly(const [(40, 80), (45, 38), (55, 38), (60, 80)]), deep);
      _shape(c, _poly(const [(42, 26), (58, 26), (56, 38), (44, 38)]), deep);
      _dark(c, _circle(50, 31, 3), deep);
      _shape(c, _poly(const [(58, 28), (88, 16), (88, 40)]), deep);
    case 'compass': // Pioneers.
      _bar(c, _circle(50, 50, 26), 4, deep);
      _shape(c, _poly(const [(50, 26), (58, 50), (50, 74), (42, 50)]), deep);
      _dark(c, _circle(50, 50, 4), deep);
    case 'rocket': // Rockets.
      _shape(c, _poly(const [(50, 16), (62, 42), (62, 68), (38, 68), (38, 42)]),
          deep);
      _shape(c, _poly(const [(38, 54), (24, 72), (38, 72)]), deep);
      _shape(c, _poly(const [(62, 54), (76, 72), (62, 72)]), deep);
      _dark(c, _circle(50, 46, 5), deep);
      _dark(c, _poly(const [(44, 70), (50, 88), (56, 70)]), deep);
    case 'column': // Titans: a column with its capital and base.
      _shape(c, _poly(const [(24, 22), (76, 22), (76, 30), (24, 30)]), deep);
      for (final x in const [34.0, 46.0, 58.0]) {
        _shape(c, _poly([(x, 32), (x + 8, 32), (x + 8, 70), (x, 70)]), deep);
      }
      _shape(c, _poly(const [(24, 70), (76, 70), (76, 78), (24, 78)]), deep);
    case 'helmet': // Vikings: a horned helmet.
      _shape(c, Path()..addArc(const Rect.fromLTWH(28, 30, 44, 44), math.pi, math.pi)..close(),
          deep);
      _shape(c, _poly(const [(30, 42), (14, 20), (24, 18), (38, 42)]), deep);
      _shape(c, _poly(const [(70, 42), (86, 20), (76, 18), (62, 42)]), deep);
      _dark(c, _poly(const [(46, 46), (54, 46), (54, 72), (46, 72)]), deep);
    case 'claws': // Wildcats: three claw slashes.
      _bar(c, Path()..moveTo(28, 24)..lineTo(42, 76), 7, deep);
      _bar(c, Path()..moveTo(50, 20)..lineTo(58, 80), 7, deep);
      _bar(c, Path()..moveTo(72, 24)..lineTo(84, 72), 7, deep);
    case 'gear': // Ironclads.
      _shape(c, _circle(50, 50, 20), deep);
      for (var i = 0; i < 8; i++) {
        final p = _at(50, 50, 27, i * math.pi / 4);
        _shape(c, _circle(p.dx, p.dy, 6), deep);
      }
      _dark(c, _circle(50, 50, 8), deep);
    case 'leaf': // Maples: a maple leaf.
      _shape(c,
          _poly(const [
            (50, 16), (56, 34), (72, 28), (64, 44), (80, 56), (60, 60), (56, 78),
            (50, 70), (44, 78), (40, 60), (20, 56), (36, 44), (28, 28), (44, 34),
          ]),
          deep);
    case 'waves': // Mariners: three waves.
      for (final y in const [36.0, 52.0, 68.0]) {
        _bar(
            c,
            Path()
              ..moveTo(18, y)
              ..quadraticBezierTo(34, y - 10, 50, y)
              ..quadraticBezierTo(66, y + 10, 82, y),
            6,
            deep);
      }
    case 'snowflake': // Glaciers.
      for (var i = 0; i < 3; i++) {
        final a = _at(50, 50, 28, i * math.pi / 3);
        final b = _at(50, 50, 28, i * math.pi / 3 + math.pi);
        _bar(c, Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy), 6, deep);
      }
      _shape(c, _circle(50, 50, 6), deep);
    case 'sun': // Suns.
      for (var i = 0; i < 8; i++) {
        final a = _at(50, 50, 24, i * math.pi / 4);
        final b = _at(50, 50, 36, i * math.pi / 4);
        _bar(c, Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy), 5, deep);
      }
      _shape(c, _circle(50, 50, 16), deep);
    case 'hexagon': // Hornets: a hexagon with an inner hexagon.
      final hex = [for (var i = 0; i < 6; i++) _at(50, 50, 28, i * math.pi / 3)];
      _shape(c, _poly([for (final p in hex) (p.dx, p.dy)]), deep);
      _dark(c,
          _poly([for (final p in hex) (50 + (p.dx - 50) * .5, 50 + (p.dy - 50) * .5)]),
          deep);
    case 'tusks': // Mammoths: two tusks and a head.
      _bar(c, Path()..moveTo(34, 72)..quadraticBezierTo(16, 44, 40, 26), 8, deep);
      _bar(c, Path()..moveTo(66, 72)..quadraticBezierTo(84, 44, 60, 26), 8, deep);
      _shape(c, _circle(50, 56, 12), deep);
    case 'eye': // Cougars: a watchful eye.
      _shape(c, _ellipse(50, 50, 28, 14), deep);
      _dark(c, _circle(50, 50, 9), deep);
      _shape(c, _circle(53, 47, 3), deep);
    case 'feather': // Ravens: a long feather.
      _shape(c,
          _poly(const [(50, 16), (62, 40), (56, 74), (50, 84), (44, 74), (38, 40)]),
          deep);
      _groove(c, Path()..moveTo(50, 84)..lineTo(50, 22), 2, deep);
    case 'antlers': // Stags.
      _bar(c, Path()..moveTo(50, 80)..lineTo(50, 40), 5, deep);
      _bar(c, Path()..moveTo(50, 58)..lineTo(30, 40), 4, deep);
      _bar(c, Path()..moveTo(50, 50)..lineTo(70, 32), 4, deep);
      _bar(c, Path()..moveTo(30, 40)..lineTo(26, 22), 4, deep);
      _bar(c, Path()..moveTo(70, 32)..lineTo(74, 16), 4, deep);
    default:
      _shape(c, _circle(50, 50, 16), deep);
  }
}
