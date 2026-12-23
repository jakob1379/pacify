import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/pacify_theme.dart';

class RunnerStage extends StatefulWidget {
  const RunnerStage({
    super.key,
    required this.mode,
    this.stepsPerMinute = 0,
    this.motionSamples = const [],
    this.horizontalAnchor = 0.54,
    this.groundRatio = 0.87,
    this.scaleFactor = 0.78,
    this.maxWidthScale = 1.24,
  });

  final RunnerMode mode;
  final double stepsPerMinute;
  final List<double> motionSamples;
  final double horizontalAnchor;
  final double groundRatio;
  final double scaleFactor;
  final double maxWidthScale;

  @override
  State<RunnerStage> createState() => _RunnerStageState();
}

class _RunnerStageState extends State<RunnerStage>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _paintTick = ValueNotifier<int>(0);
  Duration _lastElapsed = Duration.zero;
  double _phase = 0.0;
  double _groundScroll = 0.0;
  double _idleTime = 0.0;
  double _scanProgress = 0.28;
  double _smoothedBpm = 0.0;
  bool _reducedMotion = false;

  RunnerPose? _transitionFrom;
  double _transitionT = 1.0;
  static const double _transitionDuration = 0.36;

  bool get _needsAnimation => switch (widget.mode) {
        RunnerMode.error || RunnerMode.onboardingFailed => _transitionT < 1.0,
        _ => true,
      };

  double _targetBpmForMode(RunnerMode mode) => switch (mode) {
        RunnerMode.running ||
        RunnerMode.holding ||
        RunnerMode.weak =>
          widget.stepsPerMinute > 0 ? widget.stepsPerMinute : 168.0,
        RunnerMode.onboardingReady => 158.0,
        RunnerMode.onboardingConnecting => 170.0,
        RunnerMode.settingsConnected => 162.0,
        _ => 0.0,
      };

  RunnerPose _evaluateCurrentPose() {
    final target = RunnerGait.evaluate(
      mode: widget.mode,
      phase: _phase,
      bpm: _smoothedBpm > 0 ? _smoothedBpm : _targetBpmForMode(widget.mode),
      idleTime: _idleTime,
      reducedMotion: _reducedMotion,
    );
    if (_reducedMotion || _transitionFrom == null || _transitionT >= 1.0) {
      return target;
    }
    final eased = 1.0 - pow(1.0 - _transitionT.clamp(0.0, 1.0), 3).toDouble();
    return RunnerPose.lerp(_transitionFrom!, target, eased);
  }

  @override
  void initState() {
    super.initState();
    _smoothedBpm = _targetBpmForMode(widget.mode);
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) {
      _transitionFrom = null;
      _transitionT = 1.0;
    }
    _syncTicker();
  }

  @override
  void didUpdateWidget(RunnerStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode && !_reducedMotion) {
      _transitionFrom = _evaluateForMode(oldWidget.mode);
      _transitionT = 0.0;
    }
    if (_smoothedBpm == 0 && _targetBpmForMode(widget.mode) > 0) {
      _smoothedBpm = _targetBpmForMode(widget.mode);
    }
    _syncTicker();
    _paintTick.value++;
  }

  RunnerPose _evaluateForMode(RunnerMode mode) {
    final target = RunnerGait.evaluate(
      mode: mode,
      phase: _phase,
      bpm: _smoothedBpm > 0 ? _smoothedBpm : _targetBpmForMode(mode),
      idleTime: _idleTime,
      reducedMotion: _reducedMotion,
    );
    if (_transitionFrom != null && _transitionT < 1.0) {
      final eased = 1.0 - pow(1.0 - _transitionT.clamp(0.0, 1.0), 3).toDouble();
      return RunnerPose.lerp(_transitionFrom!, target, eased);
    }
    return target;
  }

  void _syncTicker() {
    final shouldRun = !_reducedMotion && _needsAnimation;
    if (shouldRun && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 0.0
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    if (dt <= 0 || dt > 0.25) return;

    _idleTime += dt;
    if (_transitionT < 1.0) {
      _transitionT = (_transitionT + dt / _transitionDuration).clamp(0.0, 1.0);
      if (_transitionT >= 1.0) {
        _transitionFrom = null;
      }
    }

    final targetBpm = _targetBpmForMode(widget.mode);
    if (targetBpm > 0) {
      if (_smoothedBpm <= 0) {
        _smoothedBpm = targetBpm;
      } else {
        final blend = 1.0 - exp(-dt * 4.5);
        _smoothedBpm += (targetBpm - _smoothedBpm) * blend;
      }
      final cyclesPerSecond = _smoothedBpm / 120.0;
      final dCycle = dt * cyclesPerSecond;
      _phase = (_phase + dCycle) % 1.0;

      final speed = RunnerGait.groundSpeedForBpm(_smoothedBpm);
      _groundScroll += dCycle * speed;
    }

    if (widget.mode == RunnerMode.running ||
        widget.mode == RunnerMode.loading ||
        widget.mode == RunnerMode.searching ||
        widget.mode == RunnerMode.onboardingConnecting) {
      _scanProgress = (_scanProgress + dt / 5.0) % 1.0;
    }

    if (!_needsAnimation && _ticker.isActive) {
      _ticker.stop();
    }
    _paintTick.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _RunnerStagePainter(
          repaint: _paintTick,
          palette: palette,
          mode: widget.mode,
          motionSamples: widget.motionSamples,
          getPose: _evaluateCurrentPose,
          getGroundScroll: () => _groundScroll,
          getIdleTime: () => _idleTime,
          getScanProgress: () => _scanProgress,
          reducedMotion: _reducedMotion,
          horizontalAnchor: widget.horizontalAnchor,
          groundRatio: widget.groundRatio,
          scaleFactor: widget.scaleFactor,
          maxWidthScale: widget.maxWidthScale,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _RunnerStagePainter extends CustomPainter {
  _RunnerStagePainter({
    required super.repaint,
    required this.palette,
    required this.mode,
    required this.motionSamples,
    required this.getPose,
    required this.getGroundScroll,
    required this.getIdleTime,
    required this.getScanProgress,
    required this.reducedMotion,
    required this.horizontalAnchor,
    required this.groundRatio,
    required this.scaleFactor,
    required this.maxWidthScale,
  });

  final PacifyPalette palette;
  final RunnerMode mode;
  final List<double> motionSamples;
  final RunnerPose Function() getPose;
  final double Function() getGroundScroll;
  final double Function() getIdleTime;
  final double Function() getScanProgress;
  final bool reducedMotion;
  final double horizontalAnchor;
  final double groundRatio;
  final double scaleFactor;
  final double maxWidthScale;

  bool get _isSampling =>
      mode == RunnerMode.running ||
      mode == RunnerMode.loading ||
      mode == RunnerMode.searching ||
      mode == RunnerMode.onboardingConnecting;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = palette.posterField,
    );

    final groundY = size.height * groundRatio;
    final figureScale = min(
      size.height * scaleFactor,
      size.width * maxWidthScale,
    );
    final origin = Offset(size.width * horizontalAnchor, groundY);
    final pose = getPose();
    final scroll = getGroundScroll();
    final idleTime = getIdleTime();
    final scanProgress = reducedMotion ? 0.44 : getScanProgress();

    _paintBackdropGeometry(canvas, size, origin, figureScale, scanProgress);

    _paintGroundSlab(
      canvas,
      size,
      groundY,
      origin,
      figureScale,
      scroll,
      scanProgress,
    );

    final figureOrigin = origin.translate(figureScale * pose.standOffset, 0);
    _paintShadow(canvas, figureOrigin, figureScale, pose);

    final isWeak = mode == RunnerMode.weak;
    final mutedShoes = mode == RunnerMode.settingsDisconnected ||
        mode == RunnerMode.onboardingOffline;

    if (isWeak) {
      final jitter =
          reducedMotion ? 0.048 : 0.036 + 0.018 * sin(2 * pi * idleTime * 2.1);
      _paintFigure(
        canvas,
        figureOrigin + Offset(-figureScale * jitter, 0),
        figureScale,
        pose,
        opacity: 0.26,
      );
      _paintFigure(
        canvas,
        figureOrigin + Offset(figureScale * jitter, 0),
        figureScale,
        pose,
        opacity: 0.24,
      );
      _paintFigure(
        canvas,
        figureOrigin,
        figureScale,
        pose,
        opacity: 0.78,
      );
    } else {
      if (_isSampling &&
          (mode == RunnerMode.running ||
              mode == RunnerMode.onboardingConnecting)) {
        _paintFootstrikeKineticMarks(canvas, figureOrigin, figureScale, pose);
      }
      _paintFigure(
        canvas,
        figureOrigin,
        figureScale,
        pose,
        mutedShoes: mutedShoes,
      );
    }

    if (mode == RunnerMode.error || mode == RunnerMode.onboardingFailed) {
      _paintHaltBreak(canvas, figureOrigin, figureScale);
    } else if (mode == RunnerMode.searching) {
      _paintSearchingPulse(canvas, figureOrigin, figureScale, pose, idleTime);
    }

    canvas.restore();
  }

  void _paintBackdropGeometry(
    Canvas canvas,
    Size size,
    Offset origin,
    double s,
    double scanProgress,
  ) {
    final discRadius = s * 0.36;
    final discCenter = Offset(origin.dx + s * 0.02, origin.dy - s * 0.30);

    if (mode == RunnerMode.weak) {
      final splitPaint = Paint()..color = palette.posterAccent;
      canvas.drawCircle(
        discCenter + Offset(-s * 0.036, 0),
        discRadius * 0.92,
        splitPaint,
      );
      canvas.drawCircle(
        discCenter + Offset(s * 0.036, 0),
        discRadius * 0.92,
        Paint()
          ..color = palette.posterAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );
      return;
    }

    if (mode == RunnerMode.error || mode == RunnerMode.onboardingFailed) {
      final splitPaint = Paint()..color = palette.posterAccent;
      final gap = s * 0.026;
      const tilt = -0.38;
      final offsetDir = Offset(cos(tilt), sin(tilt)) * gap;
      canvas.drawArc(
        Rect.fromCircle(
            center: discCenter - offsetDir, radius: discRadius * 0.88),
        tilt + pi * 0.5,
        pi,
        true,
        splitPaint,
      );
      canvas.drawArc(
        Rect.fromCircle(
            center: discCenter + offsetDir, radius: discRadius * 0.88),
        tilt - pi * 0.5,
        pi,
        true,
        splitPaint,
      );
      return;
    }

    canvas.drawCircle(
      discCenter,
      discRadius,
      Paint()..color = palette.posterAccent,
    );

    if (_isSampling) {
      final ringWave = reducedMotion ? 0.52 : (scanProgress * 2.0) % 1.0;
      final ringRadius = discRadius * (0.94 + 0.22 * ringWave);
      final alpha = (1.0 - ringWave) * 0.45;
      canvas.drawCircle(
        discCenter,
        ringRadius,
        Paint()
          ..color = palette.groundEdge.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }
  }

  void _paintGroundSlab(
    Canvas canvas,
    Size size,
    double groundY,
    Offset origin,
    double s,
    double scroll,
    double scanProgress,
  ) {
    final slabRect =
        Rect.fromLTWH(0, groundY, size.width, max(0.0, size.height - groundY));
    canvas.drawRect(slabRect, Paint()..color = palette.groundSlab);

    final isBroken =
        mode == RunnerMode.error || mode == RunnerMode.onboardingFailed;
    final isDashed = mode == RunnerMode.weak ||
        mode == RunnerMode.searching ||
        mode == RunnerMode.onboardingOffline ||
        mode == RunnerMode.settingsDisconnected;

    if (_isSampling && slabRect.height > 4) {
      final beamWidth = max(size.width * 0.28, 86.0);
      final beamX = (size.width + beamWidth) * scanProgress - beamWidth;
      final skew = slabRect.height * 0.55;
      final beamPath = Path()
        ..moveTo(beamX + skew, groundY)
        ..lineTo(beamX + beamWidth + skew, groundY)
        ..lineTo(beamX + beamWidth, size.height)
        ..lineTo(beamX, size.height)
        ..close();
      canvas.drawPath(
        beamPath,
        Paint()..color = palette.groundPulse.withValues(alpha: 0.20),
      );
      canvas.drawLine(
        Offset(beamX + beamWidth + skew, groundY),
        Offset(beamX + beamWidth, size.height),
        Paint()
          ..color = palette.groundPulse.withValues(alpha: 0.72)
          ..strokeWidth = 2.2,
      );
    }

    final edgePaint = Paint()
      ..color = palette.groundEdge
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    if (isBroken) {
      final gapHalf = s * 0.30;
      canvas.drawLine(
        Offset(0, groundY),
        Offset((origin.dx - gapHalf).clamp(0.0, size.width), groundY),
        edgePaint,
      );
      canvas.drawLine(
        Offset((origin.dx + gapHalf).clamp(0.0, size.width), groundY),
        Offset(size.width, groundY),
        edgePaint,
      );
      return;
    }

    if (isDashed) {
      const dash = 14.0;
      const gap = 10.0;
      final shift = (scroll * s) % (dash + gap);
      for (var x = -shift; x < size.width; x += dash + gap) {
        canvas.drawLine(
          Offset(x.clamp(0.0, size.width), groundY),
          Offset(min(x + dash, size.width), groundY),
          edgePaint,
        );
      }
    } else {
      canvas.drawLine(
          Offset(0, groundY), Offset(size.width, groundY), edgePaint);
    }

    if (slabRect.height < 10) return;

    final isQuiet = mode == RunnerMode.holding ||
        mode == RunnerMode.stopped ||
        mode == RunnerMode.onboardingOffline ||
        mode == RunnerMode.settingsDisconnected;
    final markY = groundY + min(slabRect.height * 0.42, 22.0);
    final strideStep = (s * 0.28).clamp(32.0, 74.0);
    final dashLen = strideStep * 0.36;
    final shift = (scroll * s) % strideStep;

    final dashPaint = Paint()
      ..color = palette.groundMark.withValues(alpha: isQuiet ? 0.34 : 0.72)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    for (var x = -shift - strideStep;
        x < size.width + strideStep;
        x += strideStep) {
      canvas.drawLine(
        Offset(x, markY),
        Offset(x + dashLen, markY),
        dashPaint,
      );
    }

    if (_isSampling && slabRect.height > 20) {
      final tickCount = (size.width / 11).floor().clamp(18, 56);
      final spacing = size.width / tickCount;
      final sweepCenter = scanProgress * size.width;
      final baseTickY = groundY + min(slabRect.height * 0.74, 42.0);
      final maxAmp = min(slabRect.height * 0.34, 16.0);

      for (var i = 0; i < tickCount; i++) {
        final x = (i + 0.5) * spacing;
        final dist =
            ((x - sweepCenter).abs() / (size.width * 0.22)).clamp(0.0, 1.0);
        final focus = 1.0 - dist * dist * (3.0 - 2.0 * dist);
        final sampleEnergy = _sampleEnergyAt(i, tickCount, scroll);
        final h = 3.0 + maxAmp * sampleEnergy * (0.28 + 0.72 * focus);
        final tickColor = Color.lerp(
          palette.groundMark.withValues(alpha: 0.32),
          palette.groundPulse.withValues(alpha: 0.92),
          focus,
        )!;
        canvas.drawLine(
          Offset(x, baseTickY),
          Offset(x, baseTickY - h),
          Paint()
            ..color = tickColor
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  double _sampleEnergyAt(int index, int count, double scroll) {
    if (motionSamples.isNotEmpty) {
      final scrollOffset = (scroll * 18).floor();
      final sampleIdx =
          ((index * motionSamples.length ~/ count) + scrollOffset) %
              motionSamples.length;
      final v = (motionSamples[sampleIdx] - 9.8).abs();
      return (v / 7.5).clamp(0.15, 1.0);
    }
    final wave = 0.5 + 0.5 * sin(index * 0.65 + scroll * 6.0);
    return 0.2 + 0.7 * wave;
  }

  void _paintShadow(
    Canvas canvas,
    Offset origin,
    double s,
    RunnerPose pose,
  ) {
    final shadowW = s * 0.38 * pose.shadowScale;
    final shadowH = s * 0.036 * pose.shadowScale;
    final cx = origin.dx + pose.shadowCenterX * s;
    final rect = Rect.fromCenter(
      center: Offset(cx, origin.dy + 2.5),
      width: shadowW,
      height: shadowH,
    );
    canvas.drawOval(rect, Paint()..color = palette.shadow);
  }

  void _paintFootstrikeKineticMarks(
    Canvas canvas,
    Offset origin,
    double s,
    RunnerPose pose,
  ) {
    void drawBurst(LegPose leg, double impulse, Color color) {
      if (impulse <= 0.05) return;
      final footTip = origin + leg.ankle * s + Offset(-0.045 * s, 0.044 * s);
      final paint = Paint()
        ..color = color.withValues(alpha: impulse * 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (s * 0.014).clamp(2.0, 3.6)
        ..strokeCap = StrokeCap.round;

      final spread = (1.0 - impulse) * s * 0.045;
      final p1 = Path()
        ..moveTo(footTip.dx - 0.020 * s - spread, origin.dy - 0.014 * s)
        ..quadraticBezierTo(
          footTip.dx - 0.068 * s - spread,
          origin.dy - 0.040 * s,
          footTip.dx - 0.095 * s - spread,
          origin.dy - 0.078 * s,
        );
      final p2 = Path()
        ..moveTo(footTip.dx - 0.034 * s - spread, origin.dy - 0.008 * s)
        ..lineTo(footTip.dx - 0.115 * s - spread, origin.dy - 0.024 * s);
      canvas.drawPath(p1, paint);
      canvas.drawPath(p2, paint);

      final rippleW = s * (0.08 + (1.0 - impulse) * 0.16);
      final rippleH = s * (0.018 + (1.0 - impulse) * 0.022);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(footTip.dx, origin.dy + 3.0),
          width: rippleW,
          height: rippleH,
        ),
        Paint()
          ..color = palette.groundPulse.withValues(alpha: impulse * 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    drawBurst(pose.nearLeg, pose.nearPushOffImpulse, palette.groundPulse);
    drawBurst(pose.farLeg, pose.farPushOffImpulse, palette.groundMark);
  }

  void _paintHaltBreak(Canvas canvas, Offset origin, double s) {
    final paint = Paint()
      ..color = palette.groundMark
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    final gapHalf = s * 0.30;
    for (final sign in const [-1.0, 1.0]) {
      final x = origin.dx + sign * gapHalf;
      canvas.drawLine(
        Offset(x - 5.5, origin.dy + 8.0),
        Offset(x + 5.5, origin.dy - 8.0),
        paint,
      );
    }
  }

  void _paintSearchingPulse(
    Canvas canvas,
    Offset origin,
    double s,
    RunnerPose pose,
    double t,
  ) {
    final pulse = reducedMotion ? 0.75 : 0.45 + 0.45 * sin(2 * pi * t * 1.1);
    final brow = origin + pose.headCenter * s + Offset(0.11 * s, -0.02 * s);
    for (var i = 0; i < 2; i++) {
      final r = s * (0.075 + i * 0.052);
      final rect = Rect.fromCircle(center: brow, radius: r);
      canvas.drawArc(
        rect,
        -0.55,
        1.05,
        false,
        Paint()
          ..color = palette.posterInk.withValues(
            alpha: (i == 0 ? 0.55 : 0.30) * pulse,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = (s * 0.010).clamp(1.8, 2.8)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintFigure(
    Canvas canvas,
    Offset origin,
    double s,
    RunnerPose pose, {
    double opacity = 1.0,
    bool mutedShoes = false,
  }) {
    final needsLayer = opacity < 0.999;
    if (needsLayer) {
      canvas.saveLayer(
        Rect.fromCenter(
          center: origin - Offset(0, s * 0.46),
          width: s * 1.5,
          height: s * 1.4,
        ),
        Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }

    Offset pt(Offset p) => origin + p * s;

    final nearPaint = Paint()
      ..color = palette.runnerNear
      ..style = PaintingStyle.fill;
    final farPaint = Paint()
      ..color = palette.runnerFar
      ..style = PaintingStyle.fill;
    final shortsPaint = Paint()
      ..color = palette.runnerShorts
      ..style = PaintingStyle.fill;

    _drawArm(
      canvas,
      pose.farArm,
      pt,
      s,
      farPaint,
      pose.handOpenness,
      isNear: false,
    );
    _drawSleeve(
      canvas,
      pose.farArm,
      pt,
      s,
      Paint()..color = palette.runnerShirtShade,
    );
    _drawLegLimbAndShoe(
      canvas,
      pose.farLeg,
      pt,
      s,
      farPaint,
      pose,
      isNear: false,
      mutedShoes: mutedShoes,
    );
    _drawShortsLegCuff(
      canvas,
      pt(pose.farLeg.hip),
      pt(pose.farLeg.knee),
      s,
      shortsPaint,
      pose,
      isNear: false,
    );

    _drawNeckAndHead(canvas, pose, pt, s, nearPaint);
    _drawLegLimbAndShoe(
      canvas,
      pose.nearLeg,
      pt,
      s,
      nearPaint,
      pose,
      isNear: true,
      mutedShoes: mutedShoes,
    );
    _drawShortsPelvis(canvas, pose, pt, s, shortsPaint);
    _drawShortsLegCuff(
      canvas,
      pt(pose.nearLeg.hip),
      pt(pose.nearLeg.knee),
      s,
      shortsPaint,
      pose,
      isNear: true,
    );
    _drawLooseShirt(canvas, pose, pt, s);

    _drawArm(
      canvas,
      pose.nearArm,
      pt,
      s,
      nearPaint,
      pose.handOpenness,
      isNear: true,
    );
    _drawSleeve(
      canvas,
      pose.nearArm,
      pt,
      s,
      Paint()..color = palette.runnerShirt,
      drawTrim: true,
    );

    if (needsLayer) {
      canvas.restore();
    }
  }

  void _drawLegLimbAndShoe(
    Canvas canvas,
    LegPose leg,
    Offset Function(Offset) pt,
    double s,
    Paint limbPaint,
    RunnerPose pose, {
    required bool isNear,
    required bool mutedShoes,
  }) {
    final hip = pt(leg.hip);
    final knee = pt(leg.knee);
    final ankle = pt(leg.ankle);

    final thighPath = _sculptedThighPath(hip, knee, s);
    canvas.drawPath(thighPath, limbPaint);

    final calfPath = _sculptedCalfPath(knee, ankle, s);
    canvas.drawPath(calfPath, limbPaint);

    canvas.drawCircle(knee, s * 0.033, limbPaint);

    if (isNear) {
      _drawLimbEdgeHighlight(canvas, hip, knee, s * 0.044, s * 0.028, s);
      _drawLimbEdgeHighlight(canvas, knee, ankle, s * 0.028, s * 0.013, s);
    }

    _drawShoe(
      canvas,
      ankle,
      leg.footPitch,
      leg.toeFlex,
      s,
      pose,
      isNear: isNear,
      muted: mutedShoes,
    );
  }

  void _drawLimbEdgeHighlight(
    Canvas canvas,
    Offset a,
    Offset b,
    double rStart,
    double rEnd,
    double s,
  ) {
    final d = b - a;
    final len = d.distance;
    if (len < 2) return;
    final dir = d / len;
    final frontNormal = Offset(dir.dy, -dir.dx);
    final p1 = a + dir * (len * 0.18) + frontNormal * (rStart * 0.78);
    final p2 = a + dir * (len * 0.78) + frontNormal * (rEnd * 0.78);
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = palette.runnerNearHighlight.withValues(alpha: 0.75)
        ..strokeWidth = (s * 0.010).clamp(1.6, 3.0)
        ..strokeCap = StrokeCap.round,
    );
  }

  Path _sculptedThighPath(Offset hip, Offset knee, double s) {
    final d = knee - hip;
    final len = d.distance;
    if (len < 1) return Path();
    final angle = atan2(d.dy, d.dx);
    final rHipFront = s * 0.062;
    final rHipBack = s * 0.066;
    final rKneeFront = s * 0.036;
    final rKneeBack = s * 0.031;

    final local = Path()
      ..moveTo(0, -rHipFront)
      ..cubicTo(
        len * 0.34,
        -rHipFront * 1.12,
        len * 0.74,
        -rKneeFront * 1.24,
        len * 0.96,
        -rKneeFront * 1.02,
      )
      ..quadraticBezierTo(len * 1.04, -rKneeFront * 0.35, len, rKneeBack)
      ..cubicTo(
        len * 0.72,
        rKneeBack * 0.96,
        len * 0.34,
        rHipBack * 1.16,
        0,
        rHipBack,
      )
      ..arcToPoint(
        Offset(0, -rHipFront),
        radius: Radius.circular(rHipBack),
      )
      ..close();

    return local.transform(
      (Matrix4.identity()
            ..translateByDouble(hip.dx, hip.dy, 0, 1)
            ..rotateZ(angle))
          .storage,
    );
  }

  Path _sculptedCalfPath(Offset knee, Offset ankle, double s) {
    final d = ankle - knee;
    final len = d.distance;
    if (len < 1) return Path();
    final angle = atan2(d.dy, d.dx);
    final rKnee = s * 0.035;
    final rAnkle = s * 0.0165;

    final local = Path()
      ..moveTo(0, -rKnee)
      ..cubicTo(
        len * 0.22,
        -rKnee * 0.86,
        len * 0.66,
        -rAnkle * 1.12,
        len,
        -rAnkle,
      )
      ..arcToPoint(
        Offset(len, rAnkle),
        radius: Radius.circular(rAnkle),
      )
      ..cubicTo(
        len * 0.74,
        rAnkle * 0.92,
        len * 0.56,
        rKnee * 1.18,
        len * 0.34,
        rKnee * 1.48,
      )
      ..cubicTo(
        len * 0.16,
        rKnee * 1.48,
        len * 0.06,
        rKnee * 1.08,
        0,
        rKnee * 0.92,
      )
      ..arcToPoint(
        Offset(0, -rKnee),
        radius: Radius.circular(rKnee),
      )
      ..close();

    return local.transform(
      (Matrix4.identity()
            ..translateByDouble(knee.dx, knee.dy, 0, 1)
            ..rotateZ(angle))
          .storage,
    );
  }

  void _drawShortsLegCuff(
    Canvas canvas,
    Offset hip,
    Offset knee,
    double s,
    Paint shortsPaint,
    RunnerPose pose, {
    required bool isNear,
  }) {
    final d = knee - hip;
    final len = d.distance;
    if (len < 2) return;
    final angle = atan2(d.dy, d.dx);
    final cuffLen = len * 0.42;
    final flare =
        (0.012 + 0.014 * pose.speedEnergy * (0.5 + 0.5 * pose.clothLagPhase)) *
            s;

    canvas.save();
    canvas.translate(hip.dx, hip.dy);
    canvas.rotate(angle);

    final cuff = Path()
      ..moveTo(-s * 0.042, -s * 0.068)
      ..quadraticBezierTo(
        cuffLen * 0.55,
        -s * 0.068,
        cuffLen,
        -s * 0.056 - flare * 0.45,
      )
      ..lineTo(cuffLen * 0.86, 0)
      ..lineTo(cuffLen * 1.04, s * 0.058 + flare)
      ..quadraticBezierTo(
        cuffLen * 0.5,
        s * 0.074 + flare * 0.4,
        -s * 0.042,
        s * 0.072,
      )
      ..arcToPoint(
        Offset(-s * 0.042, -s * 0.068),
        radius: Radius.circular(s * 0.070),
      )
      ..close();

    canvas.drawPath(cuff, shortsPaint);

    if (isNear) {
      final trim = Path()
        ..moveTo(cuffLen, -s * 0.056 - flare * 0.45)
        ..lineTo(cuffLen * 0.86, 0)
        ..lineTo(cuffLen * 1.04, s * 0.058 + flare);
      canvas.drawPath(
        trim,
        Paint()
          ..color = palette.runnerShortsTrim
          ..style = PaintingStyle.stroke
          ..strokeWidth = (s * 0.0085).clamp(1.4, 2.6)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
  }

  void _drawShoe(
    Canvas canvas,
    Offset ankle,
    double pitch,
    double toeFlex,
    double s,
    RunnerPose pose, {
    required bool isNear,
    required bool muted,
  }) {
    canvas.save();
    canvas.translate(ankle.dx, ankle.dy);
    canvas.rotate(pitch);

    final upperColor = muted
        ? (isNear ? palette.shoeMutedNear : palette.shoeMutedFar)
        : (isNear ? palette.shoeNear : palette.shoeFar);
    final heelColor = muted
        ? palette.runnerShorts
        : (isNear ? palette.shoeNearHeel : palette.shoeFar);
    final soleColor =
        isNear ? palette.shoeSole : palette.shoeSole.withValues(alpha: 0.72);

    final toeLift = toeFlex * s * 0.032;

    final tongue = Path()
      ..moveTo(-0.002 * s, -0.010 * s)
      ..quadraticBezierTo(0.014 * s, -0.032 * s, 0.030 * s, -0.012 * s)
      ..close();
    canvas.drawPath(tongue, Paint()..color = heelColor);

    final upper = Path()
      ..moveTo(-0.050 * s, -0.014 * s)
      ..quadraticBezierTo(-0.062 * s, 0.018 * s, -0.050 * s, 0.034 * s)
      ..lineTo(0.074 * s, 0.034 * s)
      ..quadraticBezierTo(
        0.118 * s,
        0.032 * s - toeLift,
        0.128 * s,
        0.014 * s - toeLift,
      )
      ..quadraticBezierTo(
        0.104 * s,
        -0.004 * s - toeLift * 0.5,
        0.048 * s,
        -0.008 * s,
      )
      ..quadraticBezierTo(0.016 * s, -0.022 * s, 0.002 * s, -0.020 * s)
      ..quadraticBezierTo(-0.022 * s, -0.004 * s, -0.050 * s, -0.014 * s)
      ..close();
    canvas.drawPath(upper, Paint()..color = upperColor);

    final heelCounter = Path()
      ..moveTo(-0.050 * s, -0.014 * s)
      ..quadraticBezierTo(-0.062 * s, 0.018 * s, -0.050 * s, 0.034 * s)
      ..lineTo(-0.008 * s, 0.034 * s)
      ..quadraticBezierTo(-0.016 * s, 0.006 * s, -0.036 * s, -0.012 * s)
      ..close();
    canvas.drawPath(heelCounter, Paint()..color = heelColor);

    if (isNear && !muted) {
      final accent = Path()
        ..moveTo(-0.012 * s, 0.026 * s)
        ..quadraticBezierTo(0.026 * s, 0.010 * s, 0.066 * s, 0.016 * s)
        ..quadraticBezierTo(0.030 * s, 0.026 * s, -0.004 * s, 0.031 * s)
        ..close();
      canvas.drawPath(accent, Paint()..color = palette.shoeNearAccent);
    }

    final midsole = Path()
      ..moveTo(-0.054 * s, 0.032 * s)
      ..lineTo(0.072 * s, 0.032 * s)
      ..quadraticBezierTo(
        0.116 * s,
        0.030 * s - toeLift,
        0.130 * s,
        0.016 * s - toeLift,
      )
      ..quadraticBezierTo(
        0.118 * s,
        0.044 * s - toeLift * 0.85,
        0.072 * s,
        0.050 * s,
      )
      ..lineTo(-0.044 * s, 0.050 * s)
      ..quadraticBezierTo(-0.060 * s, 0.046 * s, -0.054 * s, 0.032 * s)
      ..close();
    canvas.drawPath(midsole, Paint()..color = soleColor);

    final lacePaint = Paint()
      ..color = soleColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.0068).clamp(1.3, 2.2)
      ..strokeCap = StrokeCap.round;

    if (isNear && pose.laceUntied > 0.5) {
      final boldLacePaint = Paint()
        ..color = soleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = (s * 0.0085).clamp(1.8, 2.8)
        ..strokeCap = StrokeCap.round;
      final untiedLoopA = Path()
        ..moveTo(0.022 * s, -0.012 * s)
        ..cubicTo(
          -0.014 * s,
          -0.064 * s,
          0.036 * s,
          -0.076 * s,
          0.026 * s,
          -0.014 * s,
        );
      final untiedLoopB = Path()
        ..moveTo(0.026 * s, -0.014 * s)
        ..cubicTo(
          0.062 * s,
          -0.062 * s,
          0.088 * s,
          -0.022 * s,
          0.032 * s,
          -0.010 * s,
        );
      final untiedTail1 = Path()
        ..moveTo(0.026 * s, -0.012 * s)
        ..quadraticBezierTo(0.076 * s, 0.002 * s, 0.098 * s, 0.052 * s);
      final untiedTail2 = Path()
        ..moveTo(0.020 * s, -0.010 * s)
        ..quadraticBezierTo(-0.018 * s, 0.020 * s, -0.008 * s, 0.054 * s);
      canvas.drawPath(untiedLoopA, boldLacePaint);
      canvas.drawPath(untiedLoopB, boldLacePaint);
      canvas.drawPath(untiedTail1, boldLacePaint);
      canvas.drawPath(untiedTail2, boldLacePaint);
    } else if (isNear) {
      final trail = (0.014 + 0.034 * pose.speedEnergy) * s;
      final flutter = pose.clothLagPhase * pose.speedEnergy * 0.016 * s;
      final l1 = Path()
        ..moveTo(0.024 * s, -0.012 * s)
        ..quadraticBezierTo(
          0.024 * s - trail * 0.6,
          -0.028 * s + flutter,
          0.024 * s - trail * 1.25,
          -0.022 * s - flutter * 0.6,
        );
      final l2 = Path()
        ..moveTo(0.028 * s, -0.011 * s)
        ..quadraticBezierTo(
          0.028 * s - trail * 0.45,
          -0.014 * s - flutter * 0.5,
          0.028 * s - trail,
          -0.006 * s + flutter * 0.7,
        );
      canvas.drawPath(l1, lacePaint);
      canvas.drawPath(l2, lacePaint);
    }

    canvas.restore();
  }

  void _drawLooseShirt(
    Canvas canvas,
    RunnerPose pose,
    Offset Function(Offset) pt,
    double s,
  ) {
    final pelvis = pt(pose.pelvis);
    final chest = pt(pose.chest);
    final d = chest - pelvis;
    final angle = atan2(d.dy, d.dx) + pi * 0.5;
    final h = d.distance;

    final billow = (0.024 + 0.038 * pose.speedEnergy) * s +
        pose.clothLagPhase * pose.speedEnergy * 0.014 * s;
    final hemLift = pose.speedEnergy * 0.022 * s;
    final drape = pose.shirtDrape * 0.058 * s;
    final breathLift = pose.breathWave * 0.012 * s;

    canvas.save();
    canvas.translate(pelvis.dx, pelvis.dy);
    canvas.rotate(angle);

    final shirtPath = Path()
      ..moveTo(-0.062 * s - billow, 0.020 * s - hemLift)
      ..cubicTo(
        -0.072 * s - billow * 0.55,
        -h * 0.34,
        -0.088 * s - breathLift,
        -h * 0.72,
        -0.066 * s,
        -h * 0.98,
      )
      ..quadraticBezierTo(-0.004 * s, -h * 1.09, 0.062 * s, -h * 0.94)
      ..cubicTo(
        0.092 * s + drape * 0.3,
        -h * 0.64,
        0.082 * s + drape * 0.95,
        -h * 0.24,
        0.068 * s + drape * 0.85,
        0.028 * s + drape * 0.45,
      )
      ..quadraticBezierTo(
        0.004 * s + drape * 0.35,
        0.016 * s + drape * 0.25 - hemLift * 0.4,
        -0.062 * s - billow,
        0.020 * s - hemLift,
      )
      ..close();

    canvas.drawPath(shirtPath, Paint()..color = palette.runnerShirt);

    canvas.save();
    canvas.clipPath(shirtPath);

    final backFold = Path()
      ..moveTo(-0.14 * s, 0.08 * s)
      ..lineTo(-0.026 * s, 0.08 * s)
      ..quadraticBezierTo(-0.044 * s, -h * 0.45, -0.024 * s, -h * 1.08)
      ..lineTo(-0.14 * s, -h * 1.08)
      ..close();
    canvas.drawPath(backFold, Paint()..color = palette.runnerShirtShade);

    final band = Path()
      ..moveTo(-0.14 * s, -h * 0.40)
      ..lineTo(0.14 * s, -h * 0.62)
      ..lineTo(0.14 * s, -h * 0.45)
      ..lineTo(-0.14 * s, -h * 0.23)
      ..close();
    canvas.drawPath(band, Paint()..color = palette.runnerShirtBand);

    final collar = Path()
      ..moveTo(-0.056 * s, -h * 1.04)
      ..quadraticBezierTo(0.004 * s, -h * 0.84, 0.058 * s, -h * 0.98)
      ..lineTo(0.066 * s, -h * 1.12)
      ..lineTo(-0.066 * s, -h * 1.12)
      ..close();
    canvas.drawPath(collar, Paint()..color = palette.runnerShirtCollar);

    canvas.restore();
    canvas.restore();
  }

  void _drawSleeve(
    Canvas canvas,
    ArmPose arm,
    Offset Function(Offset) pt,
    double s,
    Paint paint, {
    bool drawTrim = false,
  }) {
    final shoulder = pt(arm.shoulder);
    final elbow = pt(arm.elbow);
    final d = elbow - shoulder;
    final len = d.distance;
    if (len < 2) return;
    final angle = atan2(d.dy, d.dx);
    final sleeveLen = len * 0.46;

    canvas.save();
    canvas.translate(shoulder.dx, shoulder.dy);
    canvas.rotate(angle);

    final sleeve = Path()
      ..moveTo(-s * 0.014, -s * 0.042)
      ..quadraticBezierTo(sleeveLen * 0.5, -s * 0.046, sleeveLen, -s * 0.042)
      ..lineTo(sleeveLen, s * 0.044)
      ..quadraticBezierTo(sleeveLen * 0.5, s * 0.048, -s * 0.014, s * 0.042)
      ..arcToPoint(
        Offset(-s * 0.014, -s * 0.042),
        radius: Radius.circular(s * 0.042),
      )
      ..close();
    canvas.drawPath(sleeve, paint);

    if (drawTrim) {
      canvas.drawLine(
        Offset(sleeveLen * 0.82, -s * 0.042),
        Offset(sleeveLen * 0.82, s * 0.043),
        Paint()
          ..color = palette.runnerShirtBand
          ..strokeWidth = (s * 0.009).clamp(1.6, 2.8)
          ..strokeCap = StrokeCap.butt,
      );
    }

    canvas.restore();
  }

  void _drawShortsPelvis(
    Canvas canvas,
    RunnerPose pose,
    Offset Function(Offset) pt,
    double s,
    Paint shortsPaint,
  ) {
    final pelvis = pt(pose.pelvis);
    canvas.save();
    canvas.translate(pelvis.dx, pelvis.dy);
    canvas.rotate(pose.torsoLean * 0.72);

    final shortsPath = Path()
      ..moveTo(-0.054 * s, -0.020 * s)
      ..lineTo(0.058 * s, -0.020 * s)
      ..cubicTo(
        0.068 * s,
        0.016 * s,
        0.062 * s,
        0.054 * s,
        0.044 * s,
        0.066 * s,
      )
      ..lineTo(-0.044 * s, 0.066 * s)
      ..cubicTo(
        -0.064 * s,
        0.052 * s,
        -0.066 * s,
        0.014 * s,
        -0.054 * s,
        -0.020 * s,
      )
      ..close();

    canvas.drawPath(shortsPath, shortsPaint);
    canvas.restore();
  }

  void _drawNeckAndHead(
    Canvas canvas,
    RunnerPose pose,
    Offset Function(Offset) pt,
    double s,
    Paint headPaint,
  ) {
    final neckBase = pt(pose.neckBase);
    final headCenter = pt(pose.headCenter);
    final neckVec = headCenter - neckBase;
    final neckAngle = atan2(neckVec.dy, neckVec.dx) + pi * 0.5;
    final neckH = neckVec.distance;

    canvas.save();
    canvas.translate(neckBase.dx, neckBase.dy);
    canvas.rotate(neckAngle);
    final neckPath = Path()
      ..moveTo(-0.030 * s, 0.016 * s)
      ..quadraticBezierTo(-0.024 * s, -neckH * 0.42, -0.022 * s, -neckH * 0.72)
      ..lineTo(0.020 * s, -neckH * 0.66)
      ..quadraticBezierTo(0.026 * s, -neckH * 0.25, 0.036 * s, 0.016 * s)
      ..close();
    canvas.drawPath(neckPath, headPaint);
    canvas.restore();

    canvas.save();
    canvas.translate(headCenter.dx, headCenter.dy);
    canvas.rotate(pose.headPitch);

    final hairStream = (0.016 + 0.046 * pose.speedEnergy) * s;
    final hairWave = pose.clothLagPhase * pose.speedEnergy * 0.016 * s;

    final hairTuft = Path()
      ..moveTo(-0.044 * s, -0.016 * s)
      ..quadraticBezierTo(
        -0.076 * s - hairStream * 0.55,
        -0.036 * s + hairWave,
        -0.088 * s - hairStream,
        -0.010 * s - hairWave * 0.5,
      )
      ..quadraticBezierTo(
        -0.072 * s - hairStream * 0.45,
        0.004 * s + hairWave * 0.6,
        -0.094 * s - hairStream * 0.82,
        0.018 * s + hairWave,
      )
      ..quadraticBezierTo(
        -0.064 * s - hairStream * 0.2,
        0.030 * s,
        -0.040 * s,
        0.022 * s,
      )
      ..close();
    canvas.drawPath(hairTuft, Paint()..color = palette.runnerHair);

    final headProfile = Path()
      ..moveTo(-0.012 * s, -0.064 * s)
      ..cubicTo(
        0.034 * s,
        -0.064 * s,
        0.052 * s,
        -0.040 * s,
        0.052 * s,
        -0.018 * s,
      )
      ..lineTo(0.068 * s, 0.004 * s)
      ..lineTo(0.054 * s, 0.012 * s)
      ..lineTo(0.057 * s, 0.024 * s)
      ..quadraticBezierTo(0.056 * s, 0.048 * s, 0.034 * s, 0.056 * s)
      ..quadraticBezierTo(0.004 * s, 0.064 * s, -0.024 * s, 0.050 * s)
      ..cubicTo(
        -0.054 * s,
        0.036 * s,
        -0.062 * s,
        -0.002 * s,
        -0.054 * s,
        -0.034 * s,
      )
      ..quadraticBezierTo(-0.046 * s, -0.064 * s, -0.012 * s, -0.064 * s)
      ..close();
    canvas.drawPath(headProfile, headPaint);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-0.016 * s, 0.008 * s),
        width: 0.018 * s,
        height: 0.028 * s,
      ),
      Paint()..color = palette.runnerNearHighlight,
    );

    final capCrown = Path()
      ..moveTo(-0.058 * s, -0.010 * s)
      ..cubicTo(
        -0.062 * s,
        -0.058 * s,
        -0.026 * s,
        -0.082 * s,
        0.016 * s,
        -0.078 * s,
      )
      ..cubicTo(
        0.046 * s,
        -0.074 * s,
        0.060 * s,
        -0.048 * s,
        0.062 * s,
        -0.022 * s,
      )
      ..quadraticBezierTo(0.004 * s, -0.018 * s, -0.058 * s, -0.010 * s)
      ..close();
    canvas.drawPath(capCrown, Paint()..color = palette.runnerCapCrown);

    final capFrontPanel = Path()
      ..moveTo(0.004 * s, -0.078 * s)
      ..cubicTo(
        0.042 * s,
        -0.074 * s,
        0.058 * s,
        -0.048 * s,
        0.062 * s,
        -0.022 * s,
      )
      ..lineTo(0.012 * s, -0.018 * s)
      ..quadraticBezierTo(0.018 * s, -0.048 * s, 0.004 * s, -0.078 * s)
      ..close();
    canvas.drawPath(capFrontPanel, Paint()..color = palette.runnerCapPanel);

    final visor = Path()
      ..moveTo(0.040 * s, -0.028 * s)
      ..quadraticBezierTo(0.092 * s, -0.036 * s, 0.118 * s, -0.018 * s)
      ..quadraticBezierTo(0.088 * s, -0.014 * s, 0.044 * s, -0.014 * s)
      ..close();
    canvas.drawPath(visor, Paint()..color = palette.runnerCapVisor);

    canvas.restore();
  }

  void _drawArm(
    Canvas canvas,
    ArmPose arm,
    Offset Function(Offset) pt,
    double s,
    Paint limbPaint,
    double handOpenness, {
    required bool isNear,
  }) {
    final shoulder = pt(arm.shoulder);
    final elbow = pt(arm.elbow);
    final wrist = pt(arm.wrist);

    final upperPath = _taperedArmPath(
      shoulder,
      elbow,
      rStart: s * 0.036,
      rEnd: s * 0.023,
      bulge: s * 0.006,
    );
    final forearmPath = _taperedArmPath(
      elbow,
      wrist,
      rStart: s * 0.025,
      rEnd: s * 0.014,
      bulge: s * 0.005,
    );
    final handPath =
        _illustratedHandPath(wrist, arm.handAngle, s, handOpenness);

    canvas.drawPath(upperPath, limbPaint);
    canvas.drawPath(forearmPath, limbPaint);
    canvas.drawCircle(elbow, s * 0.023, limbPaint);
    canvas.drawPath(handPath, limbPaint);

    if (isNear) {
      _drawLimbEdgeHighlight(canvas, elbow, wrist, s * 0.018, s * 0.010, s);
    }
  }

  Path _taperedArmPath(
    Offset a,
    Offset b, {
    required double rStart,
    required double rEnd,
    required double bulge,
  }) {
    final d = b - a;
    final len = d.distance;
    if (len < 0.5) return Path();
    final angle = atan2(d.dy, d.dx);

    final local = Path()
      ..moveTo(0, -rStart)
      ..cubicTo(
        len * 0.30,
        -rStart - bulge,
        len * 0.72,
        -rEnd * 1.15,
        len,
        -rEnd,
      )
      ..arcToPoint(
        Offset(len, rEnd),
        radius: Radius.circular(rEnd),
      )
      ..cubicTo(
        len * 0.68,
        rEnd * 1.10,
        len * 0.28,
        rStart + bulge * 0.7,
        0,
        rStart,
      )
      ..arcToPoint(
        Offset(0, -rStart),
        radius: Radius.circular(rStart),
      )
      ..close();

    return local.transform(
      (Matrix4.identity()
            ..translateByDouble(a.dx, a.dy, 0, 1)
            ..rotateZ(angle))
          .storage,
    );
  }

  Path _illustratedHandPath(
    Offset wrist,
    double angle,
    double s,
    double openness,
  ) {
    final reach = lerpDouble(0.046, 0.068, openness)! * s;
    final thumbLift = lerpDouble(-0.020, -0.032, openness)! * s;
    final knuckleY = lerpDouble(-0.011, -0.013, openness)! * s;
    final local = Path()
      ..moveTo(0, -0.011 * s)
      ..lineTo(0.018 * s, thumbLift)
      ..lineTo(0.031 * s, thumbLift * 0.72)
      ..lineTo(0.030 * s, knuckleY)
      ..lineTo(reach * 0.88, knuckleY * 0.92)
      ..quadraticBezierTo(reach * 1.04, 0, reach * 0.86, 0.013 * s)
      ..lineTo(0.026 * s, 0.015 * s)
      ..quadraticBezierTo(0.012 * s, 0.015 * s, 0, 0.011 * s)
      ..close();

    return local.transform(
      (Matrix4.identity()
            ..translateByDouble(wrist.dx, wrist.dy, 0, 1)
            ..rotateZ(angle))
          .storage,
    );
  }

  @override
  bool shouldRepaint(_RunnerStagePainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.mode != mode ||
      oldDelegate.reducedMotion != reducedMotion ||
      oldDelegate.horizontalAnchor != horizontalAnchor ||
      oldDelegate.groundRatio != groundRatio ||
      oldDelegate.scaleFactor != scaleFactor ||
      oldDelegate.maxWidthScale != maxWidthScale ||
      oldDelegate.motionSamples != motionSamples;
}
