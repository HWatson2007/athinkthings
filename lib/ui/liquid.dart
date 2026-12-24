/// Liquid glass, on Android: surfaces that bend what lies behind them instead of
/// only blurring it. The work is g1455's: it redraws what is under all the glass
/// into one small picture, again only when that changes, and each surface draws
/// its part of it through a shader.
library;

import 'package:g1455/g1455.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets.dart' show touchScreen;

/// Linux keeps the frosted glass: Impeller is off there for the memory it takes.
bool get liquidGlass => touchScreen;

/// Compiles the shaders, so that the first screen already has its glass.
Future<void> prepareLiquidGlass() => GlassHost.precache();

/// Glass tinted [tint], frosted by [blur] so that text on it stays readable over
/// text behind it.
GlassFinish liquidFinish(
  Brightness brightness, {
  required Color tint,
  required double blur,
}) =>
    GlassFinish.regular(appearance: brightness)
        .copyWith(tint: tint, blurSigmaLogical: blur);

/// Records what the glass below shows. It goes above the navigator, so that
/// menus and dialogs find it too.
class LiquidHost extends StatelessWidget {
  const LiquidHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!liquidGlass) return child;
    final p = context.palette;
    // Text fields put their handles and menus into the outermost overlay, which
    // is this one. Inside the host they would have it record on every frame: a
    // handle follows its field by a layer the host cannot read.
    return Overlay.wrap(
      child: GlassHost(
        appearance: Theme.of(context).brightness,
        backdrop: p.canvas,
        richBackdrop: true,
        child: child,
      ),
    );
  }
}
