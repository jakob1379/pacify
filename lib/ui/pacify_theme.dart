import 'package:flutter/material.dart';

class PacifyPalette extends ThemeExtension<PacifyPalette> {
  const PacifyPalette({
    required this.posterField,
    required this.posterAccent,
    required this.groundSlab,
    required this.groundEdge,
    required this.groundMark,
    required this.groundPulse,
    required this.posterInk,
    required this.posterMutedInk,
    required this.posterQuietNumber,
    required this.posterErrorInk,
    required this.dock,
    required this.dockBorder,
    required this.ink,
    required this.mutedInk,
    required this.subtleInk,
    required this.green,
    required this.onGreen,
    required this.terracotta,
    required this.onTerracotta,
    required this.quietBg,
    required this.quietBorder,
    required this.disabledBg,
    required this.disabledFg,
    required this.alertBg,
    required this.alertInk,
    required this.runnerNear,
    required this.runnerNearHighlight,
    required this.runnerFar,
    required this.runnerShirt,
    required this.runnerShirtShade,
    required this.runnerShirtBand,
    required this.runnerShirtCollar,
    required this.runnerShorts,
    required this.runnerShortsTrim,
    required this.runnerCapCrown,
    required this.runnerCapPanel,
    required this.runnerCapVisor,
    required this.runnerHair,
    required this.shoeNear,
    required this.shoeNearHeel,
    required this.shoeNearAccent,
    required this.shoeFar,
    required this.shoeSole,
    required this.shoeMutedNear,
    required this.shoeMutedFar,
    required this.shadow,
  });

  static const _runnerNear = Color(0xFF1E8098);
  static const _runnerNearHighlight = Color(0xFF42A4BA);
  static const _runnerFar = Color(0xFF155D72);
  static const _runnerShirt = Color(0xFFE64B28);
  static const _runnerShirtShade = Color(0xFFB83318);
  static const _runnerShirtBand = Color(0xFFFAF3E4);
  static const _runnerShirtCollar = Color(0xFF1A2550);
  static const _runnerShorts = Color(0xFF1A2550);
  static const _runnerShortsTrim = Color(0xFFF7C952);
  static const _runnerCapCrown = Color(0xFF1A2550);
  static const _runnerCapPanel = Color(0xFFFAF3E4);
  static const _runnerCapVisor = Color(0xFFE64B28);
  static const _runnerHair = Color(0xFF0E1633);
  static const _shoeNear = Color(0xFF25C552);
  static const _shoeNearHeel = Color(0xFF056B2E);
  static const _shoeNearAccent = Color(0xFF75F07F);
  static const _shoeFar = Color(0xFF148537);
  static const _shoeSole = Color(0xFFFFFBF2);
  static const _shoeMutedNear = Color(0xFF707B84);
  static const _shoeMutedFar = Color(0xFF4A535C);

  static const light = PacifyPalette(
    posterField: Color(0xFFF7C952),
    posterAccent: Color(0xFFEBB63B),
    groundSlab: Color(0xFF9A2F18),
    groundEdge: Color(0xFF752110),
    groundMark: Color(0xFFF7C952),
    groundPulse: Color(0xFFFFF8E8),
    posterInk: Color(0xFF141222),
    posterMutedInk: Color(0xFF3F2B12),
    posterQuietNumber: Color(0xFF4E3415),
    posterErrorInk: Color(0xFF8A1B0C),
    dock: Color(0xFFFCF6EA),
    dockBorder: Color(0xFFD8C7AE),
    ink: Color(0xFF141222),
    mutedInk: Color(0xFF4F4238),
    subtleInk: Color(0xFF5E4F43),
    green: Color(0xFF097535),
    onGreen: Color(0xFFFFFBF2),
    terracotta: Color(0xFFC43C1E),
    onTerracotta: Color(0xFFFFF9EE),
    quietBg: Color(0xFFEFE6D4),
    quietBorder: Color(0xFF9C8A75),
    disabledBg: Color(0xFFE3D9C7),
    disabledFg: Color(0xFF594D43),
    alertBg: Color(0xFFF6D9CE),
    alertInk: Color(0xFF7E1B0C),
    runnerNear: _runnerNear,
    runnerNearHighlight: _runnerNearHighlight,
    runnerFar: _runnerFar,
    runnerShirt: _runnerShirt,
    runnerShirtShade: _runnerShirtShade,
    runnerShirtBand: _runnerShirtBand,
    runnerShirtCollar: _runnerShirtCollar,
    runnerShorts: _runnerShorts,
    runnerShortsTrim: _runnerShortsTrim,
    runnerCapCrown: _runnerCapCrown,
    runnerCapPanel: _runnerCapPanel,
    runnerCapVisor: _runnerCapVisor,
    runnerHair: _runnerHair,
    shoeNear: _shoeNear,
    shoeNearHeel: _shoeNearHeel,
    shoeNearAccent: _shoeNearAccent,
    shoeFar: _shoeFar,
    shoeSole: _shoeSole,
    shoeMutedNear: _shoeMutedNear,
    shoeMutedFar: _shoeMutedFar,
    shadow: Color(0x4A3B140C),
  );

  static const dark = PacifyPalette(
    posterField: Color(0xFF4A1C14),
    posterAccent: Color(0xFF5E251A),
    groundSlab: Color(0xFF782E1B),
    groundEdge: Color(0xFFF0B542),
    groundMark: Color(0xFFF7C952),
    groundPulse: Color(0xFFFFE599),
    posterInk: Color(0xFFFFF7E8),
    posterMutedInk: Color(0xFFF2C9A8),
    posterQuietNumber: Color(0xFFD4AA8F),
    posterErrorInk: Color(0xFFFFB296),
    dock: Color(0xFF250E0A),
    dockBorder: Color(0xFF59281E),
    ink: Color(0xFFFFF7E8),
    mutedInk: Color(0xFFDBBA9F),
    subtleInk: Color(0xFFC9A48B),
    green: Color(0xFF4CD15D),
    onGreen: Color(0xFF081C0E),
    terracotta: Color(0xFFF47852),
    onTerracotta: Color(0xFF1D0B08),
    quietBg: Color(0xFF3B1914),
    quietBorder: Color(0xFF7D4435),
    disabledBg: Color(0xFF331611),
    disabledFg: Color(0xFFB59480),
    alertBg: Color(0xFF4A1E19),
    alertInk: Color(0xFFFFC2AD),
    runnerNear: _runnerNear,
    runnerNearHighlight: _runnerNearHighlight,
    runnerFar: _runnerFar,
    runnerShirt: _runnerShirt,
    runnerShirtShade: _runnerShirtShade,
    runnerShirtBand: _runnerShirtBand,
    runnerShirtCollar: _runnerShirtCollar,
    runnerShorts: _runnerShorts,
    runnerShortsTrim: _runnerShortsTrim,
    runnerCapCrown: _runnerCapCrown,
    runnerCapPanel: _runnerCapPanel,
    runnerCapVisor: _runnerCapVisor,
    runnerHair: _runnerHair,
    shoeNear: _shoeNear,
    shoeNearHeel: _shoeNearHeel,
    shoeNearAccent: _shoeNearAccent,
    shoeFar: _shoeFar,
    shoeSole: _shoeSole,
    shoeMutedNear: _shoeMutedNear,
    shoeMutedFar: _shoeMutedFar,
    shadow: Color(0x66140604),
  );

  final Color posterField;
  final Color posterAccent;
  final Color groundSlab;
  final Color groundEdge;
  final Color groundMark;
  final Color groundPulse;
  final Color posterInk;
  final Color posterMutedInk;
  final Color posterQuietNumber;
  final Color posterErrorInk;
  final Color dock;
  final Color dockBorder;
  final Color ink;
  final Color mutedInk;
  final Color subtleInk;
  final Color green;
  final Color onGreen;
  final Color terracotta;
  final Color onTerracotta;
  final Color quietBg;
  final Color quietBorder;
  final Color disabledBg;
  final Color disabledFg;
  final Color alertBg;
  final Color alertInk;
  final Color runnerNear;
  final Color runnerNearHighlight;
  final Color runnerFar;
  final Color runnerShirt;
  final Color runnerShirtShade;
  final Color runnerShirtBand;
  final Color runnerShirtCollar;
  final Color runnerShorts;
  final Color runnerShortsTrim;
  final Color runnerCapCrown;
  final Color runnerCapPanel;
  final Color runnerCapVisor;
  final Color runnerHair;
  final Color shoeNear;
  final Color shoeNearHeel;
  final Color shoeNearAccent;
  final Color shoeFar;
  final Color shoeSole;
  final Color shoeMutedNear;
  final Color shoeMutedFar;
  final Color shadow;

  static PacifyPalette of(BuildContext context) =>
      Theme.of(context).extension<PacifyPalette>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  PacifyPalette copyWith() => this;

  @override
  PacifyPalette lerp(PacifyPalette? other, double t) =>
      t < 0.5 ? this : other ?? this;
}

const pacifyFontFamily = 'Anybody';

TextStyle pacifyText(
  double size, {
  double weight = 500,
  double width = 98,
  double height = 1.3,
  double? letterSpacing,
  Color? color,
  bool tabular = false,
}) {
  final w = weight.clamp(100.0, 900.0);
  final wd = width.clamp(50.0, 150.0);
  return TextStyle(
    fontFamily: pacifyFontFamily,
    fontSize: size,
    height: height,
    letterSpacing: letterSpacing,
    color: color,
    fontVariations: [
      FontVariation('wght', w),
      FontVariation('wdth', wd),
    ],
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}

ThemeData pacifyTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final palette = isDark ? PacifyPalette.dark : PacifyPalette.light;
  return ThemeData(
    brightness: brightness,
    fontFamily: pacifyFontFamily,
    scaffoldBackgroundColor: palette.dock,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: palette.green,
      onPrimary: palette.onGreen,
      secondary: palette.terracotta,
      onSecondary: palette.onTerracotta,
      error: palette.terracotta,
      onError: palette.onTerracotta,
      surface: palette.dock,
      onSurface: palette.ink,
      onSurfaceVariant: palette.mutedInk,
      outline: palette.dockBorder,
    ),
    extensions: [palette],
  );
}
