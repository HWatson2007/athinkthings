/// Small widgets shared by the views.
library;

import 'dart:math';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerCancelEvent,
        PointerMoveEvent,
        PointerUpEvent,
        kTouchSlop;
import 'package:flutter/services.dart';
import 'package:g1455/g1455.dart' show kGlassModalLift;
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'glass.dart';
import 'liquid.dart';
import 'theme.dart';
import 'timer.dart' show FloatingTimer;

/// Narrower than a phone held upright; the screens then use one column and
/// less margin.
bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Room a scrolling page leaves at its end for what floats over the bottom of a
/// phone screen, the bar and the timer above it, and for the system's own bar
/// below them.
double barClearance(BuildContext context) => isCompact(context)
    ? 84 + FloatingTimer.space + MediaQuery.paddingOf(context).bottom
    : 0;

/// Whether the screen is touched rather than pointed at. There, nothing may
/// need a hover, a right click or a drag that a scroll would also start.
bool get touchScreen => defaultTargetPlatform == TargetPlatform.android;

/// Touching anywhere but the field lets go of it, and so closes the keyboard.
/// Flutter does this by itself on a desktop, not on a phone, where a field
/// would otherwise keep the keyboard until the page is left. It waits for the
/// finger to lift, and does nothing if it moved: scrolling the page, or the
/// note in the details, must not close the keyboard.
void dropFocus(PointerDownEvent down) {
  final router = GestureBinding.instance.pointerRouter;
  void watch(PointerEvent event) {
    if (event is PointerMoveEvent) {
      if ((event.position - down.position).distance <= kTouchSlop) return;
    } else if (event is PointerUpEvent) {
      FocusManager.instance.primaryFocus?.unfocus();
    } else if (event is! PointerCancelEvent) {
      return;
    }
    router.removeRoute(down.pointer, watch);
  }

  router.addRoute(down.pointer, watch);
}

/// On Android, hiding the keyboard (with Back, say) leaves the field focused,
/// its cursor blinking, until something else is touched — and on a full page
/// what can be touched is mostly tasks, which open. So the field is let go along
/// with the keyboard.
class LetGoWithKeyboard extends StatefulWidget {
  const LetGoWithKeyboard({super.key, required this.child});

  final Widget child;

  @override
  State<LetGoWithKeyboard> createState() => _LetGoWithKeyboardState();
}

class _LetGoWithKeyboardState extends State<LetGoWithKeyboard>
    with WidgetsBindingObserver {
  /// Whether the keyboard was up the last time the screen changed.
  bool _up = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    final up = View.of(context).viewInsets.bottom > 0;
    final hidden = _up && !up;
    _up = up;
    // A keyboard that goes because the app does is back with it.
    if (!hidden || !touchScreen || windowInactive()) return;
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorStateOfType<EditableTextState>() != null) {
      focus!.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Common hover and click handling.
class Hoverable extends StatefulWidget {
  const Hoverable({
    super.key,
    required this.builder,
    this.onTap,
    this.onSecondaryTapUp,
    this.focusShape = capsule,
    this.takesTaps = true,
  });

  final Widget Function(BuildContext context, bool hovered) builder;
  final VoidCallback? onTap;

  /// A right click, or a long press on a touch screen.
  final GestureTapUpCallback? onSecondaryTapUp;

  /// Outline of the ring shown to keyboard users.
  final OutlinedBorder focusShape;

  /// False where something around the widget takes the taps, as the bar does
  /// for its drop: [onTap] then answers only the keyboard.
  final bool takesTaps;

  @override
  State<Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<Hoverable> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final clickable = widget.onTap != null;
    return FocusableActionDetector(
      enabled: clickable,
      mouseCursor: clickable ? SystemMouseCursors.click : MouseCursor.defer,
      onShowHoverHighlight: (value) => setState(() => _hovered = value),
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap?.call(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.takesTaps ? widget.onTap : null,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onLongPressStart: widget.onSecondaryTapUp == null
            ? null
            : (details) => widget.onSecondaryTapUp!(
                TapUpDetails(
                  kind: PointerDeviceKind.touch,
                  globalPosition: details.globalPosition,
                  localPosition: details.localPosition,
                ),
              ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: widget.focusShape.copyWith(
              side: _focused
                  ? BorderSide(color: context.palette.accent, width: 2)
                  : BorderSide.none,
            ),
          ),
          child: widget.builder(context, _hovered || _focused),
        ),
      ),
    );
  }
}

/// A round icon button.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 36,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  /// Whether the circle shows when the pointer is elsewhere.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Hoverable(
          onTap: onTap,
          focusShape: const CircleBorder(),
          builder: (context, hovered) => Glass(
            shape: const CircleBorder(),
            width: size,
            height: size,
            color: filled
                ? (hovered ? p.glassHover : p.glass)
                : (hovered ? p.hover : p.hover.withValues(alpha: 0)),
            child: Icon(
              icon,
              size: size * 0.56,
              color: hovered ? p.ink : p.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

enum ButtonTone { glass, plain, solid, primary, danger }

/// A capsule button.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = ButtonTone.glass,
    this.height = 42,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final ButtonTone tone;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Hoverable(
      onTap: onTap,
      builder: (context, hovered) {
        final none = p.hover.withValues(alpha: 0);
        final (background, foreground) = switch (tone) {
          ButtonTone.primary => (
            hovered ? p.accent.withValues(alpha: 0.86) : p.accent,
            p.onAccent,
          ),
          ButtonTone.glass => (hovered ? p.glassHover : p.glass, p.ink),
          ButtonTone.solid => (p.solid, p.onSolid),
          ButtonTone.plain => (hovered ? p.hover : none, p.inkSoft),
          ButtonTone.danger => (hovered ? p.removedSoft : none, p.danger),
        };
        return Glass(
          color: background,
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: sans(
                  FontSize.label,
                  color: foreground,
                  weight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A task as a capsule, as on the schedule and in the trash.
class TaskCapsule extends StatelessWidget {
  const TaskCapsule({
    super.key,
    required this.title,
    required this.struck,
    required this.meta,
    required this.leading,
    required this.selected,
    required this.onTap,
    this.trailing,
    this.onMenu,
  });

  final String title;
  final bool struck;

  /// Shown in one line under the title.
  final List<String> meta;

  /// What stands before the title, as the dot that checks the task off.
  final Widget leading;
  final Widget? trailing;
  final bool selected;
  final VoidCallback onTap;

  /// A right click, or a long press on a touch screen.
  final GestureTapUpCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final compact = isCompact(context);
    return Hoverable(
      onTap: onTap,
      onSecondaryTapUp: onMenu,
      builder: (context, hovered) => Glass(
        shape: compact ? squircle(33) : capsule,
        color: selected
            ? Color.alphaBlend(p.accentSoft, p.glass)
            : hovered
            ? p.glassHover
            : p.glass,
        constraints: const BoxConstraints(minHeight: 66),
        padding: compact
            ? const EdgeInsets.fromLTRB(10, 9, 18, 9)
            : const EdgeInsets.fromLTRB(13, 9, 24, 9),
        child: Row(
          children: [
            leading,
            SizedBox(width: compact ? 10 : 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StruckText(
                    title,
                    maxLines: 2,
                    struck: struck,
                    lineColor: p.inkFaint,
                    style: sans(
                      FontSize.title,
                      color: struck ? p.inkFaint : p.ink,
                      weight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Text(
                      meta.join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(FontSize.caption, color: p.inkFaint),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ],
        ),
      ),
    );
  }
}

/// A round toggle that checks a task off.
class CheckDot extends StatelessWidget {
  const CheckDot({
    super.key,
    required this.done,
    required this.onTap,
    this.size = 28,
  });

  final bool done;

  /// Null where the dot only shows whether the task is done.
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget dot(bool hovered) => Padding(
      padding: const EdgeInsets.all(3),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? p.active : p.toggle,
        ),
        child: done || hovered
            ? Icon(
                Icons.check_rounded,
                size: size * 0.64,
                color: done ? p.onActive : p.inkFaint,
              )
            : null,
      ),
    );

    if (onTap == null) {
      return Semantics(checked: done, child: dot(false));
    }
    return Semantics(
      checked: done,
      label: done ? 'Mark as not done' : 'Mark as done',
      child: Hoverable(
        onTap: onTap,
        focusShape: const CircleBorder(),
        builder: (context, hovered) => dot(hovered),
      ),
    );
  }
}

/// Text that can be struck through with one unbroken line. The decoration of
/// [Text] is drawn per run of glyphs, and runs in different fonts (Latin and
/// Chinese, as on a phone without the app's own font) put it at different
/// heights, so the line breaks up.
class StruckText extends StatelessWidget {
  const StruckText(
    this.text, {
    super.key,
    required this.style,
    this.struck = false,
    this.maxLines,
    this.lineColor,
  });

  final String text;
  final TextStyle style;
  final bool struck;
  final int? maxLines;

  /// Colour of the line; the colour of the text when null.
  final Color? lineColor;

  @override
  Widget build(BuildContext context) {
    final child = Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (!struck) return child;
    final effective = DefaultTextStyle.of(context).style.merge(style);
    return CustomPaint(
      foregroundPainter: _StrikePainter(
        text: text,
        style: effective,
        maxLines: maxLines,
        scaler: MediaQuery.textScalerOf(context),
        direction: Directionality.of(context),
        color: lineColor ?? effective.color ?? const Color(0xFF000000),
      ),
      child: child,
    );
  }
}

class _StrikePainter extends CustomPainter {
  _StrikePainter({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.scaler,
    required this.direction,
    required this.color,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextScaler scaler;
  final TextDirection direction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // The same layout as the text under it, to find where each line is.
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: maxLines,
      ellipsis: '\u2026',
      textDirection: direction,
      textScaler: scaler,
    )..layout(maxWidth: size.width);
    final fontSize = scaler.scale(style.fontSize ?? 14);
    final paint = Paint()
      ..color = color
      ..strokeWidth = max(1.2, fontSize / 13)
      ..strokeCap = StrokeCap.round;
    for (final line in painter.computeLineMetrics()) {
      final y = line.baseline - fontSize * 0.32;
      canvas.drawLine(
        Offset(line.left, y),
        Offset(line.left + line.width, y),
        paint,
      );
    }
    painter.dispose();
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.text != text ||
      old.style != style ||
      old.maxLines != maxLines ||
      old.scaler != scaler ||
      old.direction != direction ||
      old.color != color;
}

/// A small heading above a group.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
    child: Text(
      text,
      style: sans(
        FontSize.label,
        color: context.palette.inkSoft,
        weight: FontWeight.w600,
      ),
    ),
  );
}

/// Input decoration without border or fill.
InputDecoration bareInput(BuildContext context, {String? hint, double? size}) =>
    InputDecoration.collapsed(
      hintText: hint,
      hintStyle: sans(size ?? FontSize.body, color: context.palette.inkFaint),
    );

/// Whether the whole window has lost focus. On desktop, fields briefly lose focus then and get it
/// back later; single-line fields must not commit at that point, or half-typed text is recorded.
bool windowInactive() {
  final state = WidgetsBinding.instance.lifecycleState;
  return state != null && state != AppLifecycleState.resumed;
}

/// A single-line field that commits on Enter or blur; Esc reverts.
class CommitField extends StatefulWidget {
  const CommitField({
    super.key,
    required this.value,
    required this.onCommit,
    required this.style,
    this.hint,
    this.autofocus = false,
    this.onDone,
    this.maxLines = 1,
  });

  final String value;

  /// Returning false means the write failed and the input is kept.
  final bool Function(String text) onCommit;
  final TextStyle style;
  final String? hint;
  final bool autofocus;

  /// Called after focus is lost.
  final VoidCallback? onDone;
  final int? maxLines;

  @override
  State<CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<CommitField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  Drafts? _drafts;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    if (widget.autofocus) {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.value.length,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts?.remove(_commit);
    _drafts = AppScope.of(context).ui.drafts..add(_commit);
  }

  @override
  void didUpdateWidget(CommitField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _controller.text = widget.value;
  }

  bool _commit() {
    final text = _controller.text;
    if (text == widget.value) return true;
    if (!widget.onCommit(text)) return false;
    // The value may be unchanged (invalid or equivalent input); show it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_focus.hasFocus) _controller.text = widget.value;
    });
    return true;
  }

  void _focusChanged() {
    if (_focus.hasFocus || windowInactive()) return;
    _commit();
    widget.onDone?.call();
  }

  void _revert() {
    _controller.text = widget.value;
    _focus.unfocus();
  }

  @override
  void dispose() {
    _drafts?.remove(_commit);
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _revert},
    child: TextField(
      onTapOutside: dropFocus,
      controller: _controller,
      focusNode: _focus,
      style: widget.style,
      maxLines: widget.maxLines,
      textInputAction: TextInputAction.done,
      decoration: bareInput(
        context,
        hint: widget.hint,
        size: widget.style.fontSize,
      ),
      onSubmitted: (_) => _focus.unfocus(),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
  });

  final IconData icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Glass(
              shape: const CircleBorder(),
              width: 88,
              height: 88,
              child: Icon(icon, size: 38, color: p.inkFaint),
            ),
            const SizedBox(height: 18),
            Text(title, style: sans(FontSize.title, color: p.inkSoft)),
            const SizedBox(height: 6),
            Text(hint, style: sans(FontSize.label, color: p.inkFaint)),
          ],
        ),
      ),
    );
  }
}

/// A sheet of frosted glass over the dimmed app.
Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required double width,
  required Widget child,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Dismiss',
  barrierColor: const Color(0x240B0D14),
  transitionDuration: const Duration(milliseconds: 180),
  // Scaling only: a fade would put the dialog in a layer of its own, and the
  // blur would vanish while it animates.
  transitionBuilder: (context, animation, _, child) => ScaleTransition(
    scale: CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    ).drive(Tween(begin: 0.95, end: 1)),
    child: child,
  ),
  pageBuilder: (context, _, _) {
    final screen = MediaQuery.of(context);
    final margin = isCompact(context) ? 16.0 : 28.0;
    return SafeArea(
      // The keyboard must not cover the fields of the dialog.
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 100),
        padding: EdgeInsets.only(bottom: screen.viewInsets.bottom),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(margin),
            // Within the screen, in width and height; what does not fit scrolls.
            child: LayoutBuilder(
              builder: (context, room) => Glass(
                shape: squircle(40),
                color: context.palette.float,
                shadow: context.palette.shadow,
                liquid: true,
                lift: kGlassModalLift,
                width: min(width, room.maxWidth),
                constraints: BoxConstraints(maxHeight: room.maxHeight),
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  },
);

typedef MenuEntry = ({String value, IconData icon, String label, bool danger});

/// A context menu at [at] (global coordinates), or ending there with [above].
/// Returns the chosen value.
Future<String?> showGlassMenu(
  BuildContext context,
  Offset at,
  List<MenuEntry> entries, {
  bool above = false,
  bool centred = false,
}) => showGeneralDialog<String>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Dismiss',
  barrierColor: Colors.transparent,
  transitionDuration: Duration.zero,
  pageBuilder: (context, _, _) {
    final p = context.palette;
    final list = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in entries)
          Hoverable(
            onTap: () => Navigator.pop(context, entry.value),
            builder: (context, hovered) {
              final color = entry.danger ? p.danger : p.ink;
              return Glass(
                color: hovered
                    ? p.glassHover
                    : p.glassHover.withValues(alpha: 0),
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(entry.icon, size: 19, color: color),
                    const SizedBox(width: 12),
                    Text(
                      entry.label,
                      style: sans(FontSize.label, color: color),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
    return CustomSingleChildLayout(
      delegate: _MenuLayout(at, above: above, centred: centred),
      child: Glass(
        shape: squircle(30),
        color: p.float,
        shadow: p.shadow,
        liquid: true,
        lift: kGlassModalLift,
        width: centred ? null : 250,
        padding: const EdgeInsets.all(8),
        child: Material(
          type: MaterialType.transparency,
          // In the middle of the screen, unequal room at the two ends of the
          // entries would show, so it is only as wide as they are.
          child: centred ? IntrinsicWidth(child: list) : list,
        ),
      ),
    );
  },
);

/// Puts a menu at the anchor, moved as needed to stay inside the window.
class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout(this.anchor, {this.above = false, this.centred = false});

  final Offset anchor;
  final bool above;

  /// Whether it is in the middle of the width, wherever the anchor is.
  final bool centred;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    centred
        ? (size.width - childSize.width) / 2
        : max(8, min(anchor.dx, size.width - childSize.width - 8)),
    max(
      8,
      min(
        above ? anchor.dy - childSize.height : anchor.dy,
        size.height - childSize.height - 8,
      ),
    ),
  );

  @override
  bool shouldRelayout(_MenuLayout old) =>
      old.anchor != anchor || old.above != above || old.centred != centred;
}

/// A short-lived message at the bottom, optionally with Undo.
void showToast(BuildContext context, String message, {VoidCallback? onUndo}) {
  final p = context.palette;
  final messenger = ScaffoldMessenger.of(context);
  final compact = isCompact(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      // On a phone it rises above the bar that floats at the bottom.
      width: compact ? null : min(420, MediaQuery.sizeOf(context).width - 24),
      margin: compact
          ? EdgeInsets.fromLTRB(
              12,
              0,
              12,
              72 + FloatingTimer.space + MediaQuery.paddingOf(context).bottom,
            )
          : null,
      persist: false,
      duration: const Duration(seconds: 5),
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      clipBehavior: Clip.none,
      content: Glass(
        color: p.float,
        shadow: p.shadow,
        liquid: true,
        lift: 1,
        height: 56,
        padding: const EdgeInsets.only(left: 22, right: 7),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sans(FontSize.label, color: p.ink),
              ),
            ),
            if (onUndo != null)
              AppButton(
                label: 'Undo',
                tone: ButtonTone.primary,
                onTap: () {
                  messenger.hideCurrentSnackBar();
                  onUndo();
                },
              ),
          ],
        ),
      ),
    ),
  );
}

/// A page of a phone: it scrolls as a whole, so that the title goes out of the
/// way and the content gets the whole screen. A small title takes its place at
/// the top.
class PhonePage extends StatefulWidget {
  const PhonePage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.frostedTop = false,
    this.action,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  /// Whether what scrolls past the top is blurred, under the small title and
  /// under the system's bar. Such a page is laid out under that bar. Only where
  /// there is liquid glass.
  final bool frostedTop;

  /// A button that stays at the top: beside the large title, and then to the
  /// right of the small one.
  final Widget? action;

  @override
  State<PhonePage> createState() => _PhonePageState();
}

class _PhonePageState extends State<PhonePage> {
  final _scroll = ScrollController();

  /// At either end of the small title.
  static const _smallPadding = 20.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // The system's bar at the top, where the page reaches under it.
    final top = MediaQuery.paddingOf(context).top;
    final frosted = widget.frostedTop && liquidGlass;
    final action = widget.action;
    double offset() => _scroll.hasClients ? _scroll.offset : 0.0;
    // How much of the small title there is yet.
    double small() => ((offset() - 50) / 40).clamp(0.0, 1.0);
    final smallStyle = sans(
      FontSize.label,
      color: p.ink,
      weight: FontWeight.w600,
    );
    // How wide the small title's glass is, for the button to rest against it.
    // The two are centred as one, so the title stands [aside] by the button's
    // width and the space between them.
    var smallWidth = 0.0;
    final aside = action == null
        ? 0.0
        : (GlassIconButton.size + GlassIconButton.extent) / 2;
    if (action != null) {
      final painter = TextPainter(
        text: TextSpan(
          text: widget.title,
          style: DefaultTextStyle.of(context).style.merge(smallStyle),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      smallWidth = painter.width + 2 * _smallPadding;
      painter.dispose();
    }
    return Stack(
      children: [
        ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(10, top, 10, 12 + barClearance(context)),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                22,
                action == null ? 10 : GlassIconButton.extent + 4,
                14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: sans(30, color: p.ink, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(FontSize.label, color: p.inkSoft),
                  ),
                ],
              ),
            ),
            ...widget.children,
          ],
        ),
        // The small title appears as the big one scrolls away; the blur, where
        // there is one, as soon as anything moves under the top.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, _) {
                final shown = small();
                final frost = frosted ? (offset() / 32).clamp(0.0, 1.0) : 0.0;
                if (shown == 0 && frost == 0) return const SizedBox.shrink();
                final title = Padding(
                  padding: EdgeInsets.only(top: top + 6, right: aside),
                  child: Center(
                    child: Opacity(
                      opacity: shown,
                      child: Glass(
                        color: p.float,
                        liquid: true,
                        height: GlassIconButton.size,
                        padding: const EdgeInsets.symmetric(
                          horizontal: _smallPadding,
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: Text(widget.title, style: smallStyle),
                        ),
                      ),
                    ),
                  ),
                );
                return frosted
                    ? LiquidTop(strength: frost, child: title)
                    : title;
              },
            ),
          ),
        ),
        if (action != null)
          AnimatedBuilder(
            animation: _scroll,
            child: action,
            builder: (context, child) => Positioned(
              // Level with the large title, it goes up with it as far as the
              // small one's place.
              top: top + max(2.0, 16 - offset()),
              left: 0,
              right: 0,
              child: Row(
                children: [
                  const Spacer(),
                  SizedBox(width: max(0, smallWidth - aside)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Align(
                        // At the edge of the screen until the small title
                        // comes, then drawn in beside it.
                        alignment: Alignment(1 - 2 * small(), 0),
                        child: child,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A round button of glass that lies over a page.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// The width of the glass, and of what can be touched around it.
  static const size = 40.0;
  static const extent = size + 8;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Hoverable(
          onTap: onTap,
          focusShape: const CircleBorder(),
          builder: (context, hovered) => SizedBox.square(
            dimension: extent,
            child: Center(
              child: Glass(
                shape: const CircleBorder(),
                color: p.float,
                shadow: p.shadow,
                liquid: true,
                lift: 1,
                width: size,
                height: size,
                child: Icon(icon, size: 22, color: p.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
