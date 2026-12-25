/// Design tokens: colours, type sizes and theme. UI code takes all colours from here.
library;

import 'package:material_ui/material_ui.dart';

class Palette {
  const Palette({
    required this.canvas,
    required this.aurora,
    required this.sheet,
    required this.glass,
    required this.glassHover,
    required this.float,
    required this.well,
    required this.hover,
    required this.toggle,
    required this.solid,
    required this.onSolid,
    required this.active,
    required this.onActive,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.shadow,
    required this.danger,
    required this.added,
    required this.addedSoft,
    required this.removed,
    required this.removedSoft,
  });

  /// Base of the backdrop, and the four soft colour fields painted over it.
  final Color canvas;
  final List<Color> aurora;

  /// Translucent fills: large panels, controls and rows, the same under the
  /// pointer, and surfaces that blur whatever is behind them.
  final Color sheet;
  final Color glass;
  final Color glassHover;
  final Color float;

  /// A recessed area inside a surface.
  final Color well;

  /// Tint under the pointer where there is no surface.
  final Color hover;

  /// An unchecked round toggle.
  final Color toggle;

  /// The selected navigation entry.
  final Color solid;
  final Color onSolid;

  /// A checked toggle or chosen day.
  final Color active;
  final Color onActive;

  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color shadow;
  final Color danger;
  final Color added;
  final Color addedSoft;
  final Color removed;
  final Color removedSoft;

  static const light = Palette(
    canvas: Color(0xFFECEEF4),
    aurora: [
      Color(0xFFF7D8C0),
      Color(0xFFB7C9F5),
      Color(0xFFC3E8DE),
      Color(0xFFE4CFEF),
    ],
    sheet: Color(0x73FFFFFF),
    glass: Color(0x99FFFFFF),
    glassHover: Color(0xDBFFFFFF),
    float: Color(0x9EFFFFFF),
    well: Color(0x0D1B2033),
    hover: Color(0x101B2033),
    toggle: Color(0x1A1B2033),
    solid: Color(0xFFFFFFFF),
    onSolid: Color(0xFF15171C),
    active: Color(0xFF3558DF),
    onActive: Color(0xFFFFFFFF),
    ink: Color(0xFF15171C),
    inkSoft: Color(0xFF454B5A),
    inkFaint: Color(0xFF6B7182),
    accent: Color(0xFF3558DF),
    accentSoft: Color(0x2B3558DF),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x2226305A),
    danger: Color(0xFFBC3A27),
    added: Color(0xFF166338),
    addedSoft: Color(0x2617A35A),
    removed: Color(0xFFA53323),
    removedSoft: Color(0x24D0442E),
  );

  static const dark = Palette(
    canvas: Color(0xFF121318),
    aurora: [
      Color(0xFF4B3527),
      Color(0xFF203365),
      Color(0xFF123E38),
      Color(0xFF37254D),
    ],
    sheet: Color(0x0FFFFFFF),
    glass: Color(0x18FFFFFF),
    glassHover: Color(0x2AFFFFFF),
    float: Color(0x9E2A2C36),
    well: Color(0x12FFFFFF),
    hover: Color(0x16FFFFFF),
    toggle: Color(0x2BFFFFFF),
    solid: Color(0xFFF1F2F6),
    onSolid: Color(0xFF16181D),
    active: Color(0xFFF1F2F6),
    onActive: Color(0xFF16181D),
    ink: Color(0xFFF1F2F6),
    inkSoft: Color(0xFFC4C8D3),
    inkFaint: Color(0xFF979DAD),
    accent: Color(0xFF9AB0FF),
    accentSoft: Color(0x3D9AB0FF),
    onAccent: Color(0xFF10121A),
    shadow: Color(0x66000000),
    danger: Color(0xFFFF8C77),
    added: Color(0xFF8EDFAF),
    addedSoft: Color(0x2E4BD68A),
    removed: Color(0xFFFFA89B),
    removedSoft: Color(0x2EFF6B52),
  );
}

extension PaletteContext on BuildContext {
  Palette get palette => Theme.of(this).brightness == Brightness.dark
      ? Palette.dark
      : Palette.light;
}

/// The type scale.
abstract final class FontSize {
  static const caption = 14.0;
  static const label = 15.0;
  static const body = 16.5;
  static const title = 18.0;
  static const heading = 24.0;
  static const weekday = 26.0;
  static const page = 36.0;
  static const numeral = 86.0;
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

/// [mono] for a length of time such as "2h 15m": a space as wide as a figure
/// would pull its two parts apart.
TextStyle monoSpan(double size, {Color? color, FontWeight? weight}) =>
    mono(size, color: color, weight: weight).copyWith(wordSpacing: -size / 4);

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: _sans,
    fontFamilyFallback: _sansFallback,
    // The backdrop shows through.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: p.canvas,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: brightness,
    ).copyWith(primary: p.accent, surface: p.canvas, onSurface: p.ink),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.24),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      textStyle: sans(FontSize.caption, color: p.canvas),
      decoration: ShapeDecoration(
        color: p.ink.withValues(alpha: 0.9),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStatePropertyAll(p.inkFaint.withValues(alpha: 0.35)),
    ),
  );
}
