/// Small widgets shared by the views.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'theme.dart';

/// Common hover and click handling.
class Hoverable extends StatefulWidget {
  const Hoverable({
    super.key,
    required this.builder,
    this.onTap,
    this.onSecondaryTapUp,
  });

  final Widget Function(BuildContext context, bool hovered) builder;
  final VoidCallback? onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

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
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: _focused
                ? Border.all(color: context.palette.accent, width: 1.5)
                : null,
          ),
          child: widget.builder(context, _hovered || _focused),
        ),
      ),
    );
  }
}

class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 28,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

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
          builder: (context, hovered) => Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: hovered ? p.hover : null,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              icon,
              size: size * 0.62,
              color: hovered ? p.ink : p.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

enum ButtonTone { plain, outline, primary, danger }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = ButtonTone.outline,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final ButtonTone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Hoverable(
      onTap: onTap,
      builder: (context, hovered) {
        final (background, foreground, border) = switch (tone) {
          ButtonTone.primary => (
            hovered ? p.accent.withValues(alpha: 0.88) : p.accent,
            p.onAccent,
            null,
          ),
          ButtonTone.outline => (
            hovered ? p.hover : Colors.transparent,
            p.ink,
            p.line,
          ),
          ButtonTone.plain => (
            hovered ? p.hover : Colors.transparent,
            p.inkSoft,
            null,
          ),
          ButtonTone.danger => (
            hovered ? p.removedSoft : Colors.transparent,
            p.danger,
            null,
          ),
        };
        return Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
            border: border == null ? null : Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: sans(13, color: foreground, weight: FontWeight.w500),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A round checkbox.
class CheckDot extends StatelessWidget {
  const CheckDot({
    super.key,
    required this.done,
    required this.onTap,
    this.size = 18,
  });

  final bool done;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      checked: done,
      label: done ? 'Mark as not done' : 'Mark as done',
      child: Hoverable(
        onTap: onTap,
        builder: (context, hovered) => Padding(
          padding: const EdgeInsets.all(3),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? p.accent : Colors.transparent,
              border: Border.all(
                width: 1.5,
                color: done || hovered ? p.accent : p.inkFaint,
              ),
            ),
            child: done || hovered
                ? Icon(
                    Icons.check_rounded,
                    size: size * 0.68,
                    color: done ? p.onAccent : p.accent.withValues(alpha: 0.5),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Input decoration without border or fill.
InputDecoration bareInput(BuildContext context, {String? hint, double? size}) =>
    InputDecoration.collapsed(
      hintText: hint,
      hintStyle: sans(size ?? 14, color: context.palette.inkFaint),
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
            Icon(icon, size: 34, color: p.inkFaint.withValues(alpha: 0.7)),
            const SizedBox(height: 14),
            Text(title, style: sans(15, color: p.inkSoft)),
            const SizedBox(height: 6),
            Text(hint, style: sans(12.5, color: p.inkFaint)),
          ],
        ),
      ),
    );
  }
}

/// The app's dialog style.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required double width,
  required Widget child,
}) => showDialog<T>(
  context: context,
  barrierColor: const Color(0x52000000),
  builder: (context) {
    final p = context.palette;
    return Dialog(
      backgroundColor: p.raised,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.line),
      ),
      child: SizedBox(width: width, child: child),
    );
  },
);

/// A short-lived message at the bottom, optionally with Undo.
void showToast(BuildContext context, String message, {VoidCallback? onUndo}) {
  final p = context.palette;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 360,
      persist: false,
      duration: const Duration(seconds: 5),
      backgroundColor: p.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      content: Text(
        message,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: sans(13, color: p.canvas),
      ),
      action: onUndo == null
          ? null
          : SnackBarAction(
              label: 'Undo',
              textColor: p.canvas,
              onPressed: onUndo,
            ),
    ),
  );
}
