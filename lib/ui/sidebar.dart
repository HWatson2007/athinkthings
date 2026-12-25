import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import '../data/store.dart';
import 'app_state.dart';
import 'dock.dart';
import 'format.dart';
import 'glass.dart';
import 'pickers.dart';
import 'sync_view.dart';
import 'theme.dart';
import 'timer.dart';
import 'widgets.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, this.onNavigate, this.floating = false});

  static const width = 264.0;

  /// Called after a place has been chosen, so that a drawer can close.
  final VoidCallback? onNavigate;

  /// Whether the sidebar lies over the screen, as a drawer, instead of beside
  /// it. Over the screen it blurs what is behind, which would otherwise show
  /// through the text.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    void go(VoidCallback navigate) {
      navigate();
      onNavigate?.call();
    }

    final (themeIcon, themeName, nextTheme) = themeChoice(store.theme);
    // Turned wide with the More page open, the schedule is shown.
    final onSchedule = ui.view == MainView.schedule || ui.view == MainView.more;
    final onTime = ui.view == MainView.time;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
      child: Glass(
        shape: squircle(40),
        color: floating ? p.float : p.sheet,
        shadow: floating ? p.shadow : null,
        blur: floating,
        width: width,
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
        child: LayoutBuilder(
          builder: (context, room) {
            // A window near its smallest goes without the name, so that the
            // calendar still shows whole above the timer.
            final tight = room.maxHeight >= 460 && room.maxHeight < 620;
            Widget calendar([double? dayHeight]) => MiniCalendar(
              dayHeight: dayHeight,
              month: ui.month,
              today: store.today,
              selected: onSchedule || onTime ? ui.date : null,
              // Days with something on the page that is shown.
              marked: onTime ? store.recordedDates : store.scheduledDates,
              onSelect: (date) => go(() => ui.showDate(date)),
              onMonth: ui.showMonth,
            );
            final waiting = max(0, store.runningRecords.length - 1);
            Widget timer([int listed = 2]) => TimerCard(
              selected: onTime,
              listed: listed,
              onOpen: (record) => go(
                () => record == null ? ui.showTime() : ui.openRecord(record.id),
              ),
            );
            final top = [
              if (!tight) ...[const _Brand(), const SizedBox(height: 20)],
              _NavItem(
                icon: Icons.today_outlined,
                label: 'Schedule',
                shortcut: 'Ctrl 1',
                selected: onSchedule,
                onTap: () => go(() => ui.showView(MainView.schedule)),
              ),
              const SizedBox(height: 6),
              _NavItem(
                icon: Icons.account_tree_outlined,
                label: 'Directory',
                shortcut: 'Ctrl 2',
                selected: ui.view == MainView.directory,
                onTap: () => go(() => ui.showView(MainView.directory)),
              ),
              SizedBox(height: tight ? 8 : 18),
            ];
            final bottom = [
              _NavItem(
                icon: Icons.delete_outline_rounded,
                label: 'Trash',
                selected: ui.view == MainView.trash,
                onTap: () => go(() => ui.showView(MainView.trash)),
              ),
              const SizedBox(height: 10),
              if (scope.sync != null) ...[
                SyncButton(sync: scope.sync!),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(child: ZoneButton(store: store)),
                  const SizedBox(width: 8),
                  IconAction(
                    icon: themeIcon,
                    tooltip: 'Appearance: $themeName',
                    size: 54,
                    filled: true,
                    onTap: () => store.setTheme(nextTheme),
                  ),
                ],
              ),
            ];

            // Where there is not room for it all, as on a phone held sideways,
            // all of it scrolls, the timer before the calendar.
            if (room.maxHeight < 460) {
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...top,
                    timer(),
                    const SizedBox(height: 12),
                    calendar(),
                    const SizedBox(height: 12),
                    ...bottom,
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...top,
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, space) {
                      final gap = tight ? 8.0 : 12.0;
                      double rest(int listed) =>
                          space.maxHeight -
                          TimerCard.heightFor(waiting, listed: listed) -
                          gap -
                          MiniCalendar.headerHeight;
                      // As many of the waiting records as leave the calendar
                      // whole.
                      var listed = min(2, waiting);
                      while (listed > 0 && rest(listed) < 6 * 22) {
                        listed--;
                      }
                      // The weeks get shorter where the window does, and only
                      // then does the calendar scroll.
                      final week = rest(listed) / 6;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: SingleChildScrollView(
                              child: calendar(week.clamp(22.0, 34.0)),
                            ),
                          ),
                          SizedBox(height: gap),
                          timer(listed),
                        ],
                      );
                    },
                  ),
                ),
                ...bottom,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The bar at the bottom of a phone: the three main views, and More, with the
/// calendar, the trash and the settings. On Android that is a page like the
/// others; a narrow desktop window opens the sidebar as a drawer.
class PhoneBar extends StatelessWidget {
  const PhoneBar({super.key, required this.onMenu});

  final VoidCallback onMenu;

  /// Folders and tasks are made from the Directory item, once it is chosen.
  Future<void> _create(BuildContext context, Offset at) async {
    final ui = AppScope.of(context).ui;
    final choice = await showGlassMenu(context, at, [
      (
        value: 'task',
        icon: Icons.add_task_rounded,
        label: 'New task',
        danger: false,
      ),
      (
        value: 'folder',
        icon: Icons.create_new_folder_outlined,
        label: 'New folder',
        danger: false,
      ),
    ], above: true);
    switch (choice) {
      case 'task':
        ui.startAdding(ItemKind.task);
      case 'folder':
        ui.startAdding(ItemKind.folder);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppScope.of(context).ui;
    final directory = ui.view == MainView.directory;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Dock(
        items: [
          (icon: Icons.today_outlined, label: 'Schedule', badge: null),
          (
            icon: Icons.account_tree_outlined,
            label: 'Directory',
            // Touching it again makes something new.
            badge: directory ? Icons.add_rounded : null,
          ),
          (icon: Icons.timer_outlined, label: 'Time', badge: null),
          (
            icon: Icons.menu_rounded,
            // With a drawer the trash has no page it is part of.
            label: ui.view == MainView.trash && !touchScreen ? 'Trash' : 'More',
            badge: null,
          ),
        ],
        selected: switch (ui.view) {
          MainView.schedule => 0,
          MainView.directory => 1,
          MainView.time => 2,
          MainView.trash || MainView.more => 3,
        },
        onTap: (index, bounds) {
          switch (index) {
            case 0:
              ui.showView(MainView.schedule);
            case 1 when directory:
              _create(context, bounds.topCenter - Offset(bounds.width / 2, 8));
            case 1:
              ui.showView(MainView.directory);
            case 2:
              // Also from another day back to today.
              ui.showTime();
            default:
              touchScreen ? ui.showView(MainView.more) : onMenu();
          }
        },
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

  /// Fading in is quick, so that the pointer is answered at once; fading out
  /// takes its time, or it would hardly be seen.
  static const _fadeIn = Duration(milliseconds: 180);
  static const _fadeOut = Duration(milliseconds: 420);
  static const _curve = Curves.easeOut;

  /// The words go over to their other colour in the middle of the capsule's
  /// fade: going all the way with it, they would be grey on grey for long.
  static const _words = Interval(0.35, 0.65);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Hoverable(
      onTap: onTap,
      builder: (context, hovered) {
        final fade = selected || hovered ? _fadeIn : _fadeOut;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: selected ? 1 : 0),
          duration: fade,
          curve: _curve,
          builder: (context, chosen, _) {
            final turned = _words.transform(chosen);
            final foreground = Color.lerp(p.ink, p.onSolid, turned)!;
            return Glass(
              color: selected
                  ? p.solid
                  : hovered
                  ? p.hover
                  : p.hover.withValues(alpha: 0),
              duration: fade,
              curve: _curve,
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
                        // One or the other, nothing in between: a weight
                        // not used before costs a font lookup of tens of
                        // milliseconds, here in nearly every frame.
                        weight: turned < 0.5
                            ? FontWeight.w400
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (shortcut != null)
                    AnimatedOpacity(
                      opacity: hovered && !selected ? 1 : 0,
                      duration: hovered ? _fadeIn : _fadeOut,
                      curve: _curve,
                      child: Text(
                        shortcut!,
                        style: mono(13, color: p.inkFaint),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// The icon and name of a theme setting, and the one that follows it.
(IconData, String, ThemeSetting) themeChoice(
  ThemeSetting theme,
) => switch (theme) {
  ThemeSetting.system => (
    Icons.brightness_auto_outlined,
    'system',
    ThemeSetting.light,
  ),
  ThemeSetting.light => (Icons.light_mode_outlined, 'light', ThemeSetting.dark),
  ThemeSetting.dark => (Icons.dark_mode_outlined, 'dark', ThemeSetting.system),
};

/// The time zone in use, which it also changes.
class ZoneButton extends StatelessWidget {
  const ZoneButton({super.key, required this.store});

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
