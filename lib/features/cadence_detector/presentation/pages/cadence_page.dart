import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_debug_page.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/run_recorder_page.dart';
import 'package:pacify/ui/feet.dart';
import 'package:pacify/ui/lace.dart';
import 'package:pacify/ui/pacify_theme.dart';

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
    required this.pose,
    required this.headline,
    required this.detail,
    this.steps,
    this.words = '',
    this.signal = 0,
    this.isRunning = true,
    this.action = 'Stop',
  });

  factory _Reading.of(CadenceState state) {
    if (state is CadenceError) {
      return _Reading(
        pose: FeetPose.failed,
        words: 'Not\ntracking',
        headline: 'Tracking could not start',
        detail: state.message,
        isRunning: false,
        action: 'Try again',
      );
    }
    if (state is! CadenceLoaded) {
      return const _Reading(
        pose: FeetPose.loading,
        words: 'Start\nrunning',
        headline: 'Listening for your steps',
        detail: 'The first reading takes about 5 seconds',
      );
    }

    final steps = state.hasReliableCadence ? state.bpm.round() : null;
    if (state.currentState == 'stopped') {
      return _Reading(
        pose: FeetPose.stopped,
        steps: steps,
        words: 'Ready',
        headline: 'Stopped',
        detail:
            steps == null ? 'Press start, then run' : 'Showing your last pace',
        isRunning: false,
        action: 'Start',
      );
    }
    if (steps == null) {
      return const _Reading(
        pose: FeetPose.searching,
        words: 'Keep\ngoing',
        headline: 'No steady pace yet',
        detail: 'Keep your rhythm and hold the phone snug',
      );
    }
    final isSampling = state.currentState == 'sampling';
    final (signal, detail) = switch (state.confidence) {
      < 0.16 => (1, 'Weak signal, hold the phone snug'),
      < 0.28 => (3, 'Good signal'),
      _ => (4, 'Strong signal'),
    };
    return _Reading(
      pose: isSampling ? FeetPose.measuring : FeetPose.holding,
      steps: steps,
      headline: isSampling ? 'Measuring now' : 'Holding this pace',
      detail: isSampling || signal == 1 ? detail : '$detail, next check soon',
      signal: signal,
    );
  }

  final FeetPose pose;
  final int? steps;
  final String words;
  final String headline;
  final String detail;
  final int signal;
  final bool isRunning;
  final String action;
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
    final reading = _Reading.of(state);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final feet = _FeetButton(
              reading: reading,
              onStart: reading.isRunning ? null : _toggle,
            );
            final bar = _TopBar(onOpenSettings: onOpenSettings);
            final status = _Status(reading: reading);
            final isWide = constraints.maxWidth > constraints.maxHeight;
            final control = MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: LaceButton(
                label: reading.action,
                semanticLabel: switch (reading.action) {
                  'Try again' => 'Try to start tracking again',
                  final action => '$action tracking',
                },
                icon: reading.isRunning
                    ? Icons.stop_rounded
                    : Icons.play_arrow_rounded,
                tone: reading.isRunning ? LaceTone.stop : LaceTone.go,
                minHeight:
                    (constraints.maxHeight * (isWide ? 0.32 : 0.125)).clamp(
                  84,
                  120,
                ),
                textSize: 36,
                onPressed: _toggle,
              ),
            );

            if (isWide) {
              return Row(
                children: [
                  Expanded(child: feet),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(children: [bar, status]),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: control,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Column(
                          children: [
                            bar,
                            Expanded(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 240),
                                child: feet,
                              ),
                            ),
                            status,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: control,
                ),
              ],
            );
          },
        ),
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
            icon: Icon(icon, size: 28, color: palette.ink),
            onPressed: onPressed,
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Pacify',
                style: gabarito(24, weight: 800, color: palette.ink),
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
            action('Open settings', Icons.settings_rounded, onOpenSettings),
        ],
      ),
    );
  }
}

class _FeetButton extends StatelessWidget {
  const _FeetButton({required this.reading, this.onStart});

  final _Reading reading;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final steps = reading.steps;
    final words = reading.words.replaceAll('\n', ' ');
    return Semantics(
      container: true,
      button: onStart != null,
      liveRegion: reading.pose == FeetPose.failed,
      label: '${steps == null ? words : '$steps steps per minute'}. '
          '${reading.headline}. ${reading.detail}.',
      onTap: onStart,
      onTapHint: onStart == null ? null : 'start tracking',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onStart,
        child: Stack(
          children: [
            Positioned.fill(
              child: Feet(
                pose: reading.pose,
                stepsPerMinute: (steps ?? 0).toDouble(),
                colors: FeetColors.ground(palette),
              ),
            ),
            Positioned.fill(
              child: Align(
                alignment: const Alignment(0, 0.2),
                child: FractionallySizedBox(
                  widthFactor: 0.92,
                  heightFactor: steps == null ? 0.36 : 0.46,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: FittedBox(
                          child: Text(
                            steps?.toString() ?? reading.words,
                            textAlign: TextAlign.center,
                            textScaler: TextScaler.noScaling,
                            style: gabarito(
                              steps == null ? 96 : 220,
                              weight: 900,
                              height: steps == null ? 0.92 : 0.86,
                              color: palette.ink,
                            ),
                          ),
                        ),
                      ),
                      if (steps != null)
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.5,
                          child: Text(
                            'steps per minute',
                            maxLines: 1,
                            style:
                                gabarito(22, weight: 700, color: palette.ink),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.reading});

  final _Reading reading;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.5,
              child: Text(
                reading.headline,
                style: gabarito(
                  30,
                  weight: 800,
                  height: 1.15,
                  color: palette.ink,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                if (reading.pose == FeetPose.failed) ...[
                  Icon(Icons.error_rounded, size: 24, color: palette.alert),
                  const SizedBox(width: 8),
                ],
                if (reading.signal > 0) ...[
                  LaceBars(filled: reading.signal),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    reading.detail,
                    style: gabarito(
                      18,
                      weight: 500,
                      height: 1.25,
                      color: palette.softInk,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
