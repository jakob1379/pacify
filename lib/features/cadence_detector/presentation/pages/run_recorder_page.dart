import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:pacify/ui/lace.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/page_header.dart';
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
      body: SafeArea(
        child: Column(
          children: [
            const PageHeader('Record a run'),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: widget.recorder.elapsed,
                builder: (context, elapsed, _) => elapsed == null
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: _idle(context),
                      )
                    : _recording(context, elapsed),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String text, {double size = 30}) =>
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: Text(
          text,
          style: gabarito(
            size,
            weight: 800,
            height: 1.05,
            color: PacifyPalette.of(context).ink,
          ),
        ),
      );

  Widget _recording(BuildContext context, Duration elapsed) {
    final palette = PacifyPalette.of(context);
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              SizedBox(
                height: 120,
                child: FittedBox(
                  child: Text(
                    '${elapsed.inMinutes}:$seconds',
                    textScaler: TextScaler.noScaling,
                    style: gabarito(
                      160,
                      weight: 900,
                      height: 0.86,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _title(context, 'Recording motion'),
              const SizedBox(height: 12),
              Text(
                'You can lock the phone. '
                'Keep it in the same place for the whole recording.',
                style: gabarito(18, color: palette.softInk),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: LaceButton(
            label: 'Stop recording',
            icon: Icons.stop_rounded,
            tone: LaceTone.stop,
            minHeight: 84,
            textSize: 26,
            onPressed: widget.recorder.stopRecording,
          ),
        ),
      ],
    );
  }

  List<Widget> _idle(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final failure = widget.recorder.writeFailed
        ? 'Recording stopped because the phone could not save it. '
            'Free up some storage, then start again.'
        : widget.recorder.trackingStopped
            ? 'Recording stopped because tracking stopped.'
            : null;

    return [
      if (failure != null) ...[
        Row(
          children: [
            Icon(Icons.error_rounded, size: 28, color: palette.alert),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                failure,
                style: gabarito(
                  17,
                  weight: 600,
                  height: 1.25,
                  color: palette.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
      _title(context, 'Where will the phone be?'),
      const SizedBox(height: 20),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final placement in _placements)
            ChoiceChip(
              label: Text(placement),
              labelStyle: gabarito(
                18,
                weight: 600,
                color: _placement == placement ? palette.onGo : palette.ink,
              ),
              padding: const EdgeInsets.all(10),
              shape: const StadiumBorder(),
              side: BorderSide.none,
              backgroundColor: palette.print,
              selectedColor: palette.go,
              checkmarkColor: palette.onGo,
              selected: _placement == placement,
              onSelected: (_) => setState(() => _placement = placement),
            ),
        ],
      ),
      const SizedBox(height: 24),
      LaceButton(
        label: 'Start recording',
        icon: Icons.fiber_manual_record,
        minHeight: 68,
        textSize: 22,
        onPressed: _placement == null ? null : _start,
      ),
      const SizedBox(height: 40),
      FutureBuilder<List<File>>(
        future: widget.recorder.recordings(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(
              'Could not load saved recordings.',
              style: gabarito(17, color: palette.ink),
            );
          }
          final files = snapshot.data ?? const [];
          if (files.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title(context, 'Saved recordings', size: 24),
              const SizedBox(height: 8),
              for (final file in files) _tile(file),
              const SizedBox(height: 16),
              LaceButton(
                label: 'Share all',
                icon: Icons.share_rounded,
                tone: LaceTone.quiet,
                onPressed: () => _share(files),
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

    final palette = PacifyPalette.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        placement.replaceAll('-', ' '),
        style: gabarito(18, weight: 600, color: palette.ink),
      ),
      subtitle: Text(
        '$date ${time.replaceAll('-', ':')}, $megabytes MB',
        style: gabarito(15, color: palette.softInk),
      ),
      trailing: IconButton(
        tooltip: 'Share recording',
        icon: Icon(Icons.share_rounded, color: palette.ink),
        onPressed: () => _share([file]),
      ),
    );
  }
}
