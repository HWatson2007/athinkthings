/// The third page of an Android phone: what the sidebar holds besides the
/// views the bar already has.
library;

import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'pickers.dart';
import 'sidebar.dart';
import 'sync_view.dart';
import 'theme.dart';
import 'widgets.dart';

class MoreView extends StatelessWidget {
  const MoreView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final (themeIcon, themeName, nextTheme) = themeChoice(store.theme);
    final deleted = store.deletedItems.length + store.deletedRecords.length;

    return PhonePage(
      title: 'More',
      subtitle: 'aThinkThings',
      children: [
        Glass(
          shape: squircle(32),
          color: p.sheet,
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
          child: MiniCalendar(
            large: true,
            month: ui.month,
            today: store.today,
            selected: ui.date,
            marked: store.scheduledDates,
            onSelect: ui.showDate,
            onMonth: ui.showMonth,
          ),
        ),
        const SizedBox(height: 10),
        _Entry(
          icon: Icons.delete_outline_rounded,
          title: 'Trash',
          detail: deleted == 0 ? 'Empty' : plural(deleted, 'item'),
          onTap: () => ui.showView(MainView.trash),
        ),
        const SizedBox(height: 8),
        if (scope.sync != null) ...[
          SyncButton(sync: scope.sync!),
          const SizedBox(height: 8),
        ],
        ZoneButton(store: store),
        const SizedBox(height: 8),
        _Entry(
          icon: themeIcon,
          title: 'Appearance',
          detail: '${themeName[0].toUpperCase()}${themeName.substring(1)}',
          onTap: () => store.setTheme(nextTheme),
        ),
      ],
    );
  }
}

/// A capsule with a name and what it stands at, as the sync and zone ones.
class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: Hoverable(
        onTap: onTap,
        builder: (context, hovered) => Glass(
          color: hovered ? p.glassHover : p.glass,
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(icon, size: 21, color: p.inkSoft),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: sans(
                        FontSize.label,
                        color: p.ink,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(detail, style: sans(13, color: p.inkFaint)),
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
