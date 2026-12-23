import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_debug_page.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/run_recorder_page.dart';
import 'package:pacify/ui/controls.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/runner.dart';

class CadencePage extends StatelessWidget {
  const CadencePage({super.key, this.onOpenSettings, this.bloc});

  final VoidCallback? onOpenSettings;
  final CadenceBloc? bloc;

  // Set to true to use simulated sensor data (for testing without real device).
  static const bool _useSimulation = false;

  @override
  Widget build(BuildContext context) {
    final bloc = this.bloc;
    if (bloc != null) {
      return BlocProvider.value(
        value: bloc,
        child: _CadencePageContent(onOpenSettings: onOpenSettings),
      );
    }

    return RepositoryProvider(
      create: (context) => RunRecorder(
        SensorService.create(useSimulation: _useSimulation),
      ),
      child: BlocProvider(
        create: (context) => CadenceBloc(
          sensorService: context.read<RunRecorder>(),
        )..add(StartCadenceDetection()),
        child: _CadencePageContent(onOpenSettings: onOpenSettings),
      ),
    );
  }
}

class _CadencePageContent extends StatelessWidget {
  const _CadencePageContent({this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CadenceBloc, CadenceState>(
      builder: (context, state) => CadenceDashboard(
        state: state,
        onOpenSettings: onOpenSettings,
        onToggleTracking: () {
          final isStopped = state is CadenceError ||
              state is CadenceLoaded && state.currentState == 'stopped';
          context.read<CadenceBloc>().add(
                isStopped ? StartCadenceDetection() : StopCadenceDetection(),
              );
        },
      ),
    );
  }
}

class _Reading {
  const _Reading({
    required this.mode,
    required this.headline,
    required this.detail,
    this.steps,
    this.words = '',
    this.caption = 'steps per minute',
    this.signal = 0,
    this.isRunning = true,
    this.action = 'Stop',
    this.samples = const [],
  });

  factory _Reading.of(CadenceState state) {
    if (state is CadenceError) {
      return _Reading(
        mode: RunnerMode.error,
        words: 'Not tracking',
        caption: '',
        headline: 'Tracking could not start',
        detail: state.message,
        isRunning: false,
        action: 'Try again',
      );
    }
    if (state is! CadenceLoaded) {
      return const _Reading(
        mode: RunnerMode.loading,
        words: 'Start moving',
        caption: 'finding your cadence',
        headline: 'Listening for your steps',
        detail: 'The first reading takes about 5 seconds',
      );
    }

    final steps = state.hasReliableCadence ? state.bpm.round() : null;
    if (state.currentState == 'stopped') {
      return _Reading(
        mode: RunnerMode.stopped,
        steps: steps,
        words: 'Ready to run',
        caption: steps == null ? 'tracking is off' : 'steps per minute',
        headline: 'Stopped',
        detail:
            steps == null ? 'Press start, then run' : 'Showing your last pace',
        isRunning: false,
        action: 'Start',
        samples: state.timeSeriesData,
      );
    }
    if (steps == null) {
      return _Reading(
        mode: RunnerMode.searching,
        words: 'Keep moving',
        caption: '',
        headline: 'No steady pace yet',
        detail: 'Keep your rhythm and hold the phone snug',
        samples: state.timeSeriesData,
      );
    }
    final isSampling = state.currentState == 'sampling';
    final (signal, detail) = switch (state.confidence) {
      < 0.16 => (1, 'Weak signal, hold the phone snug'),
      < 0.28 => (3, 'Good signal'),
      _ => (4, 'Strong signal'),
    };
    final isWeak = signal == 1;
    return _Reading(
      mode: isWeak
          ? RunnerMode.weak
          : isSampling
              ? RunnerMode.running
              : RunnerMode.holding,
      steps: steps,
      headline: isWeak
          ? 'Rough reading'
          : isSampling
              ? 'Measuring now'
              : 'Holding this pace',
      detail: isSampling || isWeak ? detail : '$detail, next check soon',
      signal: signal,
      samples: state.timeSeriesData,
    );
  }

  final RunnerMode mode;
  final int? steps;
  final String words;
  final String caption;
  final String headline;
  final String detail;
  final int signal;
  final bool isRunning;
  final String action;
  final List<double> samples;
}

class CadenceDashboard extends StatelessWidget {
  const CadenceDashboard({
    super.key,
    required this.state,
    this.onOpenSettings,
    required this.onToggleTracking,
  });

  final CadenceState state;
  final VoidCallback? onOpenSettings;
  final VoidCallback onToggleTracking;

  void _toggle() {
    HapticFeedback.mediumImpact();
    onToggleTracking();
  }

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final reading = _Reading.of(state);
    final onStart = reading.isRunning ? null : _toggle;
    final isBigText = MediaQuery.textScalerOf(context).scale(10) >= 14.5;

    return Scaffold(
      backgroundColor: palette.posterField,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > constraints.maxHeight;
          final isCompact = isBigText || constraints.maxHeight < 640;
          final bar = _TopBar(onOpenSettings: onOpenSettings);
          final control = PacifyButton(
            label: reading.action,
            semanticLabel: switch (reading.action) {
              'Try again' => 'Try to start tracking again',
              final action => '$action tracking',
            },
            icon: reading.mode == RunnerMode.error
                ? Icons.refresh_rounded
                : reading.isRunning
                    ? Icons.stop_rounded
                    : Icons.play_arrow_rounded,
            tone: reading.isRunning ? ButtonTone.stop : ButtonTone.start,
            minHeight: isCompact ? 56 : 68,
            fontSize: isCompact ? 20 : 24,
            widthAxis: 124,
            onPressed: _toggle,
          );

          if (isWide) {
            return _Poster(
              reading: reading,
              onStart: onStart,
              horizontalAnchor: 0.74,
              groundRatio: 0.90,
              scaleFactor: 0.86,
              maxWidthScale: 0.56,
              child: SafeArea(
                child: Column(
                  children: [
                    bar,
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: (constraints.maxWidth * 0.5).clamp(260, 440),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                            child: Column(
                              children: [
                                Expanded(
                                  child: CustomScrollView(
                                    slivers: [
                                      SliverFillRemaining(
                                        hasScrollBody: false,
                                        child: Column(
                                          children: [
                                            _Readout(
                                              reading: reading,
                                              onStart: onStart,
                                              height:
                                                  (constraints.maxHeight * 0.3)
                                                      .clamp(80, 126),
                                              isCompact: true,
                                            ),
                                            const Spacer(),
                                            _Status(
                                              reading: reading,
                                              isCompact: true,
                                              isOnPoster: true,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                control,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final poster = LayoutBuilder(
            builder: (context, constraints) {
              final topInset = MediaQuery.paddingOf(context).top;
              final margin = isCompact ? 16.0 : 20.0;
              return _Poster(
                reading: reading,
                onStart: onStart,
                horizontalAnchor: isCompact ? 0.58 : 0.59,
                groundRatio: isCompact ? 0.895 : 0.89,
                scaleFactor: isCompact ? 0.56 : 0.69,
                maxWidthScale: isCompact ? 0.96 : 1.18,
                child: Padding(
                  padding: EdgeInsets.only(top: topInset),
                  child: Column(
                    children: [
                      bar,
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: margin),
                        child: _Readout(
                          reading: reading,
                          onStart: onStart,
                          height: ((constraints.maxHeight - topInset) *
                                  (isCompact ? 0.22 : 0.245))
                              .clamp(80, 168),
                          isCompact: isCompact,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
          final status = _Status(reading: reading, isCompact: isCompact);
          return Column(
            children: [
              Expanded(
                child: isBigText
                    ? ColoredBox(
                        color: palette.dock,
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              SizedBox(
                                height: max(400, constraints.maxHeight * 0.6),
                                child: poster,
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                child: status,
                              ),
                            ],
                          ),
                        ),
                      )
                    : poster,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.dock,
                  border: Border(
                    top: BorderSide(color: palette.dockBorder, width: 1.5),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: isCompact
                        ? const EdgeInsets.fromLTRB(16, 10, 16, 12)
                        : const EdgeInsets.fromLTRB(20, 14, 20, 18),
                    child: Column(
                      children: [
                        if (!isBigText) ...[
                          status,
                          SizedBox(height: isCompact ? 10 : 14),
                        ],
                        control,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({
    required this.reading,
    required this.horizontalAnchor,
    required this.groundRatio,
    required this.scaleFactor,
    required this.maxWidthScale,
    required this.child,
    this.onStart,
  });

  final _Reading reading;
  final double horizontalAnchor;
  final double groundRatio;
  final double scaleFactor;
  final double maxWidthScale;
  final Widget child;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onStart,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: RunnerStage(
              mode: reading.mode,
              stepsPerMinute: (reading.steps ?? 0).toDouble(),
              motionSamples: reading.samples,
              horizontalAnchor: horizontalAnchor,
              groundRatio: groundRatio,
              scaleFactor: scaleFactor,
              maxWidthScale: maxWidthScale,
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  void _openDiagnostics(BuildContext context) {
    final bloc = context.read<CadenceBloc>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => BlocProvider.value(
          value: bloc,
          child: const CadenceDebugPage(),
        ),
      ),
    );
  }

  void _openRecorder(BuildContext context) {
    final bloc = context.read<CadenceBloc>();
    final recorder = context.read<RunRecorder>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => RunRecorderPage(
          recorder: recorder,
          startTracking: () => bloc.add(StartCadenceDetection()),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);

    Widget action(String tooltip, IconData icon, VoidCallback? onPressed) =>
        SizedBox.square(
          dimension: 48,
          child: IconButton(
            tooltip: tooltip,
            icon: Icon(icon, size: 26, color: palette.posterInk),
            onPressed: onPressed,
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Pacify',
                textScaler: MediaQuery.textScalerOf(context).clamp(
                  maxScaleFactor: 1.35,
                ),
                style: pacifyText(
                  20,
                  weight: 800,
                  width: 122,
                  height: 1.1,
                  color: palette.posterInk,
                ),
              ),
            ),
          ),
          if (kDebugMode)
            action(
              'Open detector diagnostics',
              Icons.monitor_heart_outlined,
              () => _openDiagnostics(context),
            ),
          action(
            'Record a run',
            Icons.fiber_manual_record_outlined,
            () => _openRecorder(context),
          ),
          if (onOpenSettings != null)
            action('Open settings', Icons.settings_outlined, onOpenSettings),
        ],
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({
    required this.reading,
    required this.height,
    required this.isCompact,
    this.onStart,
  });

  final _Reading reading;
  final double height;
  final bool isCompact;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final steps = reading.steps;
    return Semantics(
      container: true,
      button: onStart != null,
      liveRegion: reading.mode == RunnerMode.error,
      label: '${steps == null ? reading.words : '$steps steps per minute'}. '
          '${reading.headline}. ${reading.detail}.',
      onTap: onStart,
      onTapHint: onStart == null ? null : 'start tracking',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: steps == null ? 0 : height,
              maxHeight: height,
            ),
            child: FittedBox(
              fit: steps == null ? BoxFit.scaleDown : BoxFit.contain,
              alignment: Alignment.topLeft,
              child: steps == null
                  ? Text(
                      reading.words,
                      textScaler: TextScaler.noScaling,
                      style: pacifyText(
                        isCompact ? 54 : 76,
                        weight: 860,
                        width: 82,
                        height: 0.94,
                        letterSpacing: -1.4,
                        color: reading.mode == RunnerMode.error
                            ? palette.posterErrorInk
                            : palette.posterInk,
                      ),
                    )
                  : PosterText(
                      '$steps',
                      textScaler: TextScaler.noScaling,
                      knockoutColor: palette.posterField,
                      knockoutWidth: 8,
                      style: pacifyText(
                        220,
                        weight: 880,
                        width: 84,
                        height: 0.84,
                        letterSpacing: -3.5,
                        color: reading.mode == RunnerMode.stopped
                            ? palette.posterQuietNumber
                            : palette.posterInk,
                        tabular: true,
                      ),
                    ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            height: 8,
            child: reading.mode == RunnerMode.weak
                ? CustomPaint(
                    painter: _WeakRulePainter(color: palette.posterErrorInk),
                  )
                : null,
          ),
          Text(
            reading.caption,
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
            style: pacifyText(
              isCompact ? 13.5 : 15.5,
              weight: 700,
              width: 106,
              height: 1.15,
              color: palette.posterMutedInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeakRulePainter extends CustomPainter {
  const _WeakRulePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width * 0.48; x += 20) {
      canvas.drawLine(Offset(x, y), Offset(x + 12, y), paint);
    }
  }

  @override
  bool shouldRepaint(_WeakRulePainter old) => old.color != color;
}

class _Status extends StatelessWidget {
  const _Status({
    required this.reading,
    required this.isCompact,
    this.isOnPoster = false,
  });

  final _Reading reading;
  final bool isCompact;
  final bool isOnPoster;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final detailColor = isOnPoster ? palette.posterMutedInk : palette.mutedInk;
    final alert = isOnPoster ? palette.posterErrorInk : palette.terracotta;
    final active = isOnPoster ? palette.posterInk : palette.green;

    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: isCompact ? 44 : 50),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reading.headline,
                    style: pacifyText(
                      isCompact ? 17 : 20,
                      weight: 760,
                      width: 96,
                      height: 1.16,
                      color: isOnPoster ? palette.posterInk : palette.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reading.detail,
                    style: pacifyText(
                      isCompact ? 13.5 : 15,
                      weight: 480,
                      width: 96,
                      height: 1.26,
                      color: detailColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            if (reading.signal > 0)
              SignalBars(
                level: reading.signal,
                isWeak: reading.mode == RunnerMode.weak,
                onPoster: isOnPoster,
              )
            else
              switch (reading.mode) {
                RunnerMode.error =>
                  Icon(Icons.error_outline_rounded, size: 28, color: alert),
                RunnerMode.stopped => Icon(
                    Icons.pause_circle_outline_rounded,
                    size: 28,
                    color: detailColor,
                  ),
                RunnerMode.searching =>
                  Icon(Icons.sensors_rounded, size: 28, color: alert),
                _ => Icon(Icons.sensors_rounded, size: 28, color: active),
              },
          ],
        ),
      ),
    );
  }
}
