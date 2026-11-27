/// Design tokens: colours, fonts and theme. UI code takes all colours from here.
library;

import 'package:material_ui/material_ui.dart';

class Palette {
  const Palette({
    required this.canvas,
    required this.rail,
    required this.raised,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.hover,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.danger,
    required this.added,
    required this.addedSoft,
    required this.removed,
    required this.removedSoft,
  });

  final Color canvas;
  final Color rail;
  final Color raised;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color line;
  final Color hover;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color danger;
  final Color added;
  final Color addedSoft;
  final Color removed;
  final Color removedSoft;

  static const light = Palette(
    canvas: Color(0xFFFFFFFF),
    rail: Color(0xFFF5F6F8),
    raised: Color(0xFFFFFFFF),
    ink: Color(0xFF16181D),
    inkSoft: Color(0xFF5B6170),
    inkFaint: Color(0xFF8D93A1),
    line: Color(0xFFE7E9EE),
    hover: Color(0x0B16181D),
    accent: Color(0xFF3451D1),
    accentSoft: Color(0xFFEBEFFD),
    onAccent: Color(0xFFFFFFFF),
    danger: Color(0xFFC03E2B),
    added: Color(0xFF1D7443),
    addedSoft: Color(0xFFE6F5EC),
    removed: Color(0xFFB03A28),
    removedSoft: Color(0xFFFCEBE8),
  );

  static const dark = Palette(
    canvas: Color(0xFF141519),
    rail: Color(0xFF0F1013),
    raised: Color(0xFF1D1F25),
    ink: Color(0xFFE9EAEE),
    inkSoft: Color(0xFFA3A9B7),
    inkFaint: Color(0xFF70768A),
    line: Color(0xFF262830),
    hover: Color(0x12FFFFFF),
    accent: Color(0xFF8AA0FF),
    accentSoft: Color(0xFF212844),
    onAccent: Color(0xFF10121A),
    danger: Color(0xFFF2755F),
    added: Color(0xFF7FD3A0),
    addedSoft: Color(0xFF16291F),
    removed: Color(0xFFF29A8B),
    removedSoft: Color(0xFF331D1B),
  );
}

extension PaletteContext on BuildContext {
  Palette get palette => Theme.of(this).brightness == Brightness.dark
      ? Palette.dark
      : Palette.light;
}

const _sans = 'Ubuntu Sans';
const _sansFallback = [
  'Noto Sans CJK SC',
  'Source Han Sans SC',
  'WenQuanYi Micro Hei',
  'sans-serif',
];
const _mono = 'Ubuntu Sans Mono';
const _monoFallback = [
  'Noto Sans CJK SC',
  'DejaVu Sans Mono',
  'Liberation Mono',
  'monospace',
];

/// The body text style.
TextStyle sans(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height,
  double? spacing,
}) => TextStyle(
  fontFamily: _sans,
  fontFamilyFallback: _sansFallback,
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height,
  letterSpacing: spacing,
);

/// Monospace, for times and timestamps that need to line up.
TextStyle mono(double size, {Color? color, FontWeight? weight}) => TextStyle(
  fontFamily: _mono,
  fontFamilyFallback: _monoFallback,
  fontSize: size,
  color: color,
  fontWeight: weight,
  fontFeatures: const [FontFeature.tabularFigures()],
);

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: _sans,
    fontFamilyFallback: _sansFallback,
    scaffoldBackgroundColor: p.canvas,
    canvasColor: p.canvas,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: brightness,
    ).copyWith(primary: p.accent, surface: p.canvas, onSurface: p.ink),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.22),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      textStyle: sans(12, color: p.canvas),
      decoration: BoxDecoration(
        color: p.ink.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(6),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x40000000),
      textStyle: sans(13.5, color: p.ink),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: p.line),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStatePropertyAll(p.inkFaint.withValues(alpha: 0.35)),
    ),
  );
}
