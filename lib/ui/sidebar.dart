import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import 'app_state.dart';
import 'format.dart';
import 'pickers.dart';
import 'theme.dart';
import 'widgets.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key});

  static const width = 236.0;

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

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: p.rail,
        border: Border(right: BorderSide(color: p.line)),
      ),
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
          const SizedBox(height: 2),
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: p.line),
          ),
          Row(
            children: [
              Expanded(child: _ZoneButton(store: store)),
              const SizedBox(width: 4),
              IconAction(
                icon: themeIcon,
                tooltip: themeLabel,
                size: 30,
                onTap: () => store.setTheme(nextTheme),
              ),
            ],
          ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(Icons.check_rounded, size: 16, color: p.onAccent),
          ),
          const SizedBox(width: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'a',
                  style: sans(16, color: p.inkSoft),
                ),
                TextSpan(
                  text: 'ThinkThings',
                  style: sans(16, color: p.ink, weight: FontWeight.w700),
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
    return Hoverable(
      onTap: onTap,
      builder: (context, hovered) => Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: selected
              ? p.accentSoft
              : hovered
              ? p.hover
              : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: selected ? p.accent : p.inkSoft),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: sans(
                  13.5,
                  color: selected ? p.accent : p.ink,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (shortcut != null && hovered)
              Text(shortcut!, style: mono(11, color: p.inkFaint)),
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
        builder: (context, hovered) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: hovered ? p.hover : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.public_rounded, size: 17, color: p.inkSoft),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      zoneCity(zone.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(12.5, color: p.ink),
                    ),
                    Text(
                      offsetLabel(zone.offsetAt(store.now)),
                      style: mono(11, color: p.inkFaint),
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
