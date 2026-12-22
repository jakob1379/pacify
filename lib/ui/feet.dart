import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:pacify/ui/pacify_theme.dart';

const _soleSize = Size(100, 235);

/// Right sole, toe up, in a 100 by 235 box. The left foot is its mirror.
final _outline = Path()
  ..moveTo(40, 0)
  ..cubicTo(68, 0, 94, 28, 98, 66)
  ..cubicTo(101, 98, 89, 122, 87, 148)
  ..cubicTo(86, 166, 92, 178, 91, 196)
  ..cubicTo(89, 222, 74, 235, 55, 235)
  ..cubicTo(34, 235, 19, 221, 19, 197)
  ..cubicTo(19, 172, 29, 158, 24, 134)
  ..cubicTo(19, 110, 1, 92, 2, 54)
  ..cubicTo(3, 20, 16, 0, 40, 0)
  ..close();

Path _groove(double y, double bow) => Path()
  ..moveTo(-10, y + 6)
  ..quadraticBezierTo(50, y - bow, 110, y + 16)
  ..lineTo(110, y + 21)
  ..quadraticBezierTo(50, y - bow + 5, -10, y + 11)
  ..close();

final _toeSplit = Path()
  ..moveTo(40, 20)
  ..quadraticBezierTo(43, 46, 47, 73)
  ..lineTo(52, 73)
  ..quadraticBezierTo(48, 46, 45, 20)
  ..close();

final _heelSplit = Path()
  ..moveTo(52.5, 202)
  ..lineTo(57.5, 202)
  ..lineTo(57.5, 240)
  ..lineTo(52.5, 240)
  ..close();

final _tread = [
  _groove(17, 10),
  _groove(43, 10),
  _groove(69, 10),
  _groove(180, -28),
  _toeSplit,
  _heelSplit,
].fold(
  _outline,
  (sole, groove) => Path.combine(PathOperation.difference, sole, groove),
);

class FeetPose {
  const FeetPose({
    this.rhythm = 0,
    this.echo = 0,
    this.energy = 1,
    this.toeOut = 0,
    this.stagger = 0,
    this.shuffle = 0,
  });

  static const measuring = FeetPose(rhythm: 1, echo: 1);
  static const holding = FeetPose(rhythm: 0.4, energy: 0.55);
  static const loading = FeetPose(stagger: 1, shuffle: 0.5, energy: 0.55);
  static const searching =
      FeetPose(toeOut: 1, stagger: -0.5, shuffle: 1, energy: 0.55);
  static const stopped = FeetPose(energy: 0);
  static const failed = FeetPose(toeOut: -0.9, stagger: 0.7, energy: 0);

  /// Share of a full lift, 0 to 1.
  final double rhythm;

  /// Strength of the landing arcs borrowed from the app icon.
  final double echo;

  final double energy;
  final double toeOut;
  final double stagger;
  final double shuffle;

  bool get isStill => rhythm == 0 && shuffle == 0;

  static FeetPose lerp(FeetPose a, FeetPose b, double t) => FeetPose(
        rhythm: lerpDouble(a.rhythm, b.rhythm, t)!,
        echo: lerpDouble(a.echo, b.echo, t)!,
        energy: lerpDouble(a.energy, b.energy, t)!,
        toeOut: lerpDouble(a.toeOut, b.toeOut, t)!,
        stagger: lerpDouble(a.stagger, b.stagger, t)!,
        shuffle: lerpDouble(a.shuffle, b.shuffle, t)!,
      );
}

class FeetColors {
  const FeetColors({
    required this.print,
    required this.pressed,
    required this.lifted,
    required this.rest,
  });

  FeetColors.ground(PacifyPalette palette)
      : this(
          print: palette.print,
          pressed: palette.pressed,
          lifted: palette.lifted,
          rest: palette.rest,
        );

  FeetColors.field(PacifyPalette palette)
      : this(
          print: palette.fieldPrint,
          pressed: palette.fieldSole,
          lifted: palette.fieldSole,
          rest: palette.fieldSole,
        );

  final Color print;
  final Color pressed;
  final Color lifted;
  final Color rest;
}

class Feet extends StatefulWidget {
  const Feet({
    super.key,
    required this.pose,
    required this.colors,
    this.stepsPerMinute = 0,
    this.sideways = false,
    this.rightIsOutline = false,
  });

  final FeetPose pose;
  final FeetColors colors;
  final double stepsPerMinute;

  /// Toes point right, one foot ahead of the other.
  final bool sideways;
  final bool rightIsOutline;

  @override
  State<Feet> createState() => _FeetState();
}

class _FeetState extends State<Feet> with SingleTickerProviderStateMixin {
  static const _settleSeconds = 1.2;

  late final _motion = _FeetMotion(widget.pose);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _sinceChange = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Feet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose) _sinceChange = 0;
    _sync();
  }

  void _sync() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _ticker.stop();
      _motion.freeze(widget.pose);
    } else if (!_ticker.isActive &&
        !(widget.pose.isStill && _sinceChange > _settleSeconds)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt =
        (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    _sinceChange += dt;
    _motion.advance(dt, widget.pose, widget.stepsPerMinute);
    if (widget.pose.isStill && _sinceChange > _settleSeconds) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _FeetPainter(
          _motion,
          widget.colors,
          sideways: widget.sideways,
          rightIsOutline: widget.rightIsOutline,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _FeetMotion extends ChangeNotifier {
  _FeetMotion(this.pose);

  /// Left foot planted, right foot near the top of its lift.
  static const _tellingStride = 0.24;

  FeetPose pose;
  double stride = 0;
  double seconds = 0;

  void advance(double dt, FeetPose target, double stepsPerMinute) {
    seconds += dt;
    stride = (stride + dt * stepsPerMinute / 120) % 1;
    pose = FeetPose.lerp(pose, target, 1 - exp(-7 * dt));
    notifyListeners();
  }

  void freeze(FeetPose target) {
    pose = target;
    stride = _tellingStride;
    seconds = 0;
    notifyListeners();
  }
}

class _FeetPainter extends CustomPainter {
  _FeetPainter(
    this.motion,
    this.colors, {
    required this.sideways,
    required this.rightIsOutline,
  }) : super(repaint: motion);

  final _FeetMotion motion;
  final FeetColors colors;
  final bool sideways;
  final bool rightIsOutline;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    if (sideways) {
      canvas.rotate(pi / 2);
      final unit = min(size.height / 200, size.width / 345);
      _paintFoot(canvas, unit, side: -1, home: const Offset(-54, 82));
      _paintFoot(canvas, unit, side: 1, home: const Offset(54, -82));
      return;
    }
    final unit = min(size.width / 198, size.height / 276);
    canvas.scale(1, min(1.12, size.height / (276 * unit)));
    _paintFoot(canvas, unit, side: -1, home: const Offset(-52.5, 7));
    _paintFoot(canvas, unit, side: 1, home: const Offset(52.5, 7));
  }

  void _paintFoot(
    Canvas canvas,
    double unit, {
    required int side,
    required Offset home,
  }) {
    final pose = motion.pose;
    final phase = side < 0 ? motion.stride : (motion.stride + 0.5) % 1;
    final planted = phase < 0.5;
    final x = (phase % 0.5) * 2;
    final lift = planted ? 0.0 : 4 * x * (1 - x) * pose.rhythm;
    final recoil = planted ? exp(-5 * x) * sin(9 * x) * pose.rhythm : 0.0;

    final t = motion.seconds * (side < 0 ? 1 : 1.13) + (side < 0 ? 0 : 2.4);
    final wander = Offset(
      sin(t * 5.3) * sin(t * 1.9),
      sin(t * 7.1 + 1) * sin(t * 2.3 + 2),
    );

    final isOutline = rightIsOutline && side > 0;
    final offset = home +
        wander * 4 * pose.shuffle +
        Offset(
          side * 9 * max(0, -pose.toeOut),
          side * 11 * pose.stagger - 24 * lift,
        );
    final turn = side *
        (0.13 * pose.toeOut +
            0.045 * lift +
            0.05 * pose.shuffle * wander.dx * side);

    void place(Offset at, double angle, double sx, double sy, VoidCallback go) {
      canvas
        ..save()
        ..scale(unit)
        ..translate(at.dx, at.dy)
        ..rotate(angle)
        ..scale(side * sx, sy)
        ..translate(-_soleSize.width / 2, -_soleSize.height / 2);
      go();
      canvas.restore();
    }

    if (!isOutline) {
      place(home, 0, 0.98, 0.98, () {
        canvas.drawPath(_outline, Paint()..color = colors.print);
      });
    }

    final active = Color.lerp(colors.pressed, colors.lifted, min(1, lift * 2))!;
    final color = Color.lerp(colors.rest, active, pose.energy)!;
    place(
      offset,
      turn,
      1 - 0.07 * lift + 0.13 * recoil,
      1 - 0.05 * lift - 0.07 * recoil,
      () {
        if (isOutline) {
          canvas.drawPath(
            _outline,
            Paint()
              ..color = colors.pressed
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.5,
          );
        } else {
          canvas.drawPath(_tread, Paint()..color = color);
        }
      },
    );

    final echo = planted ? pose.echo * (1 - x) : 0.0;
    if (echo > 0.02) {
      final paint = Paint()
        ..color = colors.pressed.withValues(alpha: min(1, echo * 1.6))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 4;
      place(home, 0, 1, 1, () {
        final reach = 5 * (1 - echo);
        canvas
          ..drawArc(
            Rect.fromCircle(center: const Offset(48, 48), radius: 58 + reach),
            -1.25,
            0.5,
            false,
            paint,
          )
          ..drawArc(
            Rect.fromCircle(center: const Offset(54, 196), radius: 48 + reach),
            0.75,
            0.5,
            false,
            paint,
          );
      });
    }
  }

  @override
  bool shouldRepaint(_FeetPainter old) =>
      old.colors.pressed != colors.pressed ||
      old.colors.print != colors.print ||
      old.colors.lifted != colors.lifted ||
      old.colors.rest != colors.rest ||
      old.sideways != sideways ||
      old.rightIsOutline != rightIsOutline;
}
