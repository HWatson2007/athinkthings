/// The bar at the bottom of a phone. The chosen item sits on a solid capsule.
/// On a touch or a change the capsule lifts into a drop of clear glass, slides
/// over, magnifying what it passes, and settles again, as FlClash's and iOS's
/// do. The drop can also be dragged from item to item.
library;

import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:g1455/g1455.dart';
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'liquid.dart';
import 'theme.dart';
import 'widgets.dart' show Hoverable;

/// [badge] is shown beside the label.
typedef DockItem = ({IconData icon, String label, IconData? badge});

/// The colour of a badge. The chosen item is white in both themes, so the mark
/// cannot take the accent colour, which is white in the dark one.
const _badgeColor = Color(0xFFF5871F);

class Dock extends StatefulWidget {
  const Dock({
    super.key,
    required this.items,
    required this.selected,
    required this.onTap,
  });

  final List<DockItem> items;
  final int selected;

  /// An item was touched, the chosen one included, or the drop was let go on
  /// another one. [bounds] is the item's place on the screen.
  final void Function(int index, Rect bounds) onTap;

  @override
  State<Dock> createState() => _DockState();
}

class _DockState extends State<Dock> with TickerProviderStateMixin {
  static const _height = 56.0;
  static const _pad = 4.0;

  /// How far the lifted drop stands out of the capsule on every side.
  static const _grow = 8.0;

  /// How far past the bar the drop can reach, stretched or squashed included.
  static const _reach = 24.0;

  static final _travel = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 400),
    bounce: 0.15,
  );
  static final _raise = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 220),
  );

  // Ends a spring once its motion is too small to see: each frame of its tail
  // would record what is under the glass again.
  static const _tolerance = Tolerance(distance: 0.004, velocity: 0.05);

  /// Where the drop is, in items from the first.
  late final _at = AnimationController.unbounded(
    vsync: this,
    value: widget.selected.toDouble(),
  );

  /// 0 as a capsule, 1 lifted.
  late final _lift = AnimationController.unbounded(vsync: this);

  /// Deforms the drop as it speeds up and brakes.
  late final _stretch = GlassDropStretchDriver(
    vsync: this,
    position: () => _at.value * _cell,
  );

  /// The width of one item.
  double _cell = 0;

  int? _finger;
  double _downAt = 0;
  bool _dragged = false;
  VelocityTracker? _velocity;

  /// Where the drop is going once nothing holds it; it stays lifted until there.
  /// Without liquid glass there is no drop, the capsule just changes place, and
  /// the items take their taps as any button does.
  int? _heading;

  @override
  void initState() {
    super.initState();
    _at.addListener(() {
      if (liquidGlass && _lift.value > 0) _stretch.wake();
      _settle();
    });
    _lift.addListener(_settle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stretch.motion = GlassDropMotion.resolve(context, null);
  }

  @override
  void didUpdateWidget(Dock old) {
    super.didUpdateWidget(old);
    // Chosen elsewhere, as by the Back button.
    if (widget.selected != old.selected &&
        widget.selected != _heading &&
        _finger == null) {
      _go(widget.selected);
    }
  }

  @override
  void dispose() {
    _stretch.dispose();
    _at.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _spring(
    AnimationController controller,
    SpringDescription spring,
    double to, [
    double velocity = 0,
  ]) {
    if (!liquidGlass || MediaQuery.disableAnimationsOf(context)) {
      controller.value = to;
      return;
    }
    controller.animateWith(
      SpringSimulation(
        spring,
        controller.value,
        to,
        velocity,
        tolerance: _tolerance,
        snapToEnd: true,
      ),
    );
  }

  void _go(int index, [double velocity = 0]) {
    _heading = index;
    _spring(_lift, _raise, 1);
    _spring(_at, _travel, index.toDouble(), velocity);
  }

  void _settle() {
    final heading = _heading;
    if (heading == null || _finger != null) return;
    if (_lift.value < 0.95 || (_at.value - heading).abs() > 0.05) return;
    // A touch does not always choose an item, as when what is being typed cannot
    // be saved first: the drop visits it and goes back.
    if (heading != widget.selected) {
      _go(widget.selected);
      return;
    }
    _heading = null;
    _spring(_lift, _raise, 0);
  }

  int _itemAt(double x) =>
      ((x - _pad) / _cell).floor().clamp(0, widget.items.length - 1);

  Rect _boundsOf(int index) {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset(_pad + _cell * index, _pad)) &
        Size(_cell, _height - 2 * _pad);
  }

  void _down(PointerDownEvent event) {
    // Another mouse button is not a touch.
    if (_finger != null || event.buttons != kPrimaryButton) return;
    _finger = event.pointer;
    _downAt = event.localPosition.dx;
    _dragged = false;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
    _go(_itemAt(event.localPosition.dx));
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _finger) return;
    _velocity!.addPosition(event.timeStamp, event.localPosition);
    final x = event.localPosition.dx;
    if (!_dragged && (x - _downAt).abs() < kTouchSlop / 2) return;
    _dragged = true;
    _at.value = ((x - _pad) / _cell - 0.5).clamp(
      0.0,
      widget.items.length - 1.0,
    );
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _finger) return;
    _finger = null;
    // Let go away from the bar, a touch that was not a drag asks for nothing.
    if (!_dragged &&
        !(Offset.zero & context.size!)
            .inflate(kTouchSlop)
            .contains(event.localPosition)) {
      _go(widget.selected);
      return;
    }
    // A flick carries the drop on to the item it was heading for.
    final speed = _dragged
        ? _velocity!.getVelocity().pixelsPerSecond.dx / _cell
        : 0.0;
    final index = _dragged
        ? (_at.value + speed * 0.08).round().clamp(0, widget.items.length - 1)
        : _itemAt(_downAt);
    // A drag that ends where it began asks for nothing either.
    if (!_dragged || index != widget.selected) {
      widget.onTap(index, _boundsOf(index));
    }
    _go(index, speed);
  }

  void _cancel(PointerCancelEvent event) {
    if (event.pointer != _finger) return;
    _finger = null;
    _go(widget.selected);
  }

  double get _lifted => _lift.value.clamp(0.0, 1.0);

  /// How much of the solid capsule is left. It is gone halfway up: seen through
  /// the drop, what remains of it would be a grey patch.
  double get _solid => (1 - 2 * _lifted).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Listener(
      behavior: HitTestBehavior.opaque,
      // The other handlers only follow a finger that this one has taken.
      onPointerDown: liquidGlass ? _down : null,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _cancel,
      child: Glass(
        color: p.float,
        shadow: p.shadow,
        liquid: true,
        height: _height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _cell = (constraints.maxWidth - 2 * _pad) / widget.items.length;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: _capsule()),
                Positioned.fill(child: _row()),
                // Inside the bar's glass, so the drop shows the bar.
                if (liquidGlass)
                  Positioned(
                    left: -_reach,
                    top: -_reach,
                    right: -_reach,
                    bottom: -_reach,
                    child: IgnorePointer(child: _drop()),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The solid mark under the chosen item, gone while the drop is up.
  Widget _capsule() => RepaintBoundary(
    child: AnimatedBuilder(
      animation: Listenable.merge([_at, _lift]),
      builder: (context, _) {
        final solid = context.palette.solid;
        return Stack(
          children: [
            Positioned(
              left: _pad + _cell * _at.value,
              top: _pad,
              width: _cell,
              height: _height - 2 * _pad,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: capsule,
                  color: solid.withValues(alpha: solid.a * _solid),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _row() => RepaintBoundary(
    child: AnimatedBuilder(
      animation: Listenable.merge([_at, _lift]),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(_pad),
        child: Row(
          children: [
            for (var i = 0; i < widget.items.length; i++)
              Expanded(child: _item(context, i)),
          ],
        ),
      ),
    ),
  );

  Widget _item(BuildContext context, int index) {
    final p = context.palette;
    final item = widget.items[index];
    // The item the drop is at, which is the chosen one at rest.
    final here = _at.value.round() == index;
    // On the capsule it takes the capsule's ink, and on glass the plain one.
    final color = here ? Color.lerp(p.ink, p.onSolid, _solid)! : p.inkSoft;
    void choose() => widget.onTap(index, _boundsOf(index));
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected == index,
      label: item.label,
      // Without a drop, the button says this itself.
      onTap: liquidGlass ? choose : null,
      child: Hoverable(
        onTap: choose,
        takesTaps: !liquidGlass,
        builder: (context, hovered) => ExcludeSemantics(
          child: Glass(
            color: hovered && widget.selected != index
                ? p.hover
                : p.hover.withValues(alpha: 0),
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(item.icon, size: 22, color: color),
                      Text(
                        item.label,
                        maxLines: 1,
                        style: sans(
                          12.5,
                          color: color,
                          weight: here ? FontWeight.w600 : FontWeight.w400,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                  if (item.badge case final badge?)
                    Positioned(
                      top: -3,
                      right: -22,
                      child: Glass(
                        shape: const CircleBorder(),
                        color: _badgeColor,
                        width: 20,
                        height: 20,
                        child: Icon(badge, size: 15, color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _drop() => GlassTravel(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_at, _lift, _stretch]),
        builder: (context, _) {
          final lift = _lift.value;
          final resting = Size(_cell, _height - 2 * _pad);
          final size = GlassDropStretch.apply(
            Size(
              lerpDouble(resting.width, resting.width + 2 * _grow, lift)!,
              lerpDouble(resting.height, resting.height + 2 * _grow, lift)!,
            ),
            _stretch.value * _lifted,
          );
          final centre = Offset(
            _reach + _pad + _cell * (_at.value + 0.5),
            _reach + _height / 2,
          );
          return Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: centre,
                  width: size.width,
                  height: size.height,
                ),
                child: GlassSurface(
                  borderRadius: kGlassCapsule,
                  finish: GlassFinish.clear.copyWith(
                    optics: kGlassDropOptics.copyWith(zoom: kGlassTabDropZoom),
                  ),
                  // It comes and goes by bending more or less, not by fading.
                  materialize: _lifted,
                  labelled: false,
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
