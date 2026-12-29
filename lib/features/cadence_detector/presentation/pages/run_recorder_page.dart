import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:pacify/ui/controls.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/page_header.dart';
import 'package:share_plus/share_plus.dart';

const _placements = [
  'Hand',
  'Chest pocket',
  'Front pocket',
  'Back pocket',
  'Bicep armband',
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
          style: pacifyText(
            size,
            weight: 860,
            width: 82,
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
                    style: pacifyText(
                      160,
                      weight: 880,
                      width: 84,
                      height: 0.86,
                      tabular: true,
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
                style: pacifyText(18, color: palette.mutedInk),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: PacifyButton(
            label: 'Stop recording',
            icon: Icons.stop_rounded,
            tone: ButtonTone.stop,
            minHeight: 84,
            fontSize: 26,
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
            Icon(Icons.error_rounded, size: 28, color: palette.terracotta),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                failure,
                style: pacifyText(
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
              labelStyle: pacifyText(
                18,
                weight: 600,
                color: _placement == placement ? palette.onGreen : palette.ink,
              ),
              padding: const EdgeInsets.all(10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: BorderSide.none,
              backgroundColor: palette.quietBg,
              selectedColor: palette.green,
              checkmarkColor: palette.onGreen,
              selected: _placement == placement,
              onSelected: (_) => setState(() => _placement = placement),
            ),
        ],
      ),
      const SizedBox(height: 24),
      PacifyButton(
        label: 'Start recording',
        icon: Icons.fiber_manual_record,
        minHeight: 68,
        fontSize: 22,
        onPressed: _placement == null ? null : _start,
      ),
      const SizedBox(height: 40),
      FutureBuilder<List<File>>(
        future: widget.recorder.recordings(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(
              'Could not load saved recordings.',
              style: pacifyText(17, color: palette.ink),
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
              PacifyButton(
                label: 'Share all',
                icon: Icons.share_rounded,
                tone: ButtonTone.quiet,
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
        style: pacifyText(18, weight: 600, color: palette.ink),
      ),
      subtitle: Text(
        '$date ${time.replaceAll('-', ':')}, $megabytes MB',
        style: pacifyText(15, color: palette.mutedInk),
      ),
      trailing: IconButton(
        tooltip: 'Share recording',
        icon: Icon(Icons.share_rounded, color: palette.ink),
        onPressed: () => _share([file]),
      ),
    );
  }
}
