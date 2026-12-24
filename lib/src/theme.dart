import 'package:flutter/material.dart';

/// Los colores de la app. Todos los textos pasan de 7 a 1 de contraste con su fondo, para que se lean con poca vista.
abstract final class Palette {
  static const paper = Color(0xFFF7F6FB);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFD5D8E6);

  /// El fondo de los dibujos.
  static const navy = Color(0xFF12151F);
  static const ink = Color(0xFF151A2D);
  static const softInk = Color(0xFF444C66);

  /// Los botones: el morado de la marca, oscurecido para que se lea.
  static const action = Color(0xFF4632B8);
  static const actionPaper = Color(0xFFE9E5FB);

  /// La marca. La menta señala lo que hay que tocar en los dibujos.
  static const mint = Color(0xFF7FF3DF);
  static const sky = Color(0xFFA3C4F5);
  static const lavender = Color(0xFFC79BF2);

  static const carePaper = Color(0xFFFFEFCB);

  static const brand = LinearGradient(colors: [mint, sky, lavender], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

/// Los tamaños, que dependen de lo alto que sea el móvil. La letra es grande a propósito, y además crece con el ajuste del móvil.
/// Los botones miden de alto lo que mejor aciertan las personas mayores: 14 mm el principal y 11 mm el otro.
///
/// Se usa la letra del móvil, y no una propia: las que se hacen para leer mejor suelen llevar el cero tachado, y aquí hay que
/// comparar números con los de la tele.
class Sizes {
  const Sizes._({required this.title, required this.body, required this.main, required this.second, required this.gap});

  /// Los que tocan en una pantalla de [height] puntos de alto.
  factory Sizes.forHeight(double height) => switch (height) {
    < 700 => const Sizes._(title: 27, body: 21, main: 76, second: 60, gap: 10),
    < 840 => const Sizes._(title: 30, body: 23, main: 88, second: 68, gap: 14),
    _ => const Sizes._(title: 33, body: 25, main: 92, second: 72, gap: 16),
  };

  final double title;
  final double body;
  final double main;
  final double second;
  final double gap;

  TextStyle get titleStyle => TextStyle(fontSize: title, height: 1.16, letterSpacing: 0, fontWeight: FontWeight.w700, color: Palette.ink);
  TextStyle get bodyStyle => TextStyle(fontSize: body, height: 1.32, letterSpacing: 0, color: Palette.ink);
  TextStyle get buttonStyle => TextStyle(fontFamily: 'Roboto', fontSize: body + 1, height: 1.15, fontWeight: FontWeight.w700);
}

/// La letra más pequeña de la app.
const smallStyle = TextStyle(fontSize: 18, height: 1.3, letterSpacing: 0, color: Palette.softInk);

/// El tema de toda la app.
ThemeData appTheme() => ThemeData(
  colorScheme: const ColorScheme.light(
    primary: Palette.action,
    onPrimary: Colors.white,
    secondary: Palette.action,
    onSecondary: Colors.white,
    surface: Palette.paper,
    onSurface: Palette.ink,
    onSurfaceVariant: Palette.softInk,
    outline: Palette.softInk,
    outlineVariant: Palette.line,
    error: Palette.ink,
  ),
  scaffoldBackgroundColor: Palette.paper,
  fontFamily: 'Roboto',
  textTheme: const TextTheme(bodyMedium: TextStyle(fontSize: 22, height: 1.32, letterSpacing: 0, color: Palette.ink)),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Palette.paper,
    showDragHandle: true,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  ),
);
