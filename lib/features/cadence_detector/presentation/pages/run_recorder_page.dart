import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:share_plus/share_plus.dart';

const _placements = [
  'Hand',
  'Front pocket',
  'Back pocket',
  'Armband',
  'Waist belt',
];

class RunRecorderPage extends StatefulWidget {
  const RunRecorderPage({
    super.key,
    required this.recorder,
    required this.startTracking,
  });

  final RunRecorder recorder;
  final VoidCallback startTracking;

  @override
  State<RunRecorderPage> createState() => _RunRecorderPageState();
}

class _RunRecorderPageState extends State<RunRecorderPage> {
  String? _placement;

  Future<void> _start() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.recorder.startRecording(_placement!);
      widget.startTracking();
    } on FileSystemException {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Pacify could not create the recording. Try again.'),
        ),
      );
    }
  }

  Future<void> _share(List<File> files) => SharePlus.instance.share(
        ShareParams(
          files: [
            for (final file in files) XFile(file.path, mimeType: 'text/csv'),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Record a run')),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: widget.recorder.elapsed,
          builder: (context, elapsed, _) => ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            children:
                elapsed == null ? _idle(context) : _recording(context, elapsed),
          ),
        ),
      ),
    );
  }

  List<Widget> _recording(BuildContext context, Duration elapsed) {
    final textTheme = Theme.of(context).textTheme;
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');

    return [
      Text(
        '${elapsed.inMinutes}:$seconds',
        textAlign: TextAlign.center,
        style: textTheme.displayLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Recording motion. You can lock the phone. '
        'Keep it in the same place for the whole recording.',
        textAlign: TextAlign.center,
        style: textTheme.bodyLarge,
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: widget.recorder.stopRecording,
        icon: const Icon(Icons.stop),
        label: const Text('Stop recording'),
      ),
    ];
  }

  List<Widget> _idle(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;

    return [
      if (widget.recorder.writeFailed) ...[
        Text(
          'Recording stopped because the phone could not save it. '
          'Free up some storage, then start again.',
          style: textTheme.bodyLarge?.copyWith(color: colors.error),
        ),
        const SizedBox(height: 24),
      ] else if (widget.recorder.trackingStopped) ...[
        Text(
          'Recording stopped because tracking stopped.',
          style: textTheme.bodyLarge?.copyWith(color: colors.error),
        ),
        const SizedBox(height: 24),
      ],
      Text('Where will the phone be?', style: textTheme.titleMedium),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final placement in _placements)
            ChoiceChip(
              label: Text(placement),
              selected: _placement == placement,
              onSelected: (_) => setState(() => _placement = placement),
            ),
        ],
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: _placement == null ? null : _start,
        icon: const Icon(Icons.fiber_manual_record),
        label: const Text('Start recording'),
      ),
      const SizedBox(height: 40),
      FutureBuilder<List<File>>(
        future: widget.recorder.recordings(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Could not load saved recordings.');
          }
          final files = snapshot.data ?? const [];
          if (files.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Saved recordings', style: textTheme.titleMedium),
              for (final file in files) _tile(file),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _share(files),
                icon: const Icon(Icons.share),
                label: const Text('Share all'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ],
          );
        },
      ),
    ];
  }

  Widget _tile(File file) {
    final [date, time, placement] = file.uri.pathSegments.last
        .replaceFirst('.csv', '')
        .replaceFirst('t', '_', 10)
        .split('_');
    final megabytes = (file.lengthSync() / 1e6).toStringAsFixed(1);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(placement.replaceAll('-', ' ')),
      subtitle: Text('$date ${time.replaceAll('-', ':')}, $megabytes MB'),
      trailing: IconButton(
        tooltip: 'Share recording',
        icon: const Icon(Icons.share),
        onPressed: () => _share([file]),
      ),
    );
  }
}
