import 'package:flutter/material.dart';

/// Charte B4 « Bandes ».
abstract final class Palette {
  static const lilas = Color(0xFFE8D9F7);
  static const lavande = Color(0xFFBDA7E3);
  static const sauge = Color(0xFF8FAF8A);
  static const foret = Color(0xFF3F5C4A);
  static const creme = Color(0xFFF4F0E8);
  static const encre = Color(0xFF24382C);
  static const blanc = Color(0xFFFFFDF9);
  static const contour = Color(0xFF7C8A7C);
  static const voile = Color(0xE024382C);
}

/// Titres et chiffres.
TextStyle display(double size, {double tracking = -.02, double height = 1.1}) =>
    TextStyle(
      fontFamily: 'Bricolage Grotesque',
      fontSize: size,
      fontWeight: FontWeight.w800,
      fontVariations: const [FontVariation('wght', 800)],
      letterSpacing: size * tracking,
      height: height,
    );

/// Texte courant.
TextStyle body(double size, {int weight = 400}) => TextStyle(
  fontFamily: 'Figtree',
  fontSize: size,
  fontWeight: FontWeight.values[weight ~/ 100 - 1],
  fontVariations: [FontVariation('wght', weight.toDouble())],
  letterSpacing: 0,
  height: 1.35,
);

ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: Palette.encre,
    onPrimary: Palette.creme,
    secondary: Palette.foret,
    onSecondary: Palette.creme,
    surface: Palette.creme,
    onSurface: Palette.encre,
    outline: Palette.contour,
    error: Palette.encre,
    onError: Palette.creme,
  );
  OutlineInputBorder border(double width, [Color color = Palette.contour]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  final buttonText = body(16, weight: 700);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.creme,
    fontFamily: 'Figtree',
    textTheme: TextTheme(
      bodyLarge: body(16),
      bodyMedium: body(14),
      bodySmall: body(13),
    ).apply(bodyColor: Palette.encre, displayColor: Palette.encre),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.blanc,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      enabledBorder: border(1),
      focusedBorder: border(2, Palette.encre),
      errorBorder: border(2, Palette.encre),
      focusedErrorBorder: border(2, Palette.encre),
      errorStyle: body(13, weight: 700),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: const StadiumBorder(),
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: const StadiumBorder(),
        side: const BorderSide(color: Palette.encre, width: 1.5),
        foregroundColor: Palette.encre,
        textStyle: buttonText,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.creme,
      modalBarrierColor: Palette.voile,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.encre,
      contentTextStyle: body(14).copyWith(color: Palette.creme),
      actionTextColor: Palette.creme,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
