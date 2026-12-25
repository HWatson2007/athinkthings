import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A column whose rows glide to their new places when their order changes, as
/// when a task sinks for being checked off. Each row needs a key, by which it
/// is followed. Rows that are added or taken away move the others at once.
class GlidingColumn extends StatefulWidget {
  const GlidingColumn({super.key, required this.children});

  final List<Widget> children;

  @override
  State<GlidingColumn> createState() => _GlidingColumnState();
}

class _GlidingColumnState extends State<GlidingColumn>
    with SingleTickerProviderStateMixin {
  late final _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Column(glide: _glide, children: widget.children);
}

class _Column extends Column {
  const _Column({required this.glide, required super.children})
    : super(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
      );

  final AnimationController glide;

  @override
  RenderFlex createRenderObject(BuildContext context) =>
      _RenderGlidingColumn(glide, textDirection: Directionality.of(context));
}

class _RenderGlidingColumn extends RenderFlex {
  _RenderGlidingColumn(this._glide, {super.textDirection})
    : super(
        direction: Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
      );

  final AnimationController _glide;

  /// Rows wait a moment, so that the dot is seen to be checked, then ease over.
  static const _curve = Interval(0.25, 1, curve: Curves.easeInOutCubic);

  /// Where each row belongs, in the order of the last layout.
  Map<RenderBox, double> _places = {};

  /// How far from its place each row was when the glide began.
  Map<RenderBox, double> _from = {};

  /// The rows that moved the most places. They pass beneath the others.
  Set<RenderBox> _passing = {};

  bool _starting = false;

  FlexParentData _data(RenderBox row) => row.parentData! as FlexParentData;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _glide.addListener(_tick);
  }

  @override
  void detach() {
    _glide.removeListener(_tick);
    super.detach();
  }

  void _tick() {
    // Starting a glide calls this during layout, which places the rows itself.
    if (_starting) return;
    _place();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  /// Moves the rows to where they are shown, so that they are also hit there.
  void _place() {
    final left = 1 - _curve.transform(_glide.value);
    for (final MapEntry(key: row, value: place) in _places.entries) {
      if (row.parent != this) continue;
      final data = _data(row);
      data.offset = Offset(data.offset.dx, place + (_from[row] ?? 0) * left);
    }
  }

  @override
  void performLayout() {
    // Where the rows are shown now, which is between places during a glide.
    final shown = {
      for (final row in _places.keys)
        if (row.parent == this) row: _data(row).offset.dy,
    };
    super.performLayout();
    final places = {
      for (var row = firstChild; row != null; row = childAfter(row))
        row: _data(row).offset.dy,
    };
    final before = [..._places.keys.where(places.containsKey)];
    final after = [...places.keys.where(_places.containsKey)];
    _places = places;
    if (!listEquals(before, after)) _begin(before, after, shown);
    _place();
  }

  void _begin(
    List<RenderBox> before,
    List<RenderBox> after,
    Map<RenderBox, double> shown,
  ) {
    final was = {for (var i = 0; i < before.length; i++) before[i]: i};
    final moved = {
      for (var i = 0; i < after.length; i++) after[i]: i - was[after[i]]!,
    };
    final farthest = moved.values.map((by) => by.abs()).reduce(math.max);
    // Of two that trade places, the one going down passes beneath.
    final way = moved.containsValue(farthest) ? farthest : -farthest;
    _passing = {
      for (final MapEntry(key: row, value: by) in moved.entries)
        if (by == way) row,
    };
    _from = {
      for (final MapEntry(key: row, value: dy) in shown.entries)
        if (_places[row] case final place?) row: dy - place,
    };
    _starting = true;
    _glide.forward(from: 0);
    _starting = false;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_glide.isAnimating) return super.paint(context, offset);
    // The passing rows are painted first and fade on the way, so that their
    // text does not run into that of the rows crossing them.
    final way = _curve.transform(_glide.value);
    final alpha = 255 - (200 * math.sin(math.pi * way)).round();
    for (final row in _passing) {
      if (row.parent != this) continue;
      context.pushOpacity(
        offset + _data(row).offset,
        alpha,
        (context, at) => context.paintChild(row, at),
      );
    }
    for (var row = firstChild; row != null; row = childAfter(row)) {
      if (!_passing.contains(row)) {
        context.paintChild(row, offset + _data(row).offset);
      }
    }
  }
}
