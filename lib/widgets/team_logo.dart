import 'package:material_ui/material_ui.dart';

part 'league_logos.dart';

/// Original vector logos for every club in the league. They are drawn in code
/// on a 100 x 100 canvas, so they stay sharp at any size.
class TeamLogo extends StatelessWidget {
  const TeamLogo(this.teamId, {super.key, this.size = 96});
  final String teamId;
  final double size;

  static const _painters = <String, CustomPainter>{
    't0': _WardensLogo(),
    't1': _KrakensLogo(),
    't2': _LumberjacksLogo(),
    't3': _IceHawksLogo(),
    't4': _MarinersLogo(),
    't5': _YetisLogo(),
    't6': _RamsLogo(),
    't7': _LoonsLogo(),
    't8': _ForgeLogo(),
    't9': _FoxesLogo(),
    't10': _RoyalsLogo(),
    't11': _VoyageursLogo(),
    't12': _SentinelsLogo(),
    't13': _CometsLogo(),
    't14': _WolvesLogo(),
    't15': _AvalancheKingsLogo(),
  };

  static bool has(String teamId) => _painters.containsKey(teamId);

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _painters[teamId],
      );
}

abstract class _Logo extends CustomPainter {
  const _Logo();

  void draw(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    draw(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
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

Path _polygon(List<(double, double)> points) {
  final path = Path()..moveTo(points.first.$1, points.first.$2);
  for (final (x, y) in points.skip(1)) {
    path.lineTo(x, y);
  }
  return path..close();
}

/// A watchtower under the northern lights, on a shield.
class _WardensLogo extends _Logo {
  const _WardensLogo();

  @override
  void draw(Canvas canvas) {
    final shield = Path()
      ..moveTo(50, 3)
      ..lineTo(91, 14)
      ..lineTo(91, 50)
      ..cubicTo(91, 74, 74, 89, 50, 98)
      ..cubicTo(26, 89, 9, 74, 9, 50)
      ..lineTo(9, 14)
      ..close();
    canvas.drawPath(shield, _fill(0xFF0D2B52));
    canvas.save();
    canvas.clipPath(shield);
    canvas.drawPath(
        Path()
          ..moveTo(4, 36)
          ..cubicTo(28, 10, 48, 46, 96, 18),
        _line(0xFF2EE6A6, 7));
    canvas.drawPath(
        Path()
          ..moveTo(4, 48)
          ..cubicTo(34, 24, 56, 56, 96, 32),
        _line(0xFF35B8F0, 5));
    canvas.restore();
    // Tower with battlements.
    canvas.drawPath(
        _polygon(const [
          (36, 82), (39, 48), (34, 48), (34, 34), (41, 34), (41, 40), //
          (46, 40), (46, 34), (54, 34), (54, 40), (59, 40), (59, 34),
          (66, 34), (66, 48), (61, 48), (64, 82),
        ]),
        _fill(0xFFF2F6FA));
    canvas.drawRRect(
        RRect.fromRectAndCorners(const Rect.fromLTRB(45, 66, 55, 82),
            topLeft: const Radius.circular(5),
            topRight: const Radius.circular(5)),
        _fill(0xFF0D2B52));
    canvas.drawRect(
        const Rect.fromLTRB(46.5, 51, 53.5, 59), _fill(0xFFFFC947));
    canvas.drawPath(shield, _line(0xFFB9D6F2, 3.5));
  }
}

/// A kraken with curling arms.
class _KrakensLogo extends _Logo {
  const _KrakensLogo();

  @override
  void draw(Canvas canvas) {
    const centre = Offset(50, 50);
    canvas.drawCircle(centre, 47, _fill(0xFF07352F));
    const skin = 0xFF3DDBC0;
    final arms = [
      Path()
        ..moveTo(38, 56)
        ..cubicTo(30, 76, 12, 76, 14, 58)
        ..cubicTo(15, 50, 25, 51, 23, 59),
      Path()
        ..moveTo(44, 60)
        ..cubicTo(44, 78, 32, 90, 24, 80),
      Path()
        ..moveTo(50, 60)
        ..cubicTo(57, 72, 40, 84, 52, 90),
      Path()
        ..moveTo(56, 60)
        ..cubicTo(56, 78, 68, 90, 76, 80),
      Path()
        ..moveTo(62, 56)
        ..cubicTo(70, 76, 88, 76, 86, 58)
        ..cubicTo(85, 50, 75, 51, 77, 59),
    ];
    for (final arm in arms) {
      canvas.drawPath(arm, _line(skin, 6.5));
    }
    final head = Path()
      ..moveTo(50, 11)
      ..cubicTo(70, 11, 76, 31, 70, 47)
      ..cubicTo(67, 55, 68, 59, 63, 62)
      ..lineTo(37, 62)
      ..cubicTo(32, 59, 33, 55, 30, 47)
      ..cubicTo(24, 31, 30, 11, 50, 11)
      ..close();
    canvas.drawPath(head, _fill(skin));
    for (final x in const [40.0, 60.0]) {
      canvas.drawOval(Rect.fromCenter(
          center: Offset(x, 45), width: 13, height: 10), _fill(0xFFFFD34E));
      canvas.drawOval(Rect.fromCenter(
          center: Offset(x, 45), width: 4, height: 9), _fill(0xFF07352F));
    }
    // Furrowed brow.
    canvas.drawLine(
        const Offset(31, 35), const Offset(46, 41), _line(0xFF07352F, 3.5));
    canvas.drawLine(
        const Offset(69, 35), const Offset(54, 41), _line(0xFF07352F, 3.5));
    canvas.drawCircle(centre, 47, _line(0xFF9BEFE0, 3.5));
  }
}

/// An angular wolf's head on a hexagon.
class _WolvesLogo extends _Logo {
  const _WolvesLogo();

  @override
  void draw(Canvas canvas) {
    final badge = _polygon(const [
      (50, 3), (92, 27), (92, 73), (50, 97), (8, 73), (8, 27), //
    ]);
    canvas.drawPath(badge, _fill(0xFF6E1717));
    canvas.drawPath(
        _polygon(const [
          (22, 15), (39, 33), (50, 30), (61, 33), (78, 15), (76, 44), //
          (84, 57), (70, 62), (62, 74), (50, 87), (38, 74), (30, 62),
          (16, 57), (24, 44),
        ]),
        _fill(0xFFD9DEE3));
    // Inner ears.
    for (final ear in const [
      [(26.0, 24.0), (35.0, 35.0), (27.0, 40.0)],
      [(74.0, 24.0), (65.0, 35.0), (73.0, 40.0)],
    ]) {
      canvas.drawPath(_polygon(ear), _fill(0xFF4A5058));
    }
    // Face shading down to the muzzle.
    canvas.drawPath(
        _polygon(const [
          (50, 36), (56, 55), (63, 66), (50, 87), (37, 66), (44, 55), //
        ]),
        _fill(0xFFFFFFFF));
    for (final eye in const [
      [(30.0, 49.0), (44.0, 53.0), (39.0, 58.0)],
      [(70.0, 49.0), (56.0, 53.0), (61.0, 58.0)],
    ]) {
      canvas.drawPath(_polygon(eye), _fill(0xFFFFB300));
    }
    canvas.drawPath(
        _polygon(const [(43, 72), (57, 72), (50, 80)]), _fill(0xFF23272D));
    canvas.drawPath(badge, _line(0xFFF0B4A8, 3.5));
  }
}
