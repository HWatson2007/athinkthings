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

/// Blurs what passes under the top of a page: whole down to near the bottom of
/// [child], then letting go, so that it ends without a line. [strength], from 0
/// to 1, is how much of it there is yet.
class LiquidTop extends StatelessWidget {
  const LiquidTop({super.key, required this.strength, required this.child});

  final double strength;
  final Widget child;

  /// How far under [child] it reaches, and over how much of its end it goes.
  static const _below = 12.0;
  static const _letGo = 30.0;

  @override
  Widget build(BuildContext context) {
    final canvas = context.palette.canvas;
    Color tint(double alpha) => canvas.withValues(alpha: alpha * strength);
    // Lifted over the page's glass together with [child], so that glass
    // scrolling under them is blurred too.
    return GlassAbove(
      child: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => GlassSurface(
                borderRadius: BorderRadius.zero,
                materialize: strength,
                labelled: false,
                fade: GlassFade.vertical(
                  from: constraints.maxHeight - _letGo,
                  extent: _letGo,
                ),
                finish: const GlassFinish(
                  // The blur of the capsules; the library grades by name.
                  name: 'thinLight',
                  blurSigmaLogical: 6,
                  tint: Color(0x00000000),
                  rim: Color(0x00000000),
                  optics: GlassOptics.none,
                ),
                // A child of the glass, or it would be blurred with the rest.
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [tint(0.7), tint(0.45), tint(0)],
                      stops: const [0, 0.55, 1],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: _below),
            child: child,
          ),
        ],
      ),
    );
  }
}
