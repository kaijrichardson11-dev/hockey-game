import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

/// The emblem for a mascot built with the Team Builder: a badge in the
/// mascot's colours with the mascot's own motif on it. Drawn in code on a
/// 100 x 100 canvas, so it stays sharp at any size.
class MascotLogo extends StatelessWidget {
  const MascotLogo(this.mascot, {super.key, this.size = 96});
  final Mascot mascot;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _MascotPainter(mascot),
      );
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter(this.mascot);
  final Mascot mascot;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final palette = paletteOf(mascot);
    canvas.drawCircle(const Offset(50, 50), 48, _fill(palette[1]));
    canvas.drawCircle(const Offset(50, 50), 41, _fill(palette[0]));
    canvas.drawCircle(const Offset(50, 50), 41, _line(palette[3], 3));
    _motif(canvas, mascot.icon, palette);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MascotPainter oldDelegate) =>
      oldDelegate.mascot != mascot;
}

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

/// Draws the motif called [icon]. Each of the thirty-two motifs is its own
/// shape, so no two mascots look the same.
void _motif(Canvas c, String icon, List<int> palette) {
  final light = _fill(palette[2]);
  final accent = _fill(palette[3]);
  final deep = _fill(palette[1]);
  final white = _fill(0xFFFFFFFF);
  Paint stroke(double w, [int? colour]) => _line(colour ?? palette[2], w);

  switch (icon) {
    case 'mountain': // Avalanche: a snowy peak with a slide below it.
      c.drawPath(_poly(const [(16, 76), (44, 30), (72, 76)]), light);
      c.drawPath(_poly(const [(40, 42), (44, 30), (48, 42), (44, 38)]), white);
      c.drawPath(_poly(const [(48, 76), (66, 48), (84, 76)]), accent);
    case 'crown': // Royals.
      c.drawPath(
          _poly(const [
            (24, 66), (20, 34), (38, 50), (50, 28), (62, 50), (80, 34),
            (76, 66),
          ]),
          light);
      c.drawRect(const Rect.fromLTRB(24, 66, 76, 74), accent);
    case 'paw': // Wolves.
      for (final (x, y) in const [(33.0, 40.0), (44.0, 30.0), (56.0, 30.0), (67.0, 40.0)]) {
        c.drawCircle(Offset(x, y), 6.5, light);
      }
      c.drawOval(const Rect.fromLTWH(30, 52, 40, 28), light);
    case 'bear': // Bears.
      c.drawCircle(const Offset(50, 54), 17, light);
      c.drawCircle(const Offset(34, 38), 8, light);
      c.drawCircle(const Offset(66, 38), 8, light);
      c.drawCircle(const Offset(50, 62), 7, accent);
    case 'wings': // Hawks.
      c.drawPath(_poly(const [(50, 50), (16, 30), (28, 68), (50, 60)]), light);
      c.drawPath(_poly(const [(50, 50), (84, 30), (72, 68), (50, 60)]), light);
      c.drawPath(_poly(const [(50, 50), (30, 46), (50, 56), (70, 46)]), accent);
    case 'bolt': // Storm.
      c.drawPath(
          _poly(const [
            (58, 18), (28, 56), (47, 56), (40, 82), (72, 42), (53, 42), (60, 18),
          ]),
          light);
    case 'anchor': // Pirates.
      c.drawCircle(const Offset(50, 28), 6, stroke(5));
      c.drawLine(const Offset(50, 34), const Offset(50, 76), stroke(6));
      c.drawLine(const Offset(34, 46), const Offset(66, 46), stroke(6));
      c.drawArc(const Rect.fromLTWH(26, 52, 48, 40), 0, math.pi, false,
          stroke(6));
    case 'sword': // Knights.
      c.drawPath(
          _poly(const [(50, 16), (57, 22), (57, 62), (43, 62), (43, 22)]),
          light);
      c.drawRect(const Rect.fromLTRB(32, 60, 68, 67), accent);
      c.drawRect(const Rect.fromLTRB(46, 67, 54, 82), light);
    case 'pickaxe': // Miners.
      c.drawArc(const Rect.fromLTWH(20, 20, 60, 42), math.pi, math.pi, false,
          stroke(7));
      c.drawLine(const Offset(50, 40), const Offset(50, 82), stroke(7));
    case 'axe': // Lumberjacks.
      c.drawPath(
          _poly(const [(40, 28), (70, 28), (80, 46), (62, 60), (40, 60)]),
          light);
      c.drawRect(const Rect.fromLTRB(46, 58, 54, 84), accent);
    case 'arrow': // Falcons: a bird stooping on its prey.
      c.drawPath(
          _poly(const [
            (50, 82), (28, 58), (42, 58), (42, 20), (58, 20), (58, 58), (72, 58),
          ]),
          light);
    case 'comet': // Comets.
      c.drawPath(_poly(const [(52, 46), (14, 76), (24, 82), (66, 52)]), accent);
      c.drawCircle(const Offset(62, 38), 15, light);
    case 'volcano': // Volcanoes.
      c.drawPath(
          _poly(const [(16, 76), (40, 44), (60, 44), (84, 76)]), light);
      c.drawOval(const Rect.fromLTWH(38, 40, 24, 8), accent);
      c.drawPath(_poly(const [(44, 40), (50, 16), (56, 40)]), accent);
    case 'spiral': // Tornadoes.
      for (final (y, w) in const [(30.0, 60.0), (46.0, 46.0), (62.0, 32.0)]) {
        c.drawLine(Offset(50 - w / 2, y), Offset(50 + w / 2, y), stroke(6));
      }
      c.drawLine(const Offset(50, 72), const Offset(50, 84), stroke(6));
    case 'fin': // Sharks.
      c.drawPath(_poly(const [(28, 72), (44, 26), (68, 72)]), light);
      c.drawRect(const Rect.fromLTRB(16, 72, 84, 80), accent);
    case 'horseshoe': // Stallions.
      c.drawArc(const Rect.fromLTWH(26, 28, 48, 48), math.pi, math.pi, false,
          stroke(9));
      for (final (x, y) in const [(30.0, 46.0), (70.0, 46.0)]) {
        c.drawCircle(Offset(x, y), 3, accent);
      }
    case 'lighthouse': // Beacons.
      c.drawPath(
          _poly(const [(40, 80), (45, 36), (55, 36), (60, 80)]), light);
      c.drawRect(const Rect.fromLTRB(42, 26, 58, 36), accent);
      c.drawPath(_poly(const [(58, 28), (90, 16), (90, 40)]), accent);
    case 'compass': // Pioneers.
      c.drawCircle(const Offset(50, 50), 25, stroke(4));
      c.drawPath(
          _poly(const [(50, 26), (58, 50), (50, 74), (42, 50)]), light);
      c.drawCircle(const Offset(50, 50), 4, accent);
    case 'rocket': // Rockets.
      c.drawPath(
          _poly(const [(50, 16), (62, 46), (62, 70), (38, 70), (38, 46)]),
          light);
      c.drawPath(_poly(const [(38, 58), (25, 74), (38, 74)]), accent);
      c.drawPath(_poly(const [(62, 58), (75, 74), (62, 74)]), accent);
      c.drawPath(_poly(const [(44, 72), (50, 88), (56, 72)]), accent);
    case 'column': // Titans.
      c.drawRect(const Rect.fromLTRB(26, 22, 74, 30), light);
      for (final x in const [34.0, 46.0, 58.0]) {
        c.drawRect(Rect.fromLTRB(x, 32, x + 6, 70), light);
      }
      c.drawRect(const Rect.fromLTRB(26, 70, 74, 78), accent);
    case 'helmet': // Vikings.
      c.drawArc(const Rect.fromLTWH(26, 30, 48, 48), math.pi, math.pi, true,
          light);
      c.drawPath(_poly(const [(28, 42), (12, 20), (22, 18), (36, 44)]), accent);
      c.drawPath(_poly(const [(72, 42), (88, 20), (78, 18), (64, 44)]), accent);
    case 'claws': // Wildcats.
      c.drawLine(const Offset(30, 24), const Offset(44, 76), stroke(6));
      c.drawLine(const Offset(50, 20), const Offset(60, 80), stroke(6));
      c.drawLine(const Offset(70, 24), const Offset(84, 72), stroke(6));
    case 'gear': // Ironclads.
      c.drawCircle(const Offset(50, 50), 22, light);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        c.drawCircle(
            Offset(50 + 27 * math.cos(a), 50 + 27 * math.sin(a)), 6, light);
      }
      c.drawCircle(const Offset(50, 50), 9, deep);
    case 'leaf': // Maples.
      c.drawPath(
          _poly(const [
            (50, 16), (56, 34), (72, 28), (64, 44), (80, 56), (60, 60), (56, 78),
            (50, 70), (44, 78), (40, 60), (20, 56), (36, 44), (28, 28), (44, 34),
          ]),
          light);
    case 'waves': // Mariners.
      for (final y in const [36.0, 52.0, 68.0]) {
        final path = Path()
          ..moveTo(18, y)
          ..quadraticBezierTo(34, y - 10, 50, y)
          ..quadraticBezierTo(66, y + 10, 82, y);
        c.drawPath(path, stroke(6, y == 52 ? palette[3] : palette[2]));
      }
    case 'snowflake': // Glaciers.
      for (var i = 0; i < 3; i++) {
        final a = i * math.pi / 3;
        c.drawLine(
            Offset(50 - 28 * math.cos(a), 50 - 28 * math.sin(a)),
            Offset(50 + 28 * math.cos(a), 50 + 28 * math.sin(a)),
            stroke(6));
      }
      c.drawCircle(const Offset(50, 50), 6, accent);
    case 'sun': // Suns.
      c.drawCircle(const Offset(50, 50), 16, light);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        c.drawLine(
            Offset(50 + 24 * math.cos(a), 50 + 24 * math.sin(a)),
            Offset(50 + 36 * math.cos(a), 50 + 36 * math.sin(a)),
            stroke(5, palette[3]));
      }
    case 'hexagon': // Hornets.
      final hex = [
        for (var i = 0; i < 6; i++)
          (50 + 28 * math.cos(i * math.pi / 3), 50 + 28 * math.sin(i * math.pi / 3))
      ];
      c.drawPath(_poly(hex), light);
      c.drawPath(
          _poly([
            for (final (x, y) in hex) (50 + (x - 50) * .5, 50 + (y - 50) * .5)
          ]),
          deep);
    case 'tusks': // Mammoths.
      c.drawPath(
          Path()
            ..moveTo(34, 72)
            ..quadraticBezierTo(18, 44, 40, 28),
          stroke(8));
      c.drawPath(
          Path()
            ..moveTo(66, 72)
            ..quadraticBezierTo(82, 44, 60, 28),
          stroke(8));
      c.drawCircle(const Offset(50, 56), 12, accent);
    case 'eye': // Cougars.
      c.drawOval(const Rect.fromLTWH(22, 37, 56, 26), light);
      c.drawCircle(const Offset(50, 50), 9, deep);
      c.drawCircle(const Offset(53, 47), 3, white);
    case 'feather': // Ravens.
      c.drawPath(
          _poly(const [(50, 16), (62, 40), (56, 74), (50, 84), (44, 74), (38, 40)]),
          light);
      c.drawLine(const Offset(50, 84), const Offset(50, 22), stroke(2, palette[1]));
    case 'antlers': // Stags.
      c.drawLine(const Offset(50, 80), const Offset(50, 40), stroke(5));
      c.drawLine(const Offset(50, 58), const Offset(30, 40), stroke(4));
      c.drawLine(const Offset(50, 50), const Offset(70, 32), stroke(4));
      c.drawLine(const Offset(30, 40), const Offset(26, 22), stroke(4));
      c.drawLine(const Offset(70, 32), const Offset(74, 16), stroke(4));
    default:
      c.drawCircle(const Offset(50, 50), 16, light);
  }
}
