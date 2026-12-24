/// Mini calendar and the date, folder and time zone dialogs.
library;

import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../data/store.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

class MiniCalendar extends StatelessWidget {
  const MiniCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.onSelect,
    required this.onMonth,
    this.marked = const {},
    this.large = false,
  });

  /// Any day of the month on display.
  final CivilDate month;
  final CivilDate today;
  final CivilDate? selected;
  final Set<CivilDate> marked;
  final ValueChanged<CivilDate> onSelect;
  final ValueChanged<CivilDate> onMonth;

  /// Taller days and larger figures, for a finger on a page of its own.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final first = CivilDate(month.year, month.month, 1);
    // Weeks start on Monday.
    final start = first.addDays(1 - first.weekday);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${monthName(month)} ${month.year}',
                style: sans(
                  FontSize.body,
                  color: p.ink,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            IconAction(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Previous month',
              size: large ? 44 : 32,
              onTap: () => onMonth(first.addMonths(-1)),
            ),
            IconAction(
              icon: Icons.chevron_right_rounded,
              tooltip: 'Next month',
              size: large ? 44 : 32,
              onTap: () => onMonth(first.addMonths(1)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final name in weekdayShort)
              Expanded(
                child: Center(
                  child: Text(name, style: sans(13, color: p.inkFaint)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        for (var week = 0; week < 6; week++)
          Row(
            children: [
              for (var day = 0; day < 7; day++)
                Expanded(child: _day(context, start.addDays(week * 7 + day))),
            ],
          ),
      ],
    );
  }

  Widget _day(BuildContext context, CivilDate date) {
    final p = context.palette;
    final inMonth = date.month == month.month;
    final isSelected = date == selected;
    final isToday = date == today;
    final color = isSelected
        ? p.onActive
        : isToday
        ? p.accent
        : inMonth
        ? p.ink
        : p.inkFaint.withValues(alpha: 0.6);

    return Hoverable(
      onTap: () => onSelect(date),
      focusShape: const CircleBorder(),
      builder: (context, hovered) => SizedBox(
        height: large ? 44 : 34,
        child: Center(
          child: Container(
            width: large ? 40 : 33,
            height: large ? 40 : 33,
            decoration: BoxDecoration(
              color: isSelected
                  ? p.active
                  : hovered
                  ? p.hover
                  : null,
              shape: BoxShape.circle,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '${date.day}',
                  style: sans(
                    large ? 16 : 14,
                    color: color,
                    weight: isToday ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                if (marked.contains(date))
                  Positioned(
                    bottom: large ? 5 : 3,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? p.onActive : p.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Returns the chosen date, or null if cancelled.
Future<CivilDate?> pickDate(
  BuildContext context, {
  required CivilDate today,
  CivilDate? selected,
}) {
  var month = selected ?? today;
  return showGlassDialog<CivilDate>(
    context,
    width: 330,
    child: StatefulBuilder(
      builder: (context, setState) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiniCalendar(
              month: month,
              today: today,
              selected: selected,
              onSelect: (date) => Navigator.pop(context, date),
              onMonth: (next) => setState(() => month = next),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppButton(
                  label: 'Today',
                  onTap: () => Navigator.pop(context, today),
                ),
                const SizedBox(width: 10),
                AppButton(
                  label: 'Tomorrow',
                  onTap: () => Navigator.pop(context, today.addDays(1)),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Chooses a target folder. null means cancelled; a null `folderId` means the root.
Future<({String? folderId})?> pickFolder(
  BuildContext context,
  Store store, {
  required String movingId,
}) {
  final current = store.item(movingId)?.parentId;
  final options = <({String? id, String title, int depth})>[
    (id: null, title: 'Root', depth: 0),
  ];
  void walk(String? parent, int depth) {
    for (final item in store.children(parent)) {
      // An item cannot be moved into itself.
      if (!item.isFolder || item.id == movingId) continue;
      options.add((id: item.id, title: item.title, depth: depth));
      walk(item.id, depth + 1);
    }
  }

  walk(null, 1);

  return showGlassDialog<({String? folderId})>(
    context,
    width: 400,
    child: Builder(
      builder: (context) {
        final p = context.palette;
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(14),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: Text(
                  'Move to',
                  style: sans(
                    FontSize.title,
                    color: p.ink,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              for (final option in options)
                Hoverable(
                  onTap: () => Navigator.pop(context, (folderId: option.id)),
                  builder: (context, hovered) => Glass(
                    color: hovered
                        ? p.glassHover
                        : p.glassHover.withValues(alpha: 0),
                    height: 48,
                    padding: EdgeInsets.only(
                      left: 16.0 + option.depth * 22,
                      right: 16,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          option.id == null
                              ? Icons.home_outlined
                              : Icons.folder_outlined,
                          size: 20,
                          color: p.inkSoft,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            option.title,
                            overflow: TextOverflow.ellipsis,
                            style: sans(FontSize.body, color: p.ink),
                          ),
                        ),
                        if (option.id == current)
                          Icon(Icons.check_rounded, size: 19, color: p.accent),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> pickZone(BuildContext context, Store store) =>
    showGlassDialog<void>(
      context,
      width: 520,
      child: _ZonePicker(store: store),
    );

class _ZonePicker extends StatefulWidget {
  const _ZonePicker({required this.store});

  final Store store;

  @override
  State<_ZonePicker> createState() => _ZonePickerState();
}

class _ZonePickerState extends State<_ZonePicker> {
  String _query = '';

  List<String> get _matches {
    final names = widget.store.zones.names;
    if (_query.trim().isEmpty) {
      // Without a query the common zones come first.
      return [
        ...commonZones.where(names.contains),
        ...names.where((n) => !commonZones.contains(n)),
      ];
    }
    return names.where((n) => zoneMatches(n, _query)).toList();
  }

  void _choose(String? name) {
    if (widget.store.setZoneSetting(name)) Navigator.pop(context);
  }

  Widget _row(String? setting, String name) {
    final p = context.palette;
    final zone = widget.store.zones.find(name);
    final selected = widget.store.zoneSetting == setting;
    final now = widget.store.now;
    final wall = zone?.toWall(now);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Hoverable(
        onTap: () => _choose(setting),
        builder: (context, hovered) => Glass(
          color: selected
              ? p.accentSoft
              : hovered
              ? p.glassHover
              : p.glassHover.withValues(alpha: 0),
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      setting == null ? 'Follow system' : zoneLabel(name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(
                        FontSize.body,
                        color: p.ink,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(name, style: sans(13, color: p.inkFaint)),
                  ],
                ),
              ),
              if (zone != null && wall != null) ...[
                Text(
                  clock(wall.hour * 60 + wall.minute),
                  style: mono(FontSize.body, color: p.ink),
                ),
                const SizedBox(width: 14),
                Text(
                  offsetLabel(zone.offsetAt(now)),
                  style: mono(13.5, color: p.inkSoft),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final matches = _matches;
    return SizedBox(
      height: 560,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Glass(
              color: p.glassHover,
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 22, color: p.inkFaint),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      onTapOutside: dropFocus,
                      autofocus: true,
                      style: sans(FontSize.body, color: p.ink),
                      decoration: bareInput(
                        context,
                        hint: 'Search time zones, e.g. Tokyo',
                      ),
                      onChanged: (value) => setState(() => _query = value),
                      onSubmitted: (_) {
                        if (matches.isNotEmpty) _choose(matches.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_query.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: _row(null, widget.store.systemZoneName),
            ),
          Expanded(
            child: matches.isEmpty
                ? Center(
                    child: Text(
                      'No matching time zone',
                      style: sans(FontSize.label, color: p.inkFaint),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    itemExtent: 64,
                    itemCount: matches.length,
                    itemBuilder: (context, i) => _row(matches[i], matches[i]),
                  ),
          ),
        ],
      ),
    );
  }
}
