/// The panel on the right that shows one item or time record, and the rows of
/// properties in it.
library;

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

class SidePanel extends StatelessWidget {
  const SidePanel({
    super.key,
    required this.floating,
    required this.fullScreen,
    required this.subject,
    required this.caption,
    required this.actions,
    required this.children,
  });

  static const width = 390.0;
  static const margin = 12.0;

  /// Whether the panel lies over the list rather than beside it.
  final bool floating;

  /// Whether the panel is the whole screen, with the list hidden behind it.
  final bool fullScreen;

  /// The id of what is shown.
  final String subject;

  /// Said at the top, before the [actions] and the way to close.
  final String caption;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ui = AppScope.of(context).ui;
    final p = context.palette;
    // Over the list, a blur softens what shows through. Beside it, or with the
    // list hidden, only the smooth backdrop is behind, where a blur shows
    // nothing but still takes GPU memory.
    final overList = floating && !fullScreen;
    return Padding(
      padding: fullScreen
          ? const EdgeInsets.all(8)
          : const EdgeInsets.fromLTRB(0, margin, margin, margin),
      child: Glass(
        shape: squircle(40),
        color: overList ? p.float : p.sheet,
        shadow: overList ? p.shadow : null,
        blur: true,
        blurEnabled: overList,
        width: fullScreen ? null : width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 14, 14, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(FontSize.caption, color: p.inkFaint),
                    ),
                  ),
                  ...actions,
                  IconAction(
                    icon: Icons.close_rounded,
                    tooltip: 'Close (Esc)',
                    size: 40,
                    onTap: () => ui.select(null),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                // Rebuild every field when something else is shown.
                key: ValueKey(subject),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A group of properties.
class PropertyCard extends StatelessWidget {
  const PropertyCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Glass(
    shape: squircle(30),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    child: Column(children: children),
  );
}

/// An icon, a name and a value.
class Property extends StatelessWidget {
  const Property({
    super.key,
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Icon(icon, size: 19, color: p.inkFaint),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: Text(label, style: sans(FontSize.label, color: p.inkSoft)),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class PropertyButton extends StatelessWidget {
  const PropertyButton({
    super.key,
    required this.text,
    required this.onTap,
    this.muted = false,
  });

  final String text;

  /// Null where the value cannot be changed; it is then plain text.
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: sans(FontSize.label, color: muted ? p.inkFaint : p.ink),
    );
    const inset = EdgeInsets.symmetric(horizontal: 14, vertical: 8);
    return Align(
      alignment: Alignment.centerLeft,
      child: onTap == null
          ? Padding(padding: inset, child: label)
          : Hoverable(
              onTap: onTap,
              builder: (context, hovered) => Glass(
                color: hovered ? p.hover : p.well,
                padding: inset,
                child: label,
              ),
            ),
    );
  }
}

/// A recessed field for a time of day.
class TimeField extends StatelessWidget {
  const TimeField({
    super.key,
    required this.value,
    required this.onCommit,
    this.hint,
    this.width = 96,
  });

  final String value;

  /// As [CommitField.onCommit].
  final bool Function(String text) onCommit;
  final String? hint;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Glass(
      color: p.well,
      width: width,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Center(
        child: CommitField(
          value: value,
          hint: hint,
          style: mono(FontSize.body, color: p.ink),
          onCommit: onCommit,
        ),
      ),
    );
  }
}
