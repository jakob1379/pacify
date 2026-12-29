import 'package:flutter/material.dart';
import 'package:pacify/ui/pacify_theme.dart';

enum ButtonTone { start, stop, quiet }

class PacifyButton extends StatelessWidget {
  const PacifyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = ButtonTone.start,
    this.icon,
    this.loading = false,
    this.minHeight = 60,
    this.fontSize = 20,
    this.widthAxis,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonTone tone;
  final IconData? icon;
  final bool loading;
  final double minHeight;
  final double fontSize;
  final double? widthAxis;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final enabled = onPressed != null;

    final (bg, fg, border) = switch ((tone, enabled)) {
      (_, false) => (
          palette.disabledBg,
          palette.disabledFg,
          palette.dockBorder
        ),
      (ButtonTone.start, true) => (
          palette.green,
          palette.onGreen,
          Colors.transparent,
        ),
      (ButtonTone.stop, true) => (
          palette.terracotta,
          palette.onTerracotta,
          Colors.transparent,
        ),
      (ButtonTone.quiet, true) => (
          palette.quietBg,
          palette.ink,
          palette.quietBorder,
        ),
    };

    final resolvedWidth =
        widthAxis ?? (tone == ButtonTone.quiet ? 104.0 : 122.0);

    final text = Text(
      label,
      textAlign: TextAlign.center,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
      style: pacifyText(
        fontSize,
        weight: tone == ButtonTone.quiet ? 640 : 800,
        width: resolvedWidth,
        height: 1.12,
        color: fg,
      ),
    );

    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading) ...[
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: fg,
            ),
          ),
          const SizedBox(width: 12),
        ] else if (icon != null) ...[
          Icon(icon, size: (fontSize * 1.12).clamp(20, 30), color: fg),
          const SizedBox(width: 10),
        ],
        Flexible(
          // A single word would otherwise break in the middle.
          child: icon != null || loading || !label.contains(' ')
              ? FittedBox(fit: BoxFit.scaleDown, child: text)
              : text,
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel ?? label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: border,
            width: border == Colors.transparent ? 0 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Center(child: content),
            ),
          ),
        ),
      ),
    );
  }
}

class PosterText extends StatelessWidget {
  const PosterText(
    this.text, {
    super.key,
    required this.style,
    required this.knockoutColor,
    this.knockoutWidth = 9.0,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow,
    this.textScaler,
  });

  final String text;
  final TextStyle style;
  final Color knockoutColor;
  final double knockoutWidth;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextScaler? textScaler;

  @override
  Widget build(BuildContext context) {
    final knockoutStyle = style.copyWith(
      color: null,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = knockoutWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = knockoutColor,
    );

    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        ExcludeSemantics(
          child: Text(
            text,
            textAlign: textAlign,
            maxLines: maxLines,
            overflow: overflow,
            textScaler: textScaler,
            style: knockoutStyle,
          ),
        ),
        Text(
          text,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          textScaler: textScaler,
          style: style,
        ),
      ],
    );
  }
}

class SignalBars extends StatelessWidget {
  const SignalBars({
    super.key,
    required this.level,
    this.isWeak = false,
    this.onPoster = false,
  });

  final int level;
  final bool isWeak;
  final bool onPoster;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final activeColor = onPoster
        ? (isWeak ? palette.posterErrorInk : palette.posterInk)
        : (isWeak ? palette.terracotta : palette.green);
    final inactiveColor = onPoster
        ? palette.posterMutedInk.withValues(alpha: 0.45)
        : palette.dockBorder;
    return ExcludeSemantics(
      child: SizedBox(
        width: 34,
        height: 24,
        child: CustomPaint(
          painter: _SignalBarsPainter(
            level: level,
            activeColor: activeColor,
            inactiveColor: inactiveColor,
          ),
        ),
      ),
    );
  }
}

class _SignalBarsPainter extends CustomPainter {
  const _SignalBarsPainter({
    required this.level,
    required this.activeColor,
    required this.inactiveColor,
  });

  final int level;
  final Color activeColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 4;
    const gap = 3.5;
    final barW = (size.width - gap * (count - 1)) / count;
    for (var i = 0; i < count; i++) {
      final frac = (i + 1) / count;
      final h = size.height * (0.36 + 0.64 * frac);
      final left = i * (barW + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - h, barW, h),
        const Radius.circular(2),
      );
      if (i < level) {
        canvas.drawRRect(rect, Paint()..color = activeColor);
      } else {
        canvas.drawRRect(
          rect,
          Paint()
            ..color = inactiveColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SignalBarsPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.inactiveColor != inactiveColor;
}

class PasswordNote extends StatelessWidget {
  const PasswordNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline_rounded, size: 20, color: palette.subtleInk),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: pacifyText(
              14.5,
              weight: 460,
              width: 96,
              height: 1.4,
              color: palette.subtleInk,
            ),
          ),
        ),
      ],
    );
  }
}
