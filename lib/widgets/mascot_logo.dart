import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

/// The crest for a club built with the Team Builder. It follows the original
/// clubs' logos: a bright badge (a shield, a roundel or a hexagon) in the club
/// colour with a light rim, and a bold motif in white, gold and the club's
/// other colours, with dark detail. Drawn in code on a 100 x 100 canvas, so it
/// stays sharp at any size.
class MascotLogo extends StatelessWidget {
  const MascotLogo(this.mascot, {super.key, this.size = 96});
  final Mascot mascot;
  final double size;

  /// Logos drawn for clubs in the picture set. A club without one gets the
  /// drawn crest below.
  static const _pictures = {
    'Comets': 'assets/logos/comets.webp',
    'Sharks': 'assets/logos/sharks.webp',
    'Tornadoes': 'assets/logos/tornadoes.webp',
    'Volcanoes': 'assets/logos/volcanoes.webp',
    'Falcons': 'assets/logos/falcons.webp',
    'Stallions': 'assets/logos/stallions.webp',
    'Knights': 'assets/logos/knights.webp',
    'Lumberjacks': 'assets/logos/lumberjacks.webp',
    'Miners': 'assets/logos/miners.webp',
    'Pirates': 'assets/logos/pirates.webp',
    'Storm': 'assets/logos/storm.webp',
    'Royals': 'assets/logos/royals.webp',
    'Wolves': 'assets/logos/wolves.webp',
    'Hawks': 'assets/logos/hawks.webp',
    'Bears': 'assets/logos/bears.webp',
    'Avalanche': 'assets/logos/avalanche.webp',
  };

  @override
  Widget build(BuildContext context) {
    final picture = _pictures[mascot.name];
    if (picture != null) {
      return Image.asset(picture,
          width: size, height: size, fit: BoxFit.contain);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _CrestPainter(mascot),
    );
  }
}

class _CrestPainter extends CustomPainter {
  const _CrestPainter(this.mascot);
  final Mascot mascot;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final palette = paletteOf(mascot);
    // Three badge shapes, shared out between the mascots in turn.
    final kind = mascots.indexWhere((m) => m.name == mascot.name) % 3;
    final badge = _badge(kind);
    canvas.drawPath(badge, _fill(palette[0]));
    canvas.drawPath(badge, _line(palette[2], 3.5));
    _motif(canvas, mascot.icon, palette);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CrestPainter oldDelegate) =>
      oldDelegate.mascot != mascot;
}

const _white = 0xFFF5F7FA;
const _gold = 0xFFFFC947;
const _red = 0xFFE53935;
const _ivory = 0xFFFFF3E0;
const _ink = 0xFF15191D;
const _brown = 0xFF8D6E63;
const _silver = 0xFFCFD8DC;
const _steel = 0xFFE0E7EE;
const _fur = 0xFFC8905A;
const _cream = 0xFFF1DDBE;
const _sky = 0xFF4FC3F7;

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

Offset _at(double cx, double cy, double r, double angle) =>
    Offset(cx + r * math.cos(angle), cy + r * math.sin(angle));

/// The badge behind the motif: a shield, a roundel or a hexagon.
Path _badge(int kind) {
  switch (kind) {
    case 0:
      return Path()
        ..moveTo(10, 8)
        ..lineTo(90, 8)
        ..lineTo(90, 52)
        ..cubicTo(90, 76, 72, 90, 50, 97)
        ..cubicTo(28, 90, 10, 76, 10, 52)
        ..close();
    case 1:
      return _circle(50, 50, 47);
    default:
      return _poly(const [
        (50, 3), (92, 27), (92, 73), (50, 97), (8, 73), (8, 27),
      ]);
  }
}

/// A flat shape in [color] with a dark [outline].
void _shape(Canvas c, Path p, int color, int outline) {
  c.drawPath(p, _line(outline, 3));
  c.drawPath(p, _fill(color));
}

/// A stroke of [width] in [color], with a dark [outline] either side.
void _stroke(Canvas c, Path p, double width, int color, int outline) {
  c.drawPath(p, _line(outline, width + 3));
  c.drawPath(p, _line(color, width));
}

/// A detail in one flat colour, with no outline.
void _dot(Canvas c, Path p, int color) => c.drawPath(p, _fill(color));

/// Draws the motif called [icon] on the badge. Each of the thirty-two motifs
/// has its own silhouette, so no two crests look the same. [palette] is the
/// club's four colours: the main colour, the deep shade, the light tint and
/// the accent.
void _motif(Canvas c, String icon, List<int> palette) {
  final dark = palette[1];
  final light = palette[2];
  final accent = palette[3];
  switch (icon) {
    case 'mountain': // Avalanche: two snow-capped peaks and a sun.
      _dot(c, _circle(74, 26, 7), _gold);
      _shape(c, _poly(const [(12, 78), (38, 30), (54, 56), (62, 44), (88, 78)]),
          _white, dark);
      _dot(c, _poly(const [(38, 30), (26, 52), (38, 46), (46, 56), (54, 56)]),
          light);
      _dot(c, _poly(const [(62, 44), (56, 58), (64, 54), (70, 62), (78, 58)]),
          light);
    case 'crown': // Royals: a jewelled crown.
      _shape(
          c,
          _poly(const [
            (20, 66), (16, 32), (34, 48), (50, 22), (66, 48), (84, 32), (80, 66),
          ]),
          _gold,
          dark);
      _shape(c, _poly(const [(18, 66), (82, 66), (82, 78), (18, 78)]), _gold,
          dark);
      for (final (x, y) in const [(16.0, 30.0), (50.0, 20.0), (84.0, 30.0)]) {
        _dot(c, _circle(x, y, 4.5), 0xFFFFE082);
      }
      _dot(c, _circle(50, 56, 6), _red);
      _dot(c, _circle(32, 60, 4), 0xFF29B6F6);
      _dot(c, _circle(68, 60, 4), 0xFF29B6F6);
    case 'paw': // Wolves: a wolf's head with amber eyes.
      _shape(
          c,
          Path()
            ..moveTo(22, 22)
            ..lineTo(40, 36)
            ..lineTo(50, 33)
            ..lineTo(60, 36)
            ..lineTo(78, 22)
            ..lineTo(74, 52)
            ..quadraticBezierTo(86, 64, 64, 80)
            ..lineTo(50, 88)
            ..lineTo(36, 80)
            ..quadraticBezierTo(14, 64, 26, 52)
            ..close(),
          _white,
          dark);
      _dot(c, _poly(const [(28, 28), (40, 40), (30, 46)]), dark);
      _dot(c, _poly(const [(72, 28), (60, 40), (70, 46)]), dark);
      _dot(c, _poly(const [(30, 50), (46, 54), (38, 58)]), 0xFFFFB300);
      _dot(c, _poly(const [(70, 50), (54, 54), (62, 58)]), 0xFFFFB300);
      _dot(c, _poly(const [(44, 72), (56, 72), (50, 80)]), dark);
    case 'bear': // Bears: a bear's head with round ears.
      _shape(c, _circle(27, 34, 9), _fur, dark);
      _shape(c, _circle(73, 34, 9), _fur, dark);
      _shape(c, _circle(50, 52, 22), _fur, dark);
      _shape(c, _ellipse(50, 66, 12, 9), _cream, dark);
      _dot(c, _circle(42, 46, 3), dark);
      _dot(c, _circle(58, 46, 3), dark);
      _dot(c, _ellipse(50, 61, 4, 3), dark);
    case 'wings': // Hawks: a head with a hooked beak, and wings.
      _shape(c, _poly(const [(12, 72), (34, 46), (46, 60), (40, 82)]), _white,
          dark);
      _shape(c, _poly(const [(88, 72), (66, 46), (54, 60), (60, 82)]), _white,
          dark);
      _shape(c, _circle(50, 42, 15), _white, dark);
      _shape(c, _poly(const [(58, 34), (80, 42), (72, 50), (62, 50)]), _gold,
          dark);
      _dot(c, _circle(44, 38, 3), dark);
    case 'bolt': // Storm: a lightning bolt over a cloud.
      _shape(c, _circle(34, 62, 12), _white, dark);
      _shape(c, _circle(54, 56, 15), _white, dark);
      _shape(c, _circle(70, 64, 11), _white, dark);
      _shape(
          c,
          _poly(const [
            (58, 22), (32, 54), (48, 54), (40, 80), (70, 44), (54, 44), (64, 22),
          ]),
          _gold,
          dark);
    case 'anchor': // Pirates: a gold anchor.
      _stroke(c, _circle(50, 28, 6), 3.5, _gold, dark);
      _stroke(c, Path()..moveTo(50, 34)..lineTo(50, 76), 6, _gold, dark);
      _stroke(c, Path()..moveTo(34, 44)..lineTo(66, 44), 5.5, _gold, dark);
      _stroke(c,
          Path()..addArc(const Rect.fromLTWH(24, 46, 52, 40), 0, math.pi), 6,
          _gold, dark);
    case 'sword': // Knights: a sword with a gold guard.
      _shape(c, _poly(const [(50, 14), (58, 24), (58, 62), (42, 62), (42, 24)]),
          _steel, dark);
      _shape(c, _poly(const [(26, 60), (74, 60), (74, 68), (26, 68)]), _gold,
          dark);
      _shape(c, _poly(const [(45, 68), (55, 68), (55, 80), (45, 80)]), _brown,
          dark);
      _dot(c, _circle(50, 84, 5), _gold);
    case 'pickaxe': // Miners: a gold pick with a gem.
      _stroke(c, Path()..moveTo(50, 40)..lineTo(50, 84), 6, _brown, dark);
      _stroke(
          c,
          Path()
            ..addArc(const Rect.fromLTWH(18, 22, 64, 40), math.pi, math.pi),
          9,
          _gold,
          dark);
      _dot(c, _circle(50, 22, 4), 0xFF29B6F6);
    case 'axe': // Lumberjacks: a double-bitted axe.
      _stroke(c, Path()..moveTo(50, 30)..lineTo(50, 84), 6, _brown, dark);
      _shape(c, _poly(const [(24, 34), (46, 30), (50, 46), (46, 58), (24, 54), (30, 44)]),
          _silver, dark);
      _shape(c, _poly(const [(76, 34), (54, 30), (50, 46), (54, 58), (76, 54), (70, 44)]),
          _silver, dark);
    case 'arrow': // Falcons: a falcon with its wings swept back.
      _shape(c, _poly(const [(42, 46), (16, 56), (20, 64), (44, 60)]), _white,
          dark);
      _shape(c, _poly(const [(58, 46), (84, 56), (80, 64), (56, 60)]), _white,
          dark);
      _shape(c,
          _poly(const [(50, 18), (58, 44), (56, 66), (50, 80), (44, 66), (42, 44)]),
          _white,
          dark);
      _dot(c, _circle(46, 36, 2.4), dark);
      _dot(c, _circle(54, 36, 2.4), dark);
      _shape(c, _poly(const [(45, 44), (55, 44), (50, 53)]), _gold, dark);
    case 'comet': // Comets: a white head with gold and accent tails.
      _shape(c, _poly(const [(52, 46), (14, 78), (24, 84), (64, 54)]), _gold,
          dark);
      _stroke(c, Path()..moveTo(48, 60)..lineTo(30, 82), 3, accent, dark);
      _shape(c, _circle(62, 38, 14), _white, dark);
    case 'volcano': // Volcanoes: a cone with lava and rocks.
      _shape(c,
          _poly(const [(14, 80), (42, 44), (44, 40), (56, 40), (58, 44), (86, 80)]),
          0xFF5D4037,
          dark);
      _dot(c, _ellipse(50, 40, 8, 3.5), 0xFFFF7043);
      _stroke(c, Path()..moveTo(46, 44)..lineTo(36, 74), 3, _gold, dark);
      _stroke(c, Path()..moveTo(54, 44)..lineTo(64, 72), 3, _gold, dark);
      for (final (x, y, r) in const [
        (40.0, 26.0, 4.5), (58.0, 22.0, 4.0), (50.0, 15.0, 3.5),
      ]) {
        _shape(c, _circle(x, y, r), _silver, dark);
      }
    case 'spiral': // Tornadoes: a funnel with bands across it.
      _shape(c, _poly(const [(30, 24), (70, 24), (56, 78), (44, 78)]), _white,
          dark);
      for (final (y, w) in const [(36.0, 24.0), (50.0, 16.0), (62.0, 9.0)]) {
        c.drawPath(
            Path()
              ..moveTo(50 - w, y)
              ..lineTo(50 + w, y),
            _line(dark, 2.6));
      }
    case 'fin': // Sharks: a fin above the water.
      _shape(c, _poly(const [(26, 72), (42, 24), (54, 48), (70, 72)]), _white,
          dark);
      _shape(c, _poly(const [(12, 70), (88, 70), (88, 84), (12, 84)]), _sky,
          dark);
    case 'horseshoe': // Stallions: a gold horseshoe with its nail holes.
      _stroke(
          c,
          Path()
            ..addArc(
                Rect.fromCenter(
                    center: const Offset(50, 46), width: 44, height: 44),
                0,
                math.pi),
          10,
          _gold,
          dark);
      for (final angle in const [math.pi / 6, math.pi / 3, 2 * math.pi / 3, 5 * math.pi / 6]) {
        final hole = _at(50, 46, 22, angle);
        _dot(c, _circle(hole.dx, hole.dy, 2.2), dark);
      }
      _dot(c, _circle(50, 16, 4), _gold);
    case 'lighthouse': // Beacons: a striped tower and its beam.
      _dot(c, _poly(const [(58, 28), (90, 14), (90, 40)]), 0xFFFFF59D);
      _shape(c, _poly(const [(40, 80), (45, 38), (55, 38), (60, 80)]), _white,
          dark);
      _dot(c, _poly(const [(43, 52), (57, 52), (57.5, 60), (42.5, 60)]), _red);
      _shape(c, _poly(const [(42, 26), (58, 26), (56, 38), (44, 38)]), _gold,
          dark);
    case 'compass': // Pioneers: a compass rose with a red needle.
      _stroke(c, _circle(50, 50, 27), 5, _gold, dark);
      _shape(c, _poly(const [(50, 24), (58, 50), (42, 50)]), _red, dark);
      _shape(c, _poly(const [(50, 76), (58, 50), (42, 50)]), _white, dark);
      _dot(c, _circle(50, 50, 4.5), _gold);
    case 'rocket': // Rockets: a rocket with red fins and a gold flame.
      _shape(c, _poly(const [(38, 66), (38, 42), (50, 16), (62, 42), (62, 66)]),
          _white, dark);
      _shape(c, _poly(const [(38, 54), (22, 74), (38, 72)]), _red, dark);
      _shape(c, _poly(const [(62, 54), (78, 74), (62, 72)]), _red, dark);
      _shape(c, _circle(50, 46, 6), accent, dark);
      _shape(c, _poly(const [(44, 66), (50, 88), (56, 66)]), _gold, dark);
    case 'column': // Titans: a column with its capital and base.
      _shape(c, _poly(const [(24, 22), (76, 22), (76, 30), (24, 30)]), _gold,
          dark);
      for (final x in const [34.0, 46.0, 58.0]) {
        _shape(c, _poly([(x, 32), (x + 8, 32), (x + 8, 70), (x, 70)]), _white,
            dark);
      }
      _shape(c, _poly(const [(24, 70), (76, 70), (76, 78), (24, 78)]), _gold,
          dark);
    case 'helmet': // Vikings: a horned helmet.
      _shape(
          c,
          Path()
            ..addArc(const Rect.fromLTWH(28, 30, 44, 44), math.pi, math.pi)
            ..close(),
          _silver,
          dark);
      _shape(c, _poly(const [(30, 42), (14, 20), (24, 18), (38, 42)]), _gold,
          dark);
      _shape(c, _poly(const [(70, 42), (86, 20), (76, 18), (62, 42)]), _gold,
          dark);
      _dot(c, _poly(const [(46, 46), (54, 46), (54, 72), (46, 72)]), dark);
    case 'claws': // Wildcats: three claw slashes.
      _stroke(c, Path()..moveTo(28, 24)..lineTo(42, 76), 7, _white, dark);
      _stroke(c, Path()..moveTo(50, 20)..lineTo(58, 80), 7, _white, dark);
      _stroke(c, Path()..moveTo(72, 24)..lineTo(84, 72), 7, _white, dark);
    case 'gear': // Ironclads: a gear with a gold hub.
      for (var i = 0; i < 8; i++) {
        final tooth = _at(50, 50, 27, i * math.pi / 4);
        _shape(c, _circle(tooth.dx, tooth.dy, 6), _silver, dark);
      }
      _shape(c, _circle(50, 50, 20), _silver, dark);
      _dot(c, _circle(50, 50, 9), _gold);
    case 'leaf': // Maples: a red maple leaf with white veins.
      _shape(
          c,
          _poly(const [
            (50, 16), (56, 34), (72, 28), (64, 44), (80, 56), (60, 60), (56, 78),
            (50, 70), (44, 78), (40, 60), (20, 56), (36, 44), (28, 28), (44, 34),
          ]),
          _red,
          dark);
      c.drawPath(
          Path()
            ..moveTo(50, 70)
            ..lineTo(50, 30),
          _line(_white, 2.4));
    case 'waves': // Mariners: three waves under a gold sun.
      _dot(c, _circle(50, 30, 12), _gold);
      for (final y in const [48.0, 62.0, 76.0]) {
        _stroke(
            c,
            Path()
              ..moveTo(18, y)
              ..quadraticBezierTo(34, y - 10, 50, y)
              ..quadraticBezierTo(66, y + 10, 82, y),
            6,
            _white,
            dark);
      }
    case 'snowflake': // Glaciers: an ice flake.
      for (var i = 0; i < 3; i++) {
        final a = _at(50, 50, 28, i * math.pi / 3);
        final b = _at(50, 50, 28, i * math.pi / 3 + math.pi);
        _stroke(c, Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy), 6, _white,
            dark);
      }
      _shape(c, _circle(50, 50, 7), _sky, dark);
    case 'sun': // Suns: gold rays around a gold disc.
      for (var i = 0; i < 8; i++) {
        final a = _at(50, 50, 24, i * math.pi / 4);
        final b = _at(50, 50, 36, i * math.pi / 4);
        _stroke(c, Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy), 5, _gold,
            dark);
      }
      _shape(c, _circle(50, 50, 16), _gold, dark);
      _dot(c, _circle(50, 50, 7), _white);
    case 'hexagon': // Hornets: a honeycomb hexagon with an inner hexagon.
      final hex = [for (var i = 0; i < 6; i++) _at(50, 50, 28, i * math.pi / 3)];
      _shape(c, _poly([for (final h in hex) (h.dx, h.dy)]), _gold, dark);
      _dot(
          c,
          _poly([
            for (final h in hex) (50 + (h.dx - 50) * .5, 50 + (h.dy - 50) * .5)
          ]),
          dark);
    case 'tusks': // Mammoths: two ivory tusks and a grey head.
      _stroke(c, Path()..moveTo(34, 72)..quadraticBezierTo(16, 44, 40, 26), 8,
          _ivory, dark);
      _stroke(c, Path()..moveTo(66, 72)..quadraticBezierTo(84, 44, 60, 26), 8,
          _ivory, dark);
      _dot(c, _circle(40, 26, 3.2), _gold);
      _dot(c, _circle(60, 26, 3.2), _gold);
      _shape(c, _circle(50, 56, 13), 0xFF90A4AE, dark);
      _dot(c, _circle(45, 52, 2.2), dark);
      _dot(c, _circle(55, 52, 2.2), dark);
    case 'eye': // Cougars: a watchful gold eye.
      _shape(c, _ellipse(50, 50, 30, 16), _white, dark);
      _shape(c, _circle(50, 50, 12), _gold, dark);
      _dot(c, _ellipse(50, 50, 3.5, 8), dark);
      _dot(c, _circle(54, 46, 2.5), _white);
    case 'feather': // Ravens: a long black feather.
      _shape(c, _poly(const [(50, 14), (64, 40), (58, 74), (50, 86), (42, 74), (36, 40)]),
          _ink, _white);
      c.drawPath(
          Path()
            ..moveTo(50, 86)
            ..lineTo(50, 22),
          _line(_white, 2.2));
    case 'antlers': // Stags: ivory antlers.
      _stroke(c, Path()..moveTo(50, 80)..lineTo(50, 40), 5, _ivory, dark);
      _stroke(c, Path()..moveTo(50, 58)..lineTo(30, 40), 4, _ivory, dark);
      _stroke(c, Path()..moveTo(50, 50)..lineTo(70, 32), 4, _ivory, dark);
      _stroke(c, Path()..moveTo(30, 40)..lineTo(26, 22), 4, _ivory, dark);
      _stroke(c, Path()..moveTo(70, 32)..lineTo(74, 16), 4, _ivory, dark);
    default:
      _shape(c, _circle(50, 50, 16), _white, dark);
  }
}
