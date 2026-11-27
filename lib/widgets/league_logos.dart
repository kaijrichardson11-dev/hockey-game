part of 'team_logo.dart';

// Logos for the computer-run clubs, on the same 100 x 100 canvas.

/// A filled circle with a light rim, the base of several badges.
void _roundel(Canvas canvas, int fill, int rim) {
  const centre = Offset(50, 50);
  canvas.drawCircle(centre, 47, _fill(fill));
  canvas.drawCircle(centre, 47, _line(rim, 3.5));
}

Path _shieldPath() => Path()
  ..moveTo(10, 8)
  ..lineTo(90, 8)
  ..lineTo(90, 52)
  ..cubicTo(90, 76, 72, 90, 50, 97)
  ..cubicTo(28, 90, 10, 76, 10, 52)
  ..close();

/// A pine and a felling axe.
class _LumberjacksLogo extends _Logo {
  const _LumberjacksLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF4E342E, 0xFFD7B899);
    canvas.drawPath(
        _polygon(const [
          (50, 12), (66, 34), (58, 34), (72, 54), (62, 54), (78, 74), //
          (22, 74), (38, 54), (28, 54), (42, 34), (34, 34),
        ]),
        _fill(0xFF2E7D32));
    canvas.drawRect(const Rect.fromLTRB(45, 74, 55, 86), _fill(0xFF8D6E63));
    canvas.drawLine(
        const Offset(24, 84), const Offset(70, 32), _line(0xFFE0B67A, 6));
    canvas.drawPath(
        Path()
          ..moveTo(62, 31)
          ..lineTo(74, 20)
          ..cubicTo(86, 28, 88, 42, 80, 50)
          ..lineTo(70, 40)
          ..close(),
        _fill(0xFFE6EBEF));
  }
}

/// A hawk's head in profile.
class _IceHawksLogo extends _Logo {
  const _IceHawksLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF9E1B1B, 0xFFFFCDD2);
    // Head with swept-back feathers.
    canvas.drawPath(
        Path()
          ..moveTo(14, 34)
          ..lineTo(40, 30)
          ..cubicTo(48, 18, 72, 20, 76, 42)
          ..lineTo(66, 44)
          ..lineTo(70, 56)
          ..cubicTo(62, 74, 46, 80, 28, 82)
          ..lineTo(38, 68)
          ..lineTo(20, 70)
          ..lineTo(36, 56)
          ..lineTo(16, 54)
          ..lineTo(36, 44)
          ..close(),
        _fill(0xFFF5F7FA));
    // Hooked beak, facing right.
    canvas.drawPath(
        Path()
          ..moveTo(66, 36)
          ..cubicTo(82, 36, 90, 46, 84, 62)
          ..cubicTo(82, 54, 76, 52, 66, 52)
          ..close(),
        _fill(0xFFFFB300));
    canvas.drawPath(
        _polygon(const [(48, 38), (66, 38), (62, 46), (52, 45)]),
        _fill(0xFF263238));
    canvas.drawCircle(const Offset(59, 41.5), 2.4, _fill(0xFFFFD54F));
  }
}

/// An anchor.
class _MarinersLogo extends _Logo {
  const _MarinersLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF1A237E, 0xFFC5CAE9);
    const white = 0xFFF5F7FA;
    canvas.drawCircle(const Offset(50, 23), 8, _line(0xFFFFC947, 5));
    canvas.drawLine(const Offset(50, 31), const Offset(50, 80), _line(white, 7));
    canvas.drawLine(const Offset(34, 42), const Offset(66, 42), _line(white, 6));
    canvas.drawPath(
        Path()
          ..moveTo(22, 58)
          ..cubicTo(24, 76, 38, 82, 50, 82)
          ..cubicTo(62, 82, 76, 76, 78, 58),
        _line(white, 7));
    for (final tip in const [
      [(13.0, 64.0), (22.0, 49.0), (31.0, 63.0)],
      [(87.0, 64.0), (78.0, 49.0), (69.0, 63.0)],
    ]) {
      canvas.drawPath(_polygon(tip), _fill(white));
    }
  }
}

/// A shaggy yeti baring its teeth.
class _YetisLogo extends _Logo {
  const _YetisLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF00697A, 0xFFB2EBF2);
    canvas.drawPath(
        _polygon(const [
          (50, 12), (59, 20), (70, 17), (72, 28), (84, 33), (78, 44), //
          (88, 55), (77, 60), (82, 74), (69, 73), (66, 86), (56, 80),
          (50, 90), (44, 80), (34, 86), (31, 73), (18, 74), (23, 60),
          (12, 55), (22, 44), (16, 33), (28, 28), (30, 17), (41, 20),
        ]),
        _fill(0xFFF1F8FB));
    canvas.drawOval(
        const Rect.fromLTRB(29, 33, 71, 75), _fill(0xFF81C4D8));
    canvas.drawLine(
        const Offset(34, 40), const Offset(47, 46), _line(0xFF12333D, 4));
    canvas.drawLine(
        const Offset(66, 40), const Offset(53, 46), _line(0xFF12333D, 4));
    canvas.drawCircle(const Offset(41, 49), 3.2, _fill(0xFF12333D));
    canvas.drawCircle(const Offset(59, 49), 3.2, _fill(0xFF12333D));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTRB(37, 58, 63, 71), const Radius.circular(6)),
        _fill(0xFF12333D));
    for (final fang in const [
      [(40.0, 58.0), (47.0, 58.0), (43.5, 67.0)],
      [(53.0, 58.0), (60.0, 58.0), (56.5, 67.0)],
    ]) {
      canvas.drawPath(_polygon(fang), _fill(0xFFFFFFFF));
    }
  }
}

/// A ram with curled horns.
class _RamsLogo extends _Logo {
  const _RamsLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF37474F, 0xFFCFD8DC);
    const horn = 0xFFE0B25C;
    canvas.drawPath(
        Path()
          ..moveTo(43, 34)
          ..cubicTo(22, 12, 6, 40, 16, 58)
          ..cubicTo(24, 72, 40, 62, 33, 52)
          ..cubicTo(28, 46, 22, 51, 25, 55),
        _line(horn, 9));
    canvas.drawPath(
        Path()
          ..moveTo(57, 34)
          ..cubicTo(78, 12, 94, 40, 84, 58)
          ..cubicTo(76, 72, 60, 62, 67, 52)
          ..cubicTo(72, 46, 78, 51, 75, 55),
        _line(horn, 9));
    canvas.drawPath(
        _polygon(const [
          (38, 32), (62, 32), (65, 48), (58, 78), (50, 86), (42, 78), //
          (35, 48),
        ]),
        _fill(0xFFECEFF1));
    canvas.drawPath(
        _polygon(const [(39, 49), (47, 52), (41, 56)]), _fill(0xFF263238));
    canvas.drawPath(
        _polygon(const [(61, 49), (53, 52), (59, 56)]), _fill(0xFF263238));
    canvas.drawPath(
        _polygon(const [(44, 72), (56, 72), (50, 79)]), _fill(0xFF455A64));
  }
}

/// A loon on the water.
class _LoonsLogo extends _Logo {
  const _LoonsLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF2E7D32, 0xFFC8E6C9);
    const black = 0xFF15191D;
    // Body, neck and head.
    canvas.drawPath(
        Path()
          ..moveTo(16, 62)
          ..cubicTo(26, 52, 46, 52, 55, 56)
          ..cubicTo(58, 46, 50, 38, 54, 28)
          ..cubicTo(58, 17, 74, 18, 75, 30)
          ..lineTo(90, 34)
          ..lineTo(73, 38)
          ..cubicTo(66, 44, 76, 54, 74, 66)
          ..cubicTo(60, 76, 30, 76, 16, 62)
          ..close(),
        _fill(black));
    canvas.drawCircle(const Offset(66, 28), 3, _fill(0xFFE53935));
    // White collar and back spots.
    canvas.drawLine(
        const Offset(57, 42), const Offset(69, 45), _line(0xFFF5F7FA, 3));
    for (final spot in const [
      Offset(30, 61), Offset(38, 58), Offset(46, 61), Offset(38, 66), //
      Offset(54, 65), Offset(46, 69),
    ]) {
      canvas.drawCircle(spot, 2.1, _fill(0xFFF5F7FA));
    }
    for (final y in const [76.0, 84.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(24, y)
            ..quadraticBezierTo(33, y - 5, 42, y)
            ..quadraticBezierTo(50, y + 5, 59, y)
            ..quadraticBezierTo(68, y - 5, 76, y),
          _line(0xFF90CAF9, 3.5));
    }
  }
}

/// An anvil in front of a flame.
class _ForgeLogo extends _Logo {
  const _ForgeLogo();

  @override
  void draw(Canvas canvas) {
    final shield = _shieldPath();
    canvas.drawPath(shield, _fill(0xFFBF4A00));
    canvas.drawPath(
        Path()
          ..moveTo(50, 14)
          ..cubicTo(72, 30, 66, 40, 70, 46)
          ..cubicTo(76, 40, 74, 34, 74, 34)
          ..cubicTo(88, 52, 74, 68, 50, 68)
          ..cubicTo(26, 68, 20, 48, 36, 32)
          ..cubicTo(34, 44, 42, 46, 42, 46)
          ..cubicTo(38, 32, 50, 28, 50, 14)
          ..close(),
        _fill(0xFFFFB300));
    canvas.drawPath(
        _polygon(const [
          (20, 52), (82, 52), (82, 60), (66, 63), (60, 70), (66, 80), //
          (72, 80), (72, 85), (34, 85), (34, 80), (40, 80), (46, 70),
          (38, 64), (28, 62),
        ]),
        _fill(0xFF263238));
    canvas.drawPath(shield, _line(0xFFFFCC80, 3.5));
  }
}

/// A fox's face.
class _FoxesLogo extends _Logo {
  const _FoxesLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF3E2723, 0xFFFFAB91);
    canvas.drawPath(
        _polygon(const [
          (20, 15), (40, 32), (50, 30), (60, 32), (80, 15), (78, 50), //
          (50, 86), (22, 50),
        ]),
        _fill(0xFFE8631A));
    for (final cheek in const [
      [(22.0, 50.0), (42.0, 58.0), (50.0, 86.0)],
      [(78.0, 50.0), (58.0, 58.0), (50.0, 86.0)],
    ]) {
      canvas.drawPath(_polygon(cheek), _fill(0xFFFFF3E0));
    }
    for (final ear in const [
      [(25.0, 23.0), (36.0, 33.0), (27.0, 39.0)],
      [(75.0, 23.0), (64.0, 33.0), (73.0, 39.0)],
    ]) {
      canvas.drawPath(_polygon(ear), _fill(0xFF3E2723));
    }
    canvas.drawPath(
        _polygon(const [(32, 46), (45, 52), (37, 54)]), _fill(0xFF1B1210));
    canvas.drawPath(
        _polygon(const [(68, 46), (55, 52), (63, 54)]), _fill(0xFF1B1210));
    canvas.drawCircle(const Offset(50, 79), 4.5, _fill(0xFF1B1210));
  }
}

/// A jewelled crown.
class _RoyalsLogo extends _Logo {
  const _RoyalsLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF4A148C, 0xFFE1BEE7);
    const gold = 0xFFFFC107;
    canvas.drawPath(
        _polygon(const [
          (20, 66), (16, 32), (34, 48), (50, 22), (66, 48), (84, 32), //
          (80, 66),
        ]),
        _fill(gold));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTRB(20, 68, 80, 78), const Radius.circular(3)),
        _fill(gold));
    for (final tip in const [Offset(16, 30), Offset(50, 20), Offset(84, 30)]) {
      canvas.drawCircle(tip, 5, _fill(0xFFFFE082));
    }
    canvas.drawCircle(const Offset(50, 56), 6, _fill(0xFFD32F2F));
    canvas.drawCircle(const Offset(32, 60), 4, _fill(0xFF29B6F6));
    canvas.drawCircle(const Offset(68, 60), 4, _fill(0xFF29B6F6));
  }
}

/// A canoe under a rising sun.
class _VoyageursLogo extends _Logo {
  const _VoyageursLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF006064, 0xFFB2DFDB);
    canvas.drawCircle(const Offset(50, 38), 17, _fill(0xFFFFB74D));
    // Paddle across the sun.
    canvas.drawLine(
        const Offset(70, 18), const Offset(40, 58), _line(0xFFF5F7FA, 4));
    canvas.drawPath(
        Path()
          ..moveTo(40, 58)
          ..cubicTo(30, 62, 28, 72, 32, 74)
          ..cubicTo(40, 74, 46, 66, 40, 58)
          ..close(),
        _fill(0xFFF5F7FA));
    canvas.drawPath(
        Path()
          ..moveTo(12, 55)
          ..cubicTo(28, 66, 72, 66, 88, 55)
          ..cubicTo(82, 78, 66, 76, 50, 76)
          ..cubicTo(34, 76, 18, 78, 12, 55)
          ..close(),
        _fill(0xFF8D4A21));
    canvas.drawPath(
        Path()
          ..moveTo(22, 83)
          ..quadraticBezierTo(36, 77, 50, 83)
          ..quadraticBezierTo(64, 89, 78, 83),
        _line(0xFF80DEEA, 4));
  }
}

/// A guard's helmet.
class _SentinelsLogo extends _Logo {
  const _SentinelsLogo();

  @override
  void draw(Canvas canvas) {
    final shield = _shieldPath();
    canvas.drawPath(shield, _fill(0xFF263238));
    // Crest.
    canvas.drawPath(
        Path()
          ..moveTo(46, 28)
          ..cubicTo(48, 8, 74, 10, 80, 30)
          ..cubicTo(68, 22, 58, 22, 54, 30)
          ..close(),
        _fill(0xFFD84343));
    canvas.drawPath(
        Path()
          ..moveTo(28, 52)
          ..cubicTo(28, 20, 72, 20, 72, 52)
          ..lineTo(72, 80)
          ..lineTo(57, 85)
          ..lineTo(50, 74)
          ..lineTo(43, 85)
          ..lineTo(28, 80)
          ..close(),
        _fill(0xFFB0BEC5));
    // Visor slits.
    canvas.drawRect(const Rect.fromLTRB(33, 50, 67, 57), _fill(0xFF101518));
    canvas.drawRect(const Rect.fromLTRB(46.5, 50, 53.5, 76), _fill(0xFF101518));
    canvas.drawLine(
        const Offset(50, 31), const Offset(50, 49), _line(0xFFECEFF1, 4));
    canvas.drawPath(shield, _line(0xFF90A4AE, 3.5));
  }
}

/// A comet with three tails.
class _CometsLogo extends _Logo {
  const _CometsLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF880E4F, 0xFFF8BBD0);
    for (final (start, end, width, color) in const [
      (Offset(18, 52), Offset(58, 40), 6.0, 0xFFFF8A65),
      (Offset(20, 76), Offset(62, 56), 9.0, 0xFFFFD54F),
      (Offset(42, 84), Offset(70, 60), 6.0, 0xFFFF8A65),
    ]) {
      canvas.drawLine(start, end, _line(color, width));
    }
    // A five-pointed head.
    canvas.drawPath(
        _polygon(const [
          (66, 18), (71.5, 34), (88, 34), (75, 44.5), (80, 61), //
          (66, 51), (52, 61), (57, 44.5), (44, 34), (60.5, 34),
        ]),
        _fill(0xFFFFFFFF));
  }
}

/// A crowned, snow-capped peak.
class _AvalancheKingsLogo extends _Logo {
  const _AvalancheKingsLogo();

  @override
  void draw(Canvas canvas) {
    _roundel(canvas, 0xFF311B92, 0xFFD1C4E9);
    canvas.drawPath(
        _polygon(const [(10, 76), (38, 42), (48, 54), (62, 36), (90, 76)]),
        _fill(0xFF7986CB));
    canvas.drawPath(
        _polygon(const [
          (62, 36), (74, 53), (68, 50), (64, 58), (58, 50), (52, 49), //
        ]),
        _fill(0xFFFFFFFF));
    canvas.drawPath(
        _polygon(const [
          (38, 42), (47, 53), (41, 52), (37, 58), (33, 49), (30, 52), //
        ]),
        _fill(0xFFFFFFFF));
    // Snow sliding off the slope.
    canvas.drawPath(
        Path()
          ..moveTo(14, 80)
          ..quadraticBezierTo(28, 66, 42, 76)
          ..quadraticBezierTo(54, 64, 66, 76)
          ..quadraticBezierTo(76, 70, 86, 80),
        _line(0xFFFFFFFF, 6));
    canvas.drawPath(
        _polygon(const [
          (36, 31), (33, 13), (43, 21), (50, 9), (57, 21), (67, 13), //
          (64, 31),
        ]),
        _fill(0xFFFFC107));
  }
}
