import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_debug_page.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/run_recorder_page.dart';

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
    return Scaffold(
      body: BlocBuilder<CadenceBloc, CadenceState>(
        builder: (context, state) {
          if (state is CadenceError) {
            return _CadenceErrorView(
              message: state.message,
              onOpenSettings: onOpenSettings,
            );
          }
          if (state is CadenceLoaded) {
            final isStopped = state.currentState == 'stopped';
            return CadenceDashboard(
              state: state,
              onOpenSettings: onOpenSettings,
              onToggleTracking: () {
                context.read<CadenceBloc>().add(
                      isStopped
                          ? StartCadenceDetection()
                          : StopCadenceDetection(),
                    );
              },
            );
          }

          return _LoadingCadenceView(
            onOpenSettings: onOpenSettings,
            onStopTracking: () {
              context.read<CadenceBloc>().add(StopCadenceDetection());
            },
          );
        },
      ),
    );
  }
}

class CadenceDashboard extends StatelessWidget {
  const CadenceDashboard({
    super.key,
    required this.state,
    this.onOpenSettings,
    this.onToggleTracking,
  });

  final CadenceLoaded state;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onToggleTracking;

  @override
  Widget build(BuildContext context) {
    final isStopped = state.currentState == 'stopped';
    final confidence = (state.confidence.clamp(0.0, 1.0) * 100).round();
    final pace = state.hasReliableCadence ? state.bpm.toStringAsFixed(0) : '--';
    final actionLabel =
        isStopped ? 'Start pace tracking' : 'Stop pace tracking';

    return _CadenceShell(
      onOpenSettings: onOpenSettings,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Visibility(
            visible: !isStopped,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: _MonitoringStatus(
              phase: isStopped ? 'sampling' : state.currentState,
            ),
          ),
          const SizedBox(height: 24),
          _PaceBlock(
            pace: pace,
            onTap: onToggleTracking,
            actionLabel: onToggleTracking == null ? null : actionLabel,
            isStopped: isStopped,
          ),
          const SizedBox(height: 24),
          _Confidence(value: confidence),
        ],
      ),
    );
  }
}

class _CadenceShell extends StatelessWidget {
  const _CadenceShell({required this.body, this.onOpenSettings});

  final Widget body;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 360 ? 16.0 : 24.0;
            final headerGap = constraints.maxHeight < 500 ? 20.0 : 40.0;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                16,
                horizontalPadding,
                24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(onOpenSettings: onOpenSettings),
                      SizedBox(height: headerGap),
                      body,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Pacify',
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ),
          ),
        ),
        if (kDebugMode)
          SizedBox.square(
            dimension: 48,
            child: IconButton(
              tooltip: 'Open detector diagnostics',
              icon: const Icon(Icons.monitor_heart_outlined),
              onPressed: () {
                final bloc = context.read<CadenceBloc>();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => BlocProvider.value(
                      value: bloc,
                      child: const CadenceDebugPage(),
                    ),
                  ),
                );
              },
            ),
          ),
        SizedBox.square(
          dimension: 48,
          child: IconButton(
            tooltip: 'Record a run',
            icon: const Icon(Icons.fiber_manual_record_outlined),
            onPressed: () {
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
            },
          ),
        ),
        if (onOpenSettings != null)
          SizedBox.square(
            dimension: 48,
            child: IconButton(
              tooltip: 'Open settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: onOpenSettings,
            ),
          ),
      ],
    );
  }
}

class _MonitoringStatus extends StatelessWidget {
  const _MonitoringStatus({required this.phase});

  final String phase;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (phase) {
      'sampling' => ('Measuring now', Icons.sensors, colors.tertiary),
      _ => ('Between samples', Icons.schedule, colors.secondary),
    };

    return Semantics(
      label: 'Monitoring phase: $label',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaceBlock extends StatelessWidget {
  const _PaceBlock({
    required this.pace,
    this.onTap,
    this.actionLabel,
    this.isStopped = false,
  });

  final String pace;
  final VoidCallback? onTap;
  final String? actionLabel;
  final bool isStopped;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final paceLabel =
        pace == '--' ? 'Pace unavailable' : 'Pace: $pace beats per minute';
    final backgroundColor = isStopped ? colors.error : colors.primary;
    final foregroundColor = isStopped ? colors.onError : colors.onPrimary;
    final semanticsLabel = actionLabel == null
        ? paceLabel
        : isStopped
            ? '$paceLabel. Tracking stopped. $actionLabel'
            : '$paceLabel. $actionLabel';

    return Semantics(
      label: semanticsLabel,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    pace,
                    maxLines: 1,
                    style: textTheme.displayLarge?.copyWith(
                      color: foregroundColor,
                      fontSize: 88,
                      fontWeight: FontWeight.w700,
                      height: 0.95,
                      letterSpacing: -2,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'BPM',
                  style: textTheme.labelLarge?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                  ),
                ),
                if (actionLabel != null) ...[
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isStopped ? Icons.play_arrow : Icons.stop,
                        size: 18,
                        color: foregroundColor,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isStopped
                              ? 'Start tracking'
                              : 'Tap to ${actionLabel!.toLowerCase()}',
                          textAlign: TextAlign.center,
                          style: textTheme.labelLarge?.copyWith(
                            color: foregroundColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Confidence extends StatelessWidget {
  const _Confidence({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      label: 'Confidence: $value percent',
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Confidence',
                  style: textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$value%',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: value / 100,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: colors.primary,
            backgroundColor: colors.surfaceContainerHighest,
          ),
        ],
      ),
    );
  }
}

class _LoadingCadenceView extends StatelessWidget {
  const _LoadingCadenceView({
    required this.onStopTracking,
    this.onOpenSettings,
  });

  final VoidCallback onStopTracking;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return _CadenceShell(
      onOpenSettings: onOpenSettings,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Visibility(
            visible: false,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: _MonitoringStatus(phase: 'sampling'),
          ),
          const SizedBox(height: 24),
          _PaceBlock(
            pace: '--',
            onTap: onStopTracking,
            actionLabel: 'Stop pace tracking',
          ),
        ],
      ),
    );
  }
}

class _CadenceErrorView extends StatelessWidget {
  const _CadenceErrorView({required this.message, this.onOpenSettings});

  final String message;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return _CadenceShell(
      onOpenSettings: onOpenSettings,
      body: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Semantics(
              label: 'Error: $message',
              liveRegion: true,
              excludeSemantics: true,
              child: Column(
                children: [
                  Icon(Icons.error_outline, color: colors.error, size: 40),
                  const SizedBox(height: 16),
                  Text(
                    'Monitoring unavailable',
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () {
                context.read<CadenceBloc>().add(StartCadenceDetection());
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
