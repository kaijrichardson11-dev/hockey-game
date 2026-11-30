// The shootout, one attempt at a time on a picture of the net.
import 'dart:async';
import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import 'common.dart';

const _scored = Color(0xFF43A047);
const _stopped = Color(0xFFE53935);

/// How long the puck is in the air. The result shows when it arrives.
const shootoutFlight = Duration(milliseconds: 1100);

/// Opens a game's shootout over whatever is on screen. A game still in its
/// shootout is followed as it happens; a finished one is played back.
Future<void> openShootout(BuildContext context, String fixtureId,
    {required bool replay}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ShootoutDialog(fixtureId, replay: replay),
  );
}

class _ShootoutDialog extends StatefulWidget {
  const _ShootoutDialog(this.fixtureId, {required this.replay});
  final String fixtureId;
  final bool replay;

  @override
  State<_ShootoutDialog> createState() => _ShootoutDialogState();
}

class _ShootoutDialogState extends State<_ShootoutDialog> {
  /// Attempts shown so far in a replay. One past the last shows the winner.
  int _step = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.replay) _next(shootoutIntroSeconds);
  }

  void _next(double seconds) {
    _timer = Timer(Duration(milliseconds: (seconds * 1000).round()), () {
      if (!mounted) return;
      setState(() => _step++);
      final match = GameScope.read(context).game(widget.fixtureId);
      if (match != null && _step <= match.shootout.length) {
        _next(shootoutShotSeconds);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league;
    final match = game.game(widget.fixtureId);
    if (league == null || match == null) return const SizedBox();
    final all = match.shootout;
    final shots =
        widget.replay ? all.sublist(0, math.min(_step, all.length)) : all;
    final over = widget.replay ? _step > all.length : match.finished;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ShootoutStage(
              away: league.team(match.away.teamId),
              home: league.team(match.home.teamId),
              shots: shots,
              winnerId: !over
                  ? null
                  : match.home.goals > match.away.goals
                      ? match.home.teamId
                      : match.away.teamId,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(over ? 'Close' : 'Hide'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The shootout as it stands: each side's attempts as green and red circles,
/// and the latest one played out on the net.
class ShootoutStage extends StatefulWidget {
  const ShootoutStage({
    super.key,
    required this.away,
    required this.home,
    required this.shots,
    required this.winnerId,
  });

  final Team away;
  final Team home;
  final List<ShootoutShot> shots;

  /// Set once it is over.
  final String? winnerId;

  @override
  State<ShootoutStage> createState() => _ShootoutStageState();
}

class _ShootoutStageState extends State<ShootoutStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flight =
      AnimationController(vsync: this, duration: shootoutFlight)
        ..addListener(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    if (widget.shots.isNotEmpty) _flight.forward();
  }

  @override
  void didUpdateWidget(ShootoutStage old) {
    super.didUpdateWidget(old);
    if (widget.shots.length > old.shots.length) _flight.forward(from: 0);
  }

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shots = widget.shots;
    final latest = shots.lastOrNull;
    final arrived = latest != null && _flight.isCompleted;
    // Nothing is counted until the puck gets there.
    final landed =
        arrived || latest == null ? shots : shots.sublist(0, shots.length - 1);
    List<ShootoutShot> of(Team t, List<ShootoutShot> list) => [
          for (final s in list)
            if (s.teamId == t.id) s
        ];
    final spots = math.max(
        shootoutRounds,
        math.max(
            of(widget.away, shots).length, of(widget.home, shots).length));
    final sudden = spots > shootoutRounds;
    final winner = widget.winnerId == null
        ? null
        : widget.winnerId == widget.home.id
            ? widget.home
            : widget.away;
    final done = winner != null && landed.length == shots.length;
    final defending = latest == null
        ? widget.home
        : latest.teamId == widget.away.id
            ? widget.home
            : widget.away;

    Widget row(Team t) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            TeamBadge(t, size: 24),
            const SizedBox(width: 6),
            SizedBox(
                width: 40,
                child: Text(t.abbreviation,
                    style: theme.textTheme.titleSmall)),
            Expanded(
              child: Wrap(spacing: 5, runSpacing: 4, children: [
                for (var i = 0; i < spots; i++)
                  _Circle(
                    key: ValueKey('circle-${t.id}-$i'),
                    scored: i < of(t, landed).length
                        ? of(t, landed)[i].scored
                        : null,
                  ),
              ]),
            ),
            Text('${of(t, landed).where((s) => s.scored).length}',
                key: ValueKey('shootout-score-${t.id}'),
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ]),
        );

    final String headline;
    final String detail;
    var color = theme.colorScheme.onSurface;
    if (done) {
      headline = '${winner.name} win!';
      detail = 'The shootout is over.';
      color = _scored;
    } else if (latest == null) {
      headline = 'Get ready';
      detail = 'Best of $shootoutRounds. The visitors shoot first.';
    } else if (!arrived) {
      headline = '${latest.shooter} shoots...';
      detail = 'Against ${latest.goalie}';
    } else {
      headline = switch (latest.result) {
        ShotResult.goal => 'GOAL!',
        ShotResult.save => 'SAVE!',
        ShotResult.miss => latest.y < 0 ? 'OVER THE NET!' : 'WIDE!',
        ShotResult.post => latest.y == 0 ? 'OFF THE BAR!' : 'OFF THE POST!',
      };
      detail = switch (latest.result) {
        ShotResult.goal => '${latest.shooter} beats ${latest.goalie}',
        ShotResult.save => '${latest.goalie} stops ${latest.shooter}',
        _ => '${latest.shooter} cannot hit the target',
      };
      color = latest.scored ? _scored : _stopped;
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(sudden ? 'SHOOTOUT  •  SUDDEN DEATH' : 'SHOOTOUT',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
      const SizedBox(height: 6),
      row(widget.away),
      row(widget.home),
      const SizedBox(height: 8),
      Semantics(
        label: '$headline. $detail',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: AspectRatio(
            aspectRatio: _NetPainter.width / _NetPainter.height,
            child: CustomPaint(
              painter: _NetPainter(
                shots: shots,
                flight: _flight.value,
                keeper: Color(defending.color),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(headline,
          key: const ValueKey('shootout-call'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w900, color: color)),
      Text(detail, textAlign: TextAlign.center),
    ]);
  }
}

/// One attempt: green for a goal, red for none, empty while still to come.
class _Circle extends StatelessWidget {
  const _Circle({super.key, required this.scored});
  final bool? scored;

  @override
  Widget build(BuildContext context) {
    final made = scored;
    return Semantics(
      label: made == null
          ? 'Not taken'
          : made
              ? 'Scored'
              : 'No goal',
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: made == null ? null : (made ? _scored : _stopped),
          border: Border.all(
              color: made == null
                  ? Theme.of(context).colorScheme.outline
                  : Colors.white24,
              width: 2),
        ),
        // A mark as well as a colour, for anyone who cannot tell them apart.
        child: made == null
            ? null
            : Icon(made ? Icons.check : Icons.close,
                size: 14, color: Colors.white),
      ),
    );
  }
}

/// The net seen from the shooter. Places are measured against the goal, as in
/// [ShootoutShot], with room around it for the shots that miss.
class _NetPainter extends CustomPainter {
  _NetPainter(
      {required this.shots, required this.flight, required this.keeper});

  final List<ShootoutShot> shots;

  /// 0 to 1 through the latest attempt.
  final double flight;
  final Color keeper;

  static const left = -.35;
  static const top = -.35;
  static const width = 1.7;
  static const height = 1.65;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double x, double y) => Offset(
        (x - left) / width * size.width, (y - top) / height * size.height);
    final unit = size.width / width;

    // Boards behind, ice below the goal line.
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF1C2A36));
    canvas.drawRect(
        Rect.fromPoints(at(left, 1), at(left + width, top + height)),
        Paint()..color = const Color(0xFFE3F2FD));
    canvas.drawLine(
        at(left, 1.04),
        at(left + width, 1.04),
        Paint()
          ..color = _stopped
          ..strokeWidth = 3);

    final mesh = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1;
    for (var i = 1; i < 14; i++) {
      canvas.drawLine(at(i / 14, 0), at(i / 14, 1), mesh);
    }
    for (var i = 1; i < 10; i++) {
      canvas.drawLine(at(0, i / 10), at(1, i / 10), mesh);
    }
    canvas.drawPath(
        Path()
          ..moveTo(at(0, 1).dx, at(0, 1).dy)
          ..lineTo(at(0, 0).dx, at(0, 0).dy)
          ..lineTo(at(1, 0).dx, at(1, 0).dy)
          ..lineTo(at(1, 1).dx, at(1, 1).dy),
        Paint()
          ..color = const Color(0xFFD32F2F)
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..strokeWidth = unit * .035);

    // The goalie waits in the middle, then reaches.
    final latest = shots.lastOrNull;
    final reach = Curves.easeOut.transform(((flight - .45) / .55).clamp(0, 1));
    final kx = latest == null ? .5 : .5 + (latest.keeperX - .5) * reach;
    final ky = latest == null ? .65 : .65 + (latest.keeperY - .65) * reach;
    _goalie(canvas, at(kx, ky), unit, (kx - .5) * 1.1);

    // Where the earlier attempts went, numbered in order.
    for (var i = 0; i < shots.length - 1; i++) {
      final s = shots[i];
      final spot = at(s.x, s.y);
      canvas.drawCircle(spot, unit * .045,
          Paint()..color = (s.scored ? _scored : _stopped).withValues(alpha: .75));
      _label(canvas, '${i + 1}', spot, unit * .055);
    }

    if (latest == null) return;
    final t = Curves.easeIn.transform(flight.clamp(0, 1));
    final start = at(.5, 1.22);
    final end = at(latest.x, latest.y);
    // A slight arc, so it reads as a shot rather than a slide.
    final puck = Offset.lerp(start, end, t)! -
        Offset(0, math.sin(t * math.pi) * unit * .12);
    if (flight >= 1) {
      canvas.drawCircle(
          end,
          unit * .085,
          Paint()
            ..color = latest.scored ? _scored : _stopped
            ..style = PaintingStyle.stroke
            ..strokeWidth = unit * .022);
    } else {
      canvas.drawLine(
          Offset.lerp(start, puck, .65)!,
          puck,
          Paint()
            ..color = Colors.white54
            ..strokeWidth = unit * .015);
    }
    final radius = unit * (.075 - .03 * t);
    canvas.drawCircle(puck, radius, Paint()..color = Colors.black);
    canvas.drawCircle(
        puck,
        radius,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  void _goalie(Canvas canvas, Offset middle, double unit, double lean) {
    canvas.save();
    canvas.translate(middle.dx, middle.dy);
    canvas.rotate(lean);
    Rect box(double x, double y, double w, double h) => Rect.fromCenter(
        center: Offset(x * unit, y * unit),
        width: w * unit,
        height: h * unit);
    void part(Rect r, Color color) => canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(unit * .05)),
        Paint()..color = color);
    const pad = Color(0xFFF5F5F5);
    part(box(-.09, .2, .11, .3), pad);
    part(box(.09, .2, .11, .3), pad);
    part(box(0, -.03, .27, .28), keeper);
    // Blocker and glove.
    part(box(-.2, -.02, .12, .13), pad);
    canvas.drawCircle(
        Offset(.21 * unit, -.04 * unit), unit * .075, Paint()..color = keeper);
    canvas.drawCircle(
        Offset(0, -.24 * unit), unit * .085, Paint()..color = pad);
    canvas.drawRect(box(0, -.24, .12, .035), Paint()..color = Colors.black54);
    canvas.restore();
  }

  void _label(Canvas canvas, String text, Offset middle, double size) {
    final painter = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              color: Colors.white,
              fontSize: size,
              fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
        canvas, middle - Offset(painter.width / 2, painter.height / 2));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_NetPainter old) =>
      old.flight != flight ||
      old.shots.length != shots.length ||
      old.keeper != keeper;
}
