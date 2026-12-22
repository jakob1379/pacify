import 'package:flutter/material.dart';

ThemeData pacifyTheme(Brightness brightness) {
  final palette =
      brightness == Brightness.dark ? PacifyPalette.dark : PacifyPalette.light;
  return ThemeData(
    brightness: brightness,
    fontFamily: 'Gabarito',
    scaffoldBackgroundColor: palette.ground,
    colorScheme: ColorScheme.fromSeed(
      seedColor: palette.pressed,
      brightness: brightness,
    ).copyWith(
      primary: palette.go,
      onPrimary: palette.onGo,
      surface: palette.ground,
      onSurface: palette.ink,
      onSurfaceVariant: palette.softInk,
      error: palette.alert,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
    ),
  );
}

class PacifyPalette {
  const PacifyPalette._({
    required this.ground,
    required this.print,
    required this.pressed,
    required this.lifted,
    required this.rest,
    required this.field,
    required this.fieldSole,
    required this.fieldPrint,
    required this.ink,
    required this.softInk,
    required this.go,
    required this.onGo,
    required this.alert,
  });

  static const light = PacifyPalette._(
    ground: Color(0xFFF0FCEE),
    print: Color(0xFFD0EFCF),
    pressed: Color(0xFF25A545),
    lifted: Color(0xFF6FE07A),
    rest: Color(0xFF9CDDA2),
    field: Color(0xFF6FE07A),
    fieldSole: Color(0xFF056B2E),
    fieldPrint: Color(0xFF53C863),
    ink: Color(0xFF042615),
    softInk: Color(0xFF2B5A3E),
    go: Color(0xFF056B2E),
    onGo: Color(0xFFF0FCEE),
    alert: Color(0xFFD24A14),
  );

  static const dark = PacifyPalette._(
    ground: Color(0xFF0B3D24),
    print: Color(0xFF125232),
    pressed: Color(0xFF26994D),
    lifted: Color(0xFF1C7A40),
    rest: Color(0xFF1A6638),
    field: Color(0xFF176238),
    fieldSole: Color(0xFF6FE07A),
    fieldPrint: Color(0xFF114C2C),
    ink: Color(0xFFEDFFE8),
    softInk: Color(0xFFB4DDBB),
    go: Color(0xFF75F07F),
    onGo: Color(0xFF042615),
    alert: lace,
  );

  static PacifyPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  static const lace = Color(0xFFFF7A45);
  static const onLace = Color(0xFF042615);

  final Color ground;
  final Color print;
  final Color pressed;
  final Color lifted;
  final Color rest;
  final Color field;
  final Color fieldSole;
  final Color fieldPrint;
  final Color ink;
  final Color softInk;
  final Color go;
  final Color onGo;

  /// The lace colour, dark enough to carry a small glyph on [ground].
  final Color alert;
}

TextStyle gabarito(
  double size, {
  double weight = 400,
  double height = 1.35,
  Color? color,
}) =>
    TextStyle(
      fontFamily: 'Gabarito',
      fontSize: size,
      fontWeight: FontWeight.values[(weight / 100).round() - 1],
      fontVariations: [FontVariation('wght', weight)],
      fontFeatures: const [FontFeature.tabularFigures()],
      height: height,
      letterSpacing: size >= 40 ? -size * 0.02 : 0,
      color: color,
    );
