import 'dart:math';
import 'dart:ui';

enum RunnerMode {
  running,
  holding,
  weak,
  loading,
  searching,
  stopped,
  error,
  onboardingReady,
  onboardingConnecting,
  onboardingFailed,
  onboardingOffline,
  settingsConnected,
  settingsDisconnected,
}

class LegPose {
  const LegPose({
    required this.hip,
    required this.knee,
    required this.ankle,
    required this.footPitch,
    required this.toeFlex,
    required this.groundContact,
  });

  final Offset hip;
  final Offset knee;
  final Offset ankle;
  final double footPitch;
  final double toeFlex;
  final double groundContact;

  static LegPose lerp(LegPose a, LegPose b, double t) => LegPose(
        hip: Offset.lerp(a.hip, b.hip, t)!,
        knee: Offset.lerp(a.knee, b.knee, t)!,
        ankle: Offset.lerp(a.ankle, b.ankle, t)!,
        footPitch: lerpDouble(a.footPitch, b.footPitch, t)!,
        toeFlex: lerpDouble(a.toeFlex, b.toeFlex, t)!,
        groundContact: lerpDouble(a.groundContact, b.groundContact, t)!,
      );
}

class ArmPose {
  const ArmPose({
    required this.shoulder,
    required this.elbow,
    required this.wrist,
    required this.handAngle,
  });

  final Offset shoulder;
  final Offset elbow;
  final Offset wrist;
  final double handAngle;

  static ArmPose lerp(ArmPose a, ArmPose b, double t) => ArmPose(
        shoulder: Offset.lerp(a.shoulder, b.shoulder, t)!,
        elbow: Offset.lerp(a.elbow, b.elbow, t)!,
        wrist: Offset.lerp(a.wrist, b.wrist, t)!,
        handAngle: lerpDouble(a.handAngle, b.handAngle, t)!,
      );
}

class RunnerPose {
  const RunnerPose({
    required this.pelvis,
    required this.chest,
    required this.neckBase,
    required this.headCenter,
    required this.torsoLean,
    required this.headPitch,
    required this.nearLeg,
    required this.farLeg,
    required this.nearArm,
    required this.farArm,
    required this.pelvisHeightRatio,
    required this.shadowCenterX,
    required this.shadowScale,
    required this.nearPushOffImpulse,
    required this.farPushOffImpulse,
    required this.groundSpeedPerCycle,
    this.speedEnergy = 0.0,
    this.clothLagPhase = 0.0,
    this.shirtDrape = 0.0,
    this.handOpenness = 0.0,
    this.laceUntied = 0.0,
    this.breathWave = 0.0,
    this.standOffset = 0.0,
  });

  final Offset pelvis;
  final Offset chest;
  final Offset neckBase;
  final Offset headCenter;
  final double torsoLean;
  final double headPitch;
  final LegPose nearLeg;
  final LegPose farLeg;
  final ArmPose nearArm;
  final ArmPose farArm;
  final double pelvisHeightRatio;
  final double shadowCenterX;
  final double shadowScale;
  final double nearPushOffImpulse;
  final double farPushOffImpulse;
  final double groundSpeedPerCycle;
  final double speedEnergy;
  final double clothLagPhase;
  final double shirtDrape;
  final double handOpenness;
  final double laceUntied;
  final double breathWave;
  final double standOffset;

  static RunnerPose lerp(RunnerPose a, RunnerPose b, double t) => RunnerPose(
        pelvis: Offset.lerp(a.pelvis, b.pelvis, t)!,
        chest: Offset.lerp(a.chest, b.chest, t)!,
        neckBase: Offset.lerp(a.neckBase, b.neckBase, t)!,
        headCenter: Offset.lerp(a.headCenter, b.headCenter, t)!,
        torsoLean: lerpDouble(a.torsoLean, b.torsoLean, t)!,
        headPitch: lerpDouble(a.headPitch, b.headPitch, t)!,
        nearLeg: LegPose.lerp(a.nearLeg, b.nearLeg, t),
        farLeg: LegPose.lerp(a.farLeg, b.farLeg, t),
        nearArm: ArmPose.lerp(a.nearArm, b.nearArm, t),
        farArm: ArmPose.lerp(a.farArm, b.farArm, t),
        pelvisHeightRatio:
            lerpDouble(a.pelvisHeightRatio, b.pelvisHeightRatio, t)!,
        shadowCenterX: lerpDouble(a.shadowCenterX, b.shadowCenterX, t)!,
        shadowScale: lerpDouble(a.shadowScale, b.shadowScale, t)!,
        nearPushOffImpulse:
            lerpDouble(a.nearPushOffImpulse, b.nearPushOffImpulse, t)!,
        farPushOffImpulse:
            lerpDouble(a.farPushOffImpulse, b.farPushOffImpulse, t)!,
        groundSpeedPerCycle:
            lerpDouble(a.groundSpeedPerCycle, b.groundSpeedPerCycle, t)!,
        speedEnergy: lerpDouble(a.speedEnergy, b.speedEnergy, t)!,
        clothLagPhase: lerpDouble(a.clothLagPhase, b.clothLagPhase, t)!,
        shirtDrape: lerpDouble(a.shirtDrape, b.shirtDrape, t)!,
        handOpenness: lerpDouble(a.handOpenness, b.handOpenness, t)!,
        laceUntied: lerpDouble(a.laceUntied, b.laceUntied, t)!,
        breathWave: lerpDouble(a.breathWave, b.breathWave, t)!,
        standOffset: lerpDouble(a.standOffset, b.standOffset, t)!,
      );
}

class RunnerGait {
  const RunnerGait._();

  static const double _thighLen = 0.246;
  static const double _shinLen = 0.236;
  static const double _torsoLen = 0.280;
  static const double _neckLen = 0.044;
  static const double _upperArmLen = 0.156;
  static const double _forearmLen = 0.132;
  static const double _ankleHeight = 0.046;
  static const double _shoeHeelBack = 0.045;
  static const double _shoeBallForward = 0.068;

  static double runBlend(double bpm) => ((bpm - 118.0) / 30.0).clamp(0.0, 1.0);

  static double groundSpeedForBpm(double bpm) {
    final r = runBlend(bpm);
    final speedBoost = ((bpm - 150.0) / 70.0).clamp(0.0, 1.0) * r;
    final duty = lerpDouble(0.58, 0.34, r)!;
    final xContact = lerpDouble(0.175, 0.168, r)!;
    final xToeOff = lerpDouble(-0.175, -0.278 - 0.03 * speedBoost, r)!;
    return (xContact - xToeOff) / duty;
  }

  static RunnerPose evaluate({
    required RunnerMode mode,
    required double phase,
    required double bpm,
    required double idleTime,
    required bool reducedMotion,
  }) {
    switch (mode) {
      case RunnerMode.running:
      case RunnerMode.holding:
      case RunnerMode.weak:
        final effectiveBpm = bpm > 0 ? bpm : 168.0;
        final staticPhi = runBlend(effectiveBpm) > 0.4 ? 0.42 : 0.08;
        return _locomotionPose(
          phi: reducedMotion ? staticPhi : phase % 1.0,
          bpm: effectiveBpm,
        );
      case RunnerMode.onboardingReady:
        return _locomotionPose(
          phi: reducedMotion ? 0.42 : phase % 1.0,
          bpm: 158.0,
        );
      case RunnerMode.onboardingConnecting:
        return _locomotionPose(
          phi: reducedMotion ? 0.42 : phase % 1.0,
          bpm: 170.0,
        );
      case RunnerMode.settingsConnected:
        return _locomotionPose(
          phi: reducedMotion ? 0.42 : phase % 1.0,
          bpm: 162.0,
        );
      case RunnerMode.loading:
        return _readyWarmupPose(reducedMotion ? 0.0 : idleTime);
      case RunnerMode.searching:
        return _searchingLookPose(reducedMotion ? 0.15 : idleTime);
      case RunnerMode.stopped:
      case RunnerMode.onboardingOffline:
      case RunnerMode.settingsDisconnected:
        return _restingHandsOnKneesPose(reducedMotion ? 0.2 : idleTime);
      case RunnerMode.error:
      case RunnerMode.onboardingFailed:
        return _tyingLacePose(reducedMotion ? 0.0 : idleTime);
    }
  }

  static RunnerPose _locomotionPose({
    required double phi,
    required double bpm,
  }) {
    final r = runBlend(bpm);
    final speedBoost = ((bpm - 150.0) / 70.0).clamp(0.0, 1.0) * r;
    final duty = lerpDouble(0.58, 0.34, r)!;
    final xContact = lerpDouble(0.175, 0.168, r)!;
    final xToeOff = lerpDouble(-0.175, -0.278 - 0.03 * speedBoost, r)!;
    final groundSpeed = (xContact - xToeOff) / duty;

    final walkBounce = 0.022 * (1.0 - cos(4 * pi * phi)) * 0.5;
    final runBounce = 0.066 * (0.5 - 0.5 * cos(4 * pi * (phi - 0.17)));
    final basePelvisY = lerpDouble(-0.494, -0.454, r)!;
    final pelvisY = basePelvisY - lerpDouble(walkBounce, runBounce, r)!;
    final pelvisX = 0.014 * sin(4 * pi * phi) * r;

    final torsoLean = lerpDouble(0.055, 0.25 + 0.045 * speedBoost, r)! +
        0.024 * sin(4 * pi * (phi - 0.14)) * r;

    final hipTwist = 0.018 * sin(2 * pi * phi);
    final shoulderTwist = -0.024 * cos(2 * pi * (phi - 0.43));

    final pelvis = Offset(pelvisX, pelvisY);
    final torsoDir = Offset(sin(torsoLean), -cos(torsoLean));
    final chest = pelvis + torsoDir * _torsoLen;
    final neckBase = chest + torsoDir * 0.016;
    final headAngle = torsoLean * 0.42;
    final headDir = Offset(sin(headAngle), -cos(headAngle));
    final headBounceLag = 0.008 * sin(4 * pi * (phi - 0.27)) * r;
    final headCenter =
        neckBase + headDir * (_neckLen + 0.062) + Offset(0, headBounceLag);

    final nearHip = pelvis + Offset(hipTwist, 0.012);
    final farHip = pelvis + Offset(-hipTwist, 0.010);

    final nearLeg = _solveGaitLeg(
      hip: nearHip,
      phi: phi,
      r: r,
      speedBoost: speedBoost,
      duty: duty,
      xContact: xContact,
      xToeOff: xToeOff,
    );
    final farLeg = _solveGaitLeg(
      hip: farHip,
      phi: (phi + 0.5) % 1.0,
      r: r,
      speedBoost: speedBoost,
      duty: duty,
      xContact: xContact,
      xToeOff: xToeOff,
    );

    final nearShoulder = chest + Offset(shoulderTwist * 0.70 - 0.008, 0.028);
    final farShoulder = chest + Offset(-shoulderTwist * 0.50 + 0.004, 0.028);

    final nearArm = _solveGaitArm(
      shoulder: nearShoulder,
      phi: phi,
      r: r,
      speedBoost: speedBoost,
      torsoLean: torsoLean,
    );
    final farArm = _solveGaitArm(
      shoulder: farShoulder,
      phi: (phi + 0.5) % 1.0,
      r: r,
      speedBoost: speedBoost,
      torsoLean: torsoLean,
    );

    final bothAirborne =
        nearLeg.groundContact < 0.05 && farLeg.groundContact < 0.05;
    final airborneFactor = bothAirborne ? 1.0 : 0.0;
    final shadowScale = lerpDouble(1.0, 0.68, airborneFactor * r)! -
        (((-pelvisY) - 0.455) * 0.9).clamp(-0.08, 0.16);

    final lagWave = sin(4 * pi * (phi - 0.24));

    return RunnerPose(
      pelvis: pelvis,
      chest: chest,
      neckBase: neckBase,
      headCenter: headCenter,
      torsoLean: torsoLean,
      headPitch: headAngle * 0.35,
      nearLeg: nearLeg,
      farLeg: farLeg,
      nearArm: nearArm,
      farArm: farArm,
      pelvisHeightRatio: (-pelvisY - 0.45) / 0.08,
      shadowCenterX: pelvisX + 0.015,
      shadowScale: shadowScale.clamp(0.58, 1.12),
      nearPushOffImpulse: _pushOffImpulse(phi, duty) * r,
      farPushOffImpulse: _pushOffImpulse((phi + 0.5) % 1.0, duty) * r,
      groundSpeedPerCycle: groundSpeed,
      speedEnergy: lerpDouble(0.28, 0.92 + 0.08 * speedBoost, r)!,
      clothLagPhase: lagWave,
      shirtDrape: 0.0,
      handOpenness: lerpDouble(0.45, 0.0, r)!,
      laceUntied: 0.0,
      breathWave: 0.0,
    );
  }

  static double _pushOffImpulse(double phi, double duty) {
    final dt = phi - (duty - 0.04);
    if (dt < 0 || dt > 0.17) return 0;
    return sin((dt / 0.17) * pi);
  }

  static LegPose _solveGaitLeg({
    required Offset hip,
    required double phi,
    required double r,
    required double speedBoost,
    required double duty,
    required double xContact,
    required double xToeOff,
  }) {
    final double footX;
    final double footGroundY;
    final double footPitch;
    final double toeFlex;
    final double groundContact;

    if (phi <= duty) {
      final t = (phi / duty).clamp(0.0, 1.0);
      footX = lerpDouble(xContact, xToeOff, t)!;
      footGroundY = 0.0;
      groundContact = 1.0;

      final strikePitch = lerpDouble(-0.44, -0.16, r)!;
      final pushPitch = lerpDouble(0.50, 0.92 + 0.10 * speedBoost, r)!;
      if (t < 0.20) {
        final u = _smoothstep(t / 0.20);
        footPitch = lerpDouble(strikePitch, 0.0, u)!;
        toeFlex = 0.0;
      } else if (t < 0.56) {
        footPitch = 0.0;
        toeFlex = 0.0;
      } else {
        final u = _smoothstep((t - 0.56) / 0.44);
        footPitch = lerpDouble(0.0, pushPitch, u)!;
        toeFlex = sin(u * pi) * lerpDouble(0.28, 0.58, r)!;
      }
    } else {
      final s = ((phi - duty) / (1.0 - duty)).clamp(0.0, 1.0);
      groundContact = 0.0;
      toeFlex = 0.0;

      final walkLift = 0.056;
      final runKickHeight = 0.205 + 0.045 * speedBoost;
      final runKneePassHeight = 0.138 + 0.025 * speedBoost;

      final x0 = xToeOff;
      final x1 = lerpDouble(-0.21, -0.325 - 0.02 * speedBoost, r)!;
      final x2 = lerpDouble(0.02, 0.055, r)!;
      final x3 = lerpDouble(0.195, 0.242 + 0.025 * speedBoost, r)!;
      final x4 = xContact;

      final y0 = 0.0;
      final y1 = -lerpDouble(walkLift * 0.72, runKickHeight, r)!;
      final y2 = -lerpDouble(walkLift, runKneePassHeight, r)!;
      final y3 = -lerpDouble(walkLift * 0.56, 0.082, r)!;
      final y4 = 0.0;

      final p0 = lerpDouble(0.50, 0.92 + 0.10 * speedBoost, r)!;
      final p1 = lerpDouble(0.32, 0.98, r)!;
      final p2 = lerpDouble(0.02, 0.26, r)!;
      final p3 = lerpDouble(-0.36, -0.13, r)!;
      final p4 = lerpDouble(-0.44, -0.16, r)!;

      footX = _evalKeyframes(
        s,
        const [0.0, 0.25, 0.55, 0.84, 1.0],
        [x0, x1, x2, x3, x4],
      );
      footGroundY = _evalKeyframes(
        s,
        const [0.0, 0.25, 0.55, 0.84, 1.0],
        [y0, y1, y2, y3, y4],
      ).clamp(-0.36, 0.0);
      footPitch = _evalKeyframes(
        s,
        const [0.0, 0.25, 0.55, 0.84, 1.0],
        [p0, p1, p2, p3, p4],
      );
    }

    final soleDepth = _soleDepthForPitch(footPitch);
    final ankle = Offset(footX, footGroundY - soleDepth);
    final knee = _solveKneeIk(hip, ankle);

    return LegPose(
      hip: hip,
      knee: knee,
      ankle: ankle,
      footPitch: footPitch,
      toeFlex: toeFlex,
      groundContact: groundContact,
    );
  }

  static ArmPose _solveGaitArm({
    required Offset shoulder,
    required double phi,
    required double r,
    required double speedBoost,
    required double torsoLean,
  }) {
    final swingWave = cos(2 * pi * (phi - 0.43));
    final walkForward = 0.36;
    final walkBack = -0.36;
    final runForward = 0.60 + 0.10 * speedBoost;
    final runBack = -1.04 - 0.08 * speedBoost;

    final maxF = lerpDouble(walkForward, runForward, r)!;
    final maxB = lerpDouble(walkBack, runBack, r)!;
    final shoulderSwing =
        lerpDouble(maxB, maxF, (swingWave + 1.0) * 0.5)! + torsoLean * 0.15;

    final followThroughWave = cos(2 * pi * (phi - 0.50));
    final walkBend = lerpDouble(0.14, 0.40, (followThroughWave + 1.0) * 0.5)!;
    final runBend = lerpDouble(1.06, 1.88, (followThroughWave + 1.0) * 0.5)!;
    final elbowBend = lerpDouble(walkBend, runBend, r)!;

    final upperAngle = pi * 0.5 - shoulderSwing;
    final elbow =
        shoulder + Offset(cos(upperAngle), sin(upperAngle)) * _upperArmLen;
    final forearmAngle = upperAngle - elbowBend;
    final wrist =
        elbow + Offset(cos(forearmAngle), sin(forearmAngle)) * _forearmLen;

    return ArmPose(
      shoulder: shoulder,
      elbow: elbow,
      wrist: wrist,
      handAngle: forearmAngle - 0.06 * r,
    );
  }

  static RunnerPose _readyWarmupPose(double t) {
    final bounce = sin(2 * pi * t * 1.25);
    final pelvisY = -0.435 - 0.016 * bounce;
    final pelvisX = -0.025 + 0.010 * bounce;
    final torsoLean = 0.36 + 0.025 * bounce;
    final pelvis = Offset(pelvisX, pelvisY);
    final torsoDir = Offset(sin(torsoLean), -cos(torsoLean));
    final chest = pelvis + torsoDir * _torsoLen;
    final neckBase = chest + torsoDir * 0.016;
    final headAngle = torsoLean * 0.22;
    final headCenter =
        neckBase + Offset(sin(headAngle), -cos(headAngle)) * (_neckLen + 0.062);

    final nearAnkle = Offset(0.145, -_soleDepthForPitch(0.0));
    final farPitch = 0.52 + 0.10 * (0.5 + 0.5 * bounce);
    final farAnkle = Offset(-0.175, -_soleDepthForPitch(farPitch));

    final nearHip = pelvis + const Offset(0.012, 0.012);
    final farHip = pelvis + const Offset(-0.012, 0.010);

    final nearLeg = LegPose(
      hip: nearHip,
      knee: _solveKneeIk(nearHip, nearAnkle),
      ankle: nearAnkle,
      footPitch: 0.0,
      toeFlex: 0.0,
      groundContact: 1.0,
    );
    final farLeg = LegPose(
      hip: farHip,
      knee: _solveKneeIk(farHip, farAnkle),
      ankle: farAnkle,
      footPitch: farPitch,
      toeFlex: 0.38,
      groundContact: 1.0,
    );

    final nearArm = _fkArm(
      shoulder: chest + const Offset(-0.014, 0.026),
      shoulderSwing: -0.78 + 0.10 * bounce,
      elbowBend: 1.56 + 0.08 * bounce,
    );
    final farArm = _fkArm(
      shoulder: chest + const Offset(0.016, 0.022),
      shoulderSwing: 0.58 - 0.08 * bounce,
      elbowBend: 1.62 - 0.06 * bounce,
    );

    return RunnerPose(
      pelvis: pelvis,
      chest: chest,
      neckBase: neckBase,
      headCenter: headCenter,
      torsoLean: torsoLean,
      headPitch: 0.04,
      nearLeg: nearLeg,
      farLeg: farLeg,
      nearArm: nearArm,
      farArm: farArm,
      pelvisHeightRatio: 0.25,
      shadowCenterX: -0.01,
      shadowScale: 1.08 - 0.04 * bounce,
      nearPushOffImpulse: 0,
      farPushOffImpulse: 0,
      groundSpeedPerCycle: 0,
      speedEnergy: 0.22,
      clothLagPhase: sin(2 * pi * t * 1.25 - 0.4),
      shirtDrape: 0.24,
      handOpenness: 0.2,
      laceUntied: 0.0,
      breathWave: bounce * 0.2,
    );
  }

  static RunnerPose _searchingLookPose(double t) {
    final scan = sin(2 * pi * t * 0.48);
    final stepShift = sin(2 * pi * t * 0.96);
    final pelvisX = 0.014 * scan;
    final pelvisY = -0.492 - 0.008 * stepShift.abs();
    final torsoLean = -0.04 + 0.03 * scan;
    final pelvis = Offset(pelvisX, pelvisY);
    final torsoDir = Offset(sin(torsoLean), -cos(torsoLean));
    final chest = pelvis + torsoDir * _torsoLen;
    final neckBase = chest + torsoDir * 0.016;
    final headAngle = -0.04 + 0.07 * scan;
    final headCenter =
        neckBase + Offset(sin(headAngle), -cos(headAngle)) * (_neckLen + 0.062);

    final nearHip = pelvis + const Offset(0.012, 0.010);
    final farHip = pelvis + const Offset(-0.012, 0.010);
    final nearAnkle = Offset(0.115, -_soleDepthForPitch(0.0));
    final farPitch = 0.24 + 0.08 * (0.5 + 0.5 * stepShift);
    final farAnkle = Offset(-0.115, -_soleDepthForPitch(farPitch));

    final nearLeg = LegPose(
      hip: nearHip,
      knee: _solveKneeIk(nearHip, nearAnkle),
      ankle: nearAnkle,
      footPitch: 0.0,
      toeFlex: 0.0,
      groundContact: 1.0,
    );
    final farLeg = LegPose(
      hip: farHip,
      knee: _solveKneeIk(farHip, farAnkle),
      ankle: farAnkle,
      footPitch: farPitch,
      toeFlex: 0.22,
      groundContact: 1.0,
    );

    final nearShoulder = chest + const Offset(-0.010, 0.028);
    final browTarget = headCenter + Offset(0.088, -0.030 + 0.008 * scan);
    final nearArm = _solveArmIk(
      shoulder: nearShoulder,
      wristTarget: browTarget,
      elbowForward: true,
      handAngleOverride: -0.18 + 0.08 * scan,
    );

    final farShoulder = chest + const Offset(-0.022, 0.028);
    final hipRestTarget = pelvis + const Offset(-0.072, -0.008);
    final farArm = _solveArmIk(
      shoulder: farShoulder,
      wristTarget: hipRestTarget,
      elbowForward: false,
      handAngleOverride: 0.48,
    );

    return RunnerPose(
      pelvis: pelvis,
      chest: chest,
      neckBase: neckBase,
      headCenter: headCenter,
      torsoLean: torsoLean,
      headPitch: -0.08 + 0.11 * scan,
      nearLeg: nearLeg,
      farLeg: farLeg,
      nearArm: nearArm,
      farArm: farArm,
      pelvisHeightRatio: 0.45,
      shadowCenterX: pelvisX,
      shadowScale: 1.04,
      nearPushOffImpulse: 0,
      farPushOffImpulse: 0,
      groundSpeedPerCycle: 0,
      speedEnergy: 0.08,
      clothLagPhase: scan * 0.4,
      shirtDrape: 0.0,
      handOpenness: 0.9,
      laceUntied: 0.0,
      breathWave: scan * 0.15,
    );
  }

  static RunnerPose _restingHandsOnKneesPose(double t) {
    final breath = 0.5 - 0.5 * cos(2 * pi * t * 0.34);
    final pelvisY = -0.452 - 0.006 * breath;
    final pelvis = Offset(-0.112, pelvisY);
    final torsoLean = 0.96 - 0.065 * breath;
    final torsoDir = Offset(sin(torsoLean), -cos(torsoLean));
    final chest = pelvis + torsoDir * (_torsoLen + 0.005 * breath);
    final neckBase = chest + torsoDir * 0.016;
    final headAngle = torsoLean * 0.56;
    final headCenter =
        neckBase + Offset(sin(headAngle), -cos(headAngle)) * (_neckLen + 0.062);

    final nearHip = pelvis + const Offset(0.014, 0.012);
    final farHip = pelvis + const Offset(-0.014, 0.010);
    final nearAnkle = Offset(0.072, -_soleDepthForPitch(0.0));
    final farAnkle = Offset(-0.082, -_soleDepthForPitch(0.0));

    final nearKnee = _solveKneeIk(nearHip, nearAnkle);
    final farKnee = _solveKneeIk(farHip, farAnkle);

    final nearLeg = LegPose(
      hip: nearHip,
      knee: nearKnee,
      ankle: nearAnkle,
      footPitch: 0.0,
      toeFlex: 0.0,
      groundContact: 1.0,
    );
    final farLeg = LegPose(
      hip: farHip,
      knee: farKnee,
      ankle: farAnkle,
      footPitch: 0.0,
      toeFlex: 0.0,
      groundContact: 1.0,
    );

    final nearShoulder = chest + const Offset(-0.010, 0.028);
    final farShoulder = chest + const Offset(0.012, 0.024);
    final nearKneeTarget =
        Offset.lerp(nearHip, nearKnee, 0.87)! + const Offset(0.016, -0.012);
    final farKneeTarget =
        Offset.lerp(farHip, farKnee, 0.87)! + const Offset(0.016, -0.012);

    final nearArm = _solveArmIk(
      shoulder: nearShoulder,
      wristTarget: nearKneeTarget,
      elbowForward: false,
      handAngleOverride: 0.95,
    );
    final farArm = _solveArmIk(
      shoulder: farShoulder,
      wristTarget: farKneeTarget,
      elbowForward: false,
      handAngleOverride: 1.05,
    );

    return RunnerPose(
      standOffset: -0.04,
      pelvis: pelvis,
      chest: chest,
      neckBase: neckBase,
      headCenter: headCenter,
      torsoLean: torsoLean,
      headPitch: 0.34 - 0.06 * breath,
      nearLeg: nearLeg,
      farLeg: farLeg,
      nearArm: nearArm,
      farArm: farArm,
      pelvisHeightRatio: 0.28,
      shadowCenterX: 0.02,
      shadowScale: 1.14,
      nearPushOffImpulse: 0,
      farPushOffImpulse: 0,
      groundSpeedPerCycle: 0,
      speedEnergy: 0.0,
      clothLagPhase: 0.0,
      shirtDrape: 0.92,
      handOpenness: 1.0,
      laceUntied: 0.0,
      breathWave: breath,
    );
  }

  static RunnerPose _tyingLacePose(double t) {
    final fidget = sin(2 * pi * t * 0.7);
    const pelvis = Offset(-0.088, -0.256);
    const torsoLean = 1.10;
    final torsoDir = Offset(sin(torsoLean), -cos(torsoLean));
    final chest = pelvis + torsoDir * _torsoLen;
    final neckBase = chest + torsoDir * 0.016;
    const headAngle = 0.86;
    final headCenter =
        neckBase + Offset(sin(headAngle), -cos(headAngle)) * (_neckLen + 0.062);

    final nearHip = pelvis + const Offset(0.014, 0.010);
    final farHip = pelvis + const Offset(-0.014, 0.008);
    final nearAnkle = Offset(0.142, -_soleDepthForPitch(0.0));
    const farPitch = 0.82;
    final farAnkle = Offset(-0.236, -_soleDepthForPitch(farPitch));

    final nearLeg = LegPose(
      hip: nearHip,
      knee: _solveKneeIk(nearHip, nearAnkle),
      ankle: nearAnkle,
      footPitch: 0.0,
      toeFlex: 0.0,
      groundContact: 1.0,
    );
    final farLeg = LegPose(
      hip: farHip,
      knee: _solveKneeIk(farHip, farAnkle),
      ankle: farAnkle,
      footPitch: farPitch,
      toeFlex: 0.48,
      groundContact: 1.0,
    );

    final nearShoulder = chest + const Offset(-0.014, 0.026);
    final farShoulder = chest + const Offset(0.014, 0.024);
    final nearLaceTarget =
        nearAnkle + Offset(0.022 + 0.005 * fidget, -0.024 - 0.004 * fidget);
    final farLaceTarget =
        nearAnkle + Offset(0.056 - 0.005 * fidget, -0.018 + 0.004 * fidget);

    final nearArm = _solveArmIk(
      shoulder: nearShoulder,
      wristTarget: nearLaceTarget,
      elbowForward: false,
      handAngleOverride: 1.32,
    );
    final farArm = _solveArmIk(
      shoulder: farShoulder,
      wristTarget: farLaceTarget,
      elbowForward: true,
      handAngleOverride: 1.56,
    );

    return RunnerPose(
      standOffset: -0.13,
      pelvis: pelvis,
      chest: chest,
      neckBase: neckBase,
      headCenter: headCenter,
      torsoLean: torsoLean,
      headPitch: 0.64,
      nearLeg: nearLeg,
      farLeg: farLeg,
      nearArm: nearArm,
      farArm: farArm,
      pelvisHeightRatio: 0.0,
      shadowCenterX: -0.02,
      shadowScale: 1.24,
      nearPushOffImpulse: 0,
      farPushOffImpulse: 0,
      groundSpeedPerCycle: 0,
      speedEnergy: 0.0,
      clothLagPhase: 0.0,
      shirtDrape: 1.0,
      handOpenness: 0.65,
      laceUntied: 1.0,
      breathWave: 0.0,
    );
  }

  static ArmPose _fkArm({
    required Offset shoulder,
    required double shoulderSwing,
    required double elbowBend,
  }) {
    final upperAngle = pi * 0.5 - shoulderSwing;
    final elbow =
        shoulder + Offset(cos(upperAngle), sin(upperAngle)) * _upperArmLen;
    final forearmAngle = upperAngle - elbowBend;
    final wrist =
        elbow + Offset(cos(forearmAngle), sin(forearmAngle)) * _forearmLen;
    return ArmPose(
      shoulder: shoulder,
      elbow: elbow,
      wrist: wrist,
      handAngle: forearmAngle,
    );
  }

  static ArmPose _solveArmIk({
    required Offset shoulder,
    required Offset wristTarget,
    required bool elbowForward,
    double? handAngleOverride,
  }) {
    final d = wristTarget - shoulder;
    final maxReach = (_upperArmLen + _forearmLen) * 0.99;
    final minReach = (_upperArmLen - _forearmLen).abs() + 0.02;
    final rawDist = d.distance;
    final dist = rawDist.clamp(minReach, maxReach);
    final baseAngle = atan2(d.dy, d.dx);
    final cosAlpha = ((_upperArmLen * _upperArmLen +
                dist * dist -
                _forearmLen * _forearmLen) /
            (2 * _upperArmLen * dist))
        .clamp(-1.0, 1.0);
    final alpha = acos(cosAlpha);
    final upperAngle = elbowForward ? baseAngle + alpha : baseAngle - alpha;
    final elbow =
        shoulder + Offset(cos(upperAngle), sin(upperAngle)) * _upperArmLen;
    final clampedWrist = rawDist > maxReach
        ? shoulder + Offset(cos(baseAngle), sin(baseAngle)) * maxReach
        : wristTarget;
    final forearmAngle = atan2(
      clampedWrist.dy - elbow.dy,
      clampedWrist.dx - elbow.dx,
    );
    return ArmPose(
      shoulder: shoulder,
      elbow: elbow,
      wrist: clampedWrist,
      handAngle: handAngleOverride ?? forearmAngle,
    );
  }

  static double _soleDepthForPitch(double pitch) {
    final heelY = -_shoeHeelBack * sin(pitch) + _ankleHeight * cos(pitch);
    final ballY = _shoeBallForward * sin(pitch) + _ankleHeight * cos(pitch);
    return max(heelY, ballY);
  }

  static Offset _solveKneeIk(Offset hip, Offset ankle) {
    final d = ankle - hip;
    final maxReach = (_thighLen + _shinLen) * 0.992;
    final dist = d.distance.clamp(0.06, maxReach);
    final baseAngle = atan2(d.dy, d.dx);
    final cosAlpha =
        ((_thighLen * _thighLen + dist * dist - _shinLen * _shinLen) /
                (2 * _thighLen * dist))
            .clamp(-1.0, 1.0);
    final kneeAngle = baseAngle - acos(cosAlpha);
    return hip + Offset(cos(kneeAngle), sin(kneeAngle)) * _thighLen;
  }

  static double _smoothstep(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
  }

  static double _evalKeyframes(
    double t,
    List<double> knots,
    List<double> values,
  ) {
    for (var i = 0; i < knots.length - 1; i++) {
      if (t <= knots[i + 1] || i == knots.length - 2) {
        final span = knots[i + 1] - knots[i];
        final local = ((t - knots[i]) / span).clamp(0.0, 1.0);
        return lerpDouble(values[i], values[i + 1], _smoothstep(local))!;
      }
    }
    return values.last;
  }
}
