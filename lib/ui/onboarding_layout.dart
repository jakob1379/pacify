import 'package:flutter/material.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/headline_poster.dart';
import 'package:pacify/ui/pacify_theme.dart';

class OnboardingLayout extends StatelessWidget {
  const OnboardingLayout({
    super.key,
    required this.mode,
    required this.headline,
    required this.story,
    required this.actions,
  });

  final RunnerMode mode;
  final String headline;
  final Widget story;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > constraints.maxHeight &&
              constraints.maxWidth >= 560;
          final isCompact = constraints.maxHeight < 640;
          final pinsActions = MediaQuery.textScalerOf(context).scale(10) < 14;
          final poster = HeadlinePoster(
            mode: mode,
            bar: const _Wordmark(),
            headline: headline,
            isWide: isWide,
            isCompact: isCompact,
          );
          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 11, child: poster),
                Expanded(
                  flex: 13,
                  child: SafeArea(
                    left: false,
                    child: pinsActions
                        ? Column(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(child: story),
                              ),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: constraints.maxHeight * 0.75,
                                ),
                                child: SingleChildScrollView(child: actions),
                              ),
                            ],
                          )
                        : SingleChildScrollView(
                            child: Column(children: [story, actions]),
                          ),
                  ),
                ),
              ],
            );
          }
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      SizedBox(
                        height:
                            (constraints.maxHeight * (isCompact ? 0.34 : 0.43))
                                .clamp(186, 400),
                        child: poster,
                      ),
                      story,
                      if (!pinsActions) SafeArea(top: false, child: actions),
                    ],
                  ),
                ),
              ),
              if (pinsActions)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.75,
                  ),
                  child: SingleChildScrollView(
                    child: SafeArea(top: false, child: actions),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Text(
        'Pacify',
        textScaler:
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
        style: pacifyText(
          20,
          weight: 800,
          width: 122,
          height: 1.1,
          color: PacifyPalette.of(context).posterInk,
        ),
      ),
    );
  }
}
