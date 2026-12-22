import 'package:flutter/material.dart';
import 'package:pacify/ui/pacify_theme.dart';

enum LaceTone { go, stop, quiet }

class LaceButton extends StatefulWidget {
  const LaceButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.semanticLabel,
    this.icon,
    this.tone = LaceTone.go,
    this.minHeight = 60,
    this.textSize = 20,
  });

  final String label;
  final String? semanticLabel;
  final IconData? icon;
  final VoidCallback? onPressed;
  final LaceTone tone;
  final double minHeight;
  final double textSize;

  @override
  State<LaceButton> createState() => _LaceButtonState();
}

class _LaceButtonState extends State<LaceButton> {
  bool _isPressed = false;

  @override
  void didUpdateWidget(LaceButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) _isPressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final isEnabled = widget.onPressed != null;
    final (background, foreground) = switch (widget.tone) {
      LaceTone.quiet => (
          Colors.transparent,
          isEnabled ? palette.ink : palette.softInk
        ),
      _ when !isEnabled => (palette.print, palette.softInk),
      LaceTone.go => (palette.go, palette.onGo),
      LaceTone.stop => (PacifyPalette.lace, PacifyPalette.onLace),
    };

    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: gabarito(
        widget.textSize,
        weight: widget.tone == LaceTone.quiet ? 600 : 800,
        height: 1.15,
        color: foreground,
      ),
    );

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: widget.semanticLabel ?? widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: _isPressed ? 0.95 : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : Duration(milliseconds: _isPressed ? 70 : 320),
        curve: _isPressed ? Curves.easeOut : Curves.easeOutBack,
        child: Material(
          color: background,
          shape: StadiumBorder(
            side: widget.tone == LaceTone.quiet
                ? BorderSide(
                    color: isEnabled ? palette.softInk : palette.print,
                    width: 2,
                  )
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (value) {
              // InkWell also reports the release while it is being disabled,
              // which is during a build.
              if (value != _isPressed) setState(() => _isPressed = value);
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.minHeight),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(
                        widget.icon,
                        size: widget.textSize * 1.25,
                        color: foreground,
                      ),
                      SizedBox(width: widget.textSize * 0.35),
                    ],
                    Flexible(
                      // A single word would otherwise break in the middle.
                      child: widget.icon != null || !widget.label.contains(' ')
                          ? FittedBox(fit: BoxFit.scaleDown, child: label)
                          : label,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The slanted lace bars of the app icon, filled from the bottom up.
class LaceBars extends StatelessWidget {
  const LaceBars({super.key, required this.filled, this.total = 4});

  final int filled;
  final int total;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return SizedBox(
      width: 11.0 * total,
      height: 22,
      child: CustomPaint(
        painter: _LaceBarsPainter(
          filled: filled,
          total: total,
          on: filled == 1 && total > 1 ? palette.alert : palette.go,
          off: palette.softInk,
        ),
      ),
    );
  }
}

class _LaceBarsPainter extends CustomPainter {
  const _LaceBarsPainter({
    required this.filled,
    required this.total,
    required this.on,
    required this.off,
  });

  final int filled;
  final int total;
  final Color on;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < total; i++) {
      final isOn = i < filled;
      canvas.drawLine(
        Offset(i * 11 + 3, size.height - 3),
        Offset(i * 11 + 8, 3),
        Paint()
          ..color = isOn ? on : off
          ..strokeCap = StrokeCap.round
          ..strokeWidth = isOn ? 6 : 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_LaceBarsPainter old) =>
      old.filled != filled || old.on != on || old.off != off;
}
