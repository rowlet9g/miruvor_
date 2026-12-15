import 'package:flutter/material.dart';

const paper = Color(0xfffaf9f3);
const ink = Color(0xff2d2929);
const muted = Color(0xff706961);
const burgundy = Color(0xff80344b);
const linen = Color(0xffe8e5dc);
const rule = Color(0xffdedad0);
const caption = TextStyle(color: muted, fontSize: 14, height: 1.5);
const subheading = TextStyle(
    color: ink, fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -.5);
const titleFont = TextStyle(
    fontFamily: 'Galmuri11',
    fontWeight: FontWeight.w700,
    color: ink,
    fontSize: 24);

class PixelBorder extends RoundedRectangleBorder {
  const PixelBorder({super.side});

  @override
  PixelBorder copyWith(
          {BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      PixelBorder(side: side ?? this.side);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final w = rect.width, h = rect.height;
    const d = 4.0;
    return (Path()
          ..moveTo(d, 0)
          ..lineTo(w - d, 0)
          ..lineTo(w - d, d)
          ..lineTo(w, d)
          ..lineTo(w, h - d)
          ..lineTo(w - d, h - d)
          ..lineTo(w - d, h)
          ..lineTo(d, h)
          ..lineTo(d, h - d)
          ..lineTo(0, h - d)
          ..lineTo(0, d)
          ..lineTo(d, d)
          ..close())
        .shift(rect.topLeft);
  }
}

ThemeData buildMiruvorTheme() {
  final colors = ColorScheme.fromSeed(seedColor: burgundy, surface: paper)
      .copyWith(
          primary: burgundy,
          onSurface: ink,
          onSurfaceVariant: muted,
          secondaryContainer: linen);
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: paper,
    appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: paper,
        foregroundColor: ink,
        titleTextStyle: titleFont),
    navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: paper,
        indicatorColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: const PixelBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            textStyle: const TextStyle(
                fontFamily: 'Roboto',
                fontSize: 15,
                fontWeight: FontWeight.bold))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            backgroundColor: linen,
            side: BorderSide.none,
            shape: const PixelBorder(),
            minimumSize: const Size(48, 48),
            textStyle: const TextStyle(
                fontFamily: 'Roboto',
                fontSize: 15,
                fontWeight: FontWeight.bold))),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: paper, shape: RoundedRectangleBorder()),
    dialogTheme: const DialogThemeData(
        backgroundColor: paper, shape: RoundedRectangleBorder()),
    dividerTheme: const DividerThemeData(color: rule, thickness: 1, space: 1),
    cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: paper,
        shape: RoundedRectangleBorder(side: BorderSide(color: rule))),
    inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.zero),
        filled: true,
        fillColor: Color(0xfffffefa)),
  );
}
