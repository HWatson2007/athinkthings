/// The building blocks of the glass look: the backdrop, translucent surfaces
/// without outlines, and the two shapes they come in.
library;

import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const capsule = StadiumBorder();

/// Corners of continuous curvature, for areas too tall to be capsules.
RoundedSuperellipseBorder squircle(double radius) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius));

/// Soft colour fields behind everything. Without something behind it,
/// translucency just looks like flat grey.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: CustomPaint(painter: _Aurora(p.aurora))),
          child,
        ],
      ),
    );
  }
}

class _Aurora extends CustomPainter {
  _Aurora(this.colors);

  final List<Color> colors;

  /// Centre (as a fraction of the window) and radius (of its longer side).
  static const _fields = [
    (Offset(0.02, 0.04), 0.55),
    (Offset(0.94, 0.16), 0.58),
    (Offset(0.24, 1.02), 0.52),
    (Offset(0.74, 0.92), 0.44),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _fields.length; i++) {
      final (at, scale) = _fields[i];
      final area = Rect.fromCircle(
        center: Offset(size.width * at.dx, size.height * at.dy),
        radius: size.longestSide * scale,
      );
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [colors[i], colors[i].withValues(alpha: 0)],
        ).createShader(area);
      canvas.drawRect(Offset.zero & size, paint);
    }
  }

  @override
  bool shouldRepaint(_Aurora old) => old.colors != colors;
}

/// A translucent surface.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    this.shape = capsule,
    this.color,
    this.shadow,
    this.blur = false,
    this.blurEnabled = true,
    this.width,
    this.height,
    this.constraints,
    this.padding,
    this.child,
  });

  final ShapeBorder shape;
  final Color? color;

  /// Colour of a soft shadow cast outside the surface; null for none.
  final Color? shadow;

  /// Blurs what is behind. This must not change while the widget is alive: it
  /// changes the tree, which would reset the state of everything below.
  final bool blur;

  /// Switches the blur of a [blur] surface off while there is nothing behind it
  /// worth blurring. Unlike [blur], this may change at any time.
  final bool blurEnabled;

  final double? width;
  final double? height;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    Widget surface = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: width,
      height: height,
      constraints: constraints,
      padding: padding,
      decoration: ShapeDecoration(
        shape: shape,
        color: color ?? context.palette.glass,
      ),
      child: child,
    );
    if (blur) {
      surface = ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: BackdropFilter(
          enabled: blurEnabled,
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: surface,
        ),
      );
    }
    // The shadow layer is always there so that switching it on (for focus, say)
    // does not rebuild the child.
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          if (shadow case final color?)
            BoxShadow(
              color: color,
              // No offset: it would leave a hard rim that looks like an edge.
              blurRadius: 28,
              blurStyle: BlurStyle.outer,
            ),
        ],
      ),
      child: surface,
    );
  }
}
