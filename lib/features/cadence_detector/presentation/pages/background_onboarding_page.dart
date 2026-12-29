import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pacify/ui/controls.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/onboarding_layout.dart';
import 'package:pacify/ui/pacify_theme.dart';

class BackgroundOnboardingPage extends StatelessWidget {
  const BackgroundOnboardingPage({
    super.key,
    required this.allow,
    required this.onDone,
  });

  final AsyncCallback allow;
  final VoidCallback onDone;

  Future<void> _allow() async {
    await allow();
    onDone();
  }

  @override
  Widget build(BuildContext context) {
    final body = pacifyText(
      16.5,
      weight: 470,
      width: 96,
      height: 1.42,
      color: PacifyPalette.of(context).ink,
    );
    return OnboardingLayout(
      mode: RunnerMode.onboardingReady,
      headline: 'Track your whole run',
      story: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'To save battery, your phone can close Pacify a few minutes '
              'after the screen turns off. That ends your run.',
              style: body,
            ),
            const SizedBox(height: 12),
            Text(
              'Allow background use and your phone should leave Pacify '
              'running until you stop.',
              style: body,
            ),
          ],
        ),
      ),
      actions: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PacifyButton(
              label: 'Allow background use',
              onPressed: _allow,
            ),
            const SizedBox(height: 10),
            PacifyButton(
              label: 'Not now',
              tone: ButtonTone.quiet,
              minHeight: 52,
              fontSize: 16,
              onPressed: onDone,
            ),
          ],
        ),
      ),
    );
  }
}
