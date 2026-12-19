import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'pickers.dart';
import 'sync_view.dart';
import 'theme.dart';
import 'widgets.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key});

  static const width = 264.0;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;

    final (themeIcon, themeLabel, nextTheme) = switch (store.theme) {
      ThemeSetting.system => (
        Icons.brightness_auto_outlined,
        'Appearance: system',
        ThemeSetting.light,
      ),
      ThemeSetting.light => (
        Icons.light_mode_outlined,
        'Appearance: light',
        ThemeSetting.dark,
      ),
      ThemeSetting.dark => (
        Icons.dark_mode_outlined,
        'Appearance: dark',
        ThemeSetting.system,
      ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
      child: Glass(
        shape: squircle(40),
        color: p.sheet,
        width: width,
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Brand(),
            const SizedBox(height: 20),
            _NavItem(
              icon: Icons.today_outlined,
              label: 'Schedule',
              shortcut: 'Ctrl 1',
              selected: ui.view == MainView.schedule,
              onTap: () => ui.showView(MainView.schedule),
            ),
            const SizedBox(height: 6),
            _NavItem(
              icon: Icons.account_tree_outlined,
              label: 'Directory',
              shortcut: 'Ctrl 2',
              selected: ui.view == MainView.directory,
              onTap: () => ui.showView(MainView.directory),
            ),
            const SizedBox(height: 18),
            // The calendar scrolls when the window is short.
            Expanded(
              child: SingleChildScrollView(
                child: MiniCalendar(
                  month: ui.month,
                  today: store.today,
                  selected: ui.view == MainView.schedule ? ui.date : null,
                  marked: store.scheduledDates,
                  onSelect: ui.showDate,
                  onMonth: ui.showMonth,
                ),
              ),
            ),
            _NavItem(
              icon: Icons.delete_outline_rounded,
              label: 'Trash',
              selected: ui.view == MainView.trash,
              onTap: () => ui.showView(MainView.trash),
            ),
            const SizedBox(height: 10),
            if (scope.sync != null) ...[
              SyncButton(sync: scope.sync!),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(child: _ZoneButton(store: store)),
                const SizedBox(width: 8),
                IconAction(
                  icon: themeIcon,
                  tooltip: themeLabel,
                  size: 54,
                  filled: true,
                  onTap: () => store.setTheme(nextTheme),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Glass(
            shape: const CircleBorder(),
            color: p.accent,
            width: 30,
            height: 30,
            child: Icon(Icons.check_rounded, size: 20, color: p.onAccent),
          ),
          const SizedBox(width: 12),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'a',
                  style: sans(20, color: p.inkSoft),
                ),
                TextSpan(
                  text: 'ThinkThings',
                  style: sans(20, color: p.ink, weight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.shortcut,
  });

  final IconData icon;
  final String label;
  final String? shortcut;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final foreground = selected ? p.onSolid : p.ink;
    return Hoverable(
      onTap: onTap,
      builder: (context, hovered) => Glass(
        color: selected
            ? p.solid
            : hovered
            ? p.hover
            : p.hover.withValues(alpha: 0),
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          children: [
            Icon(icon, size: 21, color: foreground),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: sans(
                  FontSize.body,
                  color: foreground,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (shortcut != null && hovered && !selected)
              Text(shortcut!, style: mono(13, color: p.inkFaint)),
          ],
        ),
      ),
    );
  }
}

class _ZoneButton extends StatelessWidget {
  const _ZoneButton({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final zone = store.zone;
    return Tooltip(
      message:
          'Time zone: ${zone.name}'
          '${store.zoneSetting == null ? ' (following system)' : ' (set manually)'}',
      child: Hoverable(
        onTap: () => pickZone(context, store),
        builder: (context, hovered) => Glass(
          color: hovered ? p.glassHover : p.glass,
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(Icons.public_rounded, size: 21, color: p.inkSoft),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      zoneCity(zone.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(
                        FontSize.label,
                        color: p.ink,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      offsetLabel(zone.offsetAt(store.now)),
                      style: mono(13, color: p.inkFaint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
