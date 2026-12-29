import 'package:flutter/material.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/runner.dart';

class HeadlinePoster extends StatelessWidget {
  const HeadlinePoster({
    super.key,
    required this.mode,
    required this.bar,
    required this.headline,
    this.icon,
    this.isWide = false,
    this.isCompact = false,
  });

  final RunnerMode mode;
  final Widget bar;
  final String headline;
  final IconData? icon;
  final bool isWide;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return ColoredBox(
      color: palette.posterField,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: RunnerStage(
              mode: mode,
              horizontalAnchor: isWide ? 0.72 : 0.77,
              scaleFactor: isWide ? 0.74 : 0.76,
              maxWidthScale: isWide ? 0.80 : 0.98,
            ),
          ),
          SafeArea(
            right: false,
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                bar,
                SizedBox(height: isCompact ? 12 : 24),
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, constraints) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: Container(
                        width: constraints.maxWidth * (isWide ? 0.7 : 0.62),
                        padding: const EdgeInsets.only(left: 20, bottom: 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (icon != null) ...[
                              Icon(
                                icon,
                                size: isCompact ? 26 : 32,
                                color: palette.posterInk,
                              ),
                              const SizedBox(height: 8),
                            ],
                            Semantics(
                              header: true,
                              child: Text(
                                headline,
                                textScaler: MediaQuery.textScalerOf(context)
                                    .clamp(maxScaleFactor: isWide ? 1 : 1.2),
                                style: pacifyText(
                                  isWide
                                      ? 28
                                      : isCompact
                                          ? 26
                                          : 38,
                                  weight: 880,
                                  width: 78,
                                  height: 0.98,
                                  letterSpacing: -0.8,
                                  color: palette.posterInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
