/// Mini calendar and the date, folder and time zone dialogs.
library;

import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../data/store.dart';
import 'format.dart';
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
  });

  /// Any day of the month on display.
  final CivilDate month;
  final CivilDate today;
  final CivilDate? selected;
  final Set<CivilDate> marked;
  final ValueChanged<CivilDate> onSelect;
  final ValueChanged<CivilDate> onMonth;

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
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${monthName(month)} ${month.year}',
                style: sans(13, color: p.ink, weight: FontWeight.w600),
              ),
            ),
            IconAction(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Previous month',
              size: 24,
              onTap: () => onMonth(first.addMonths(-1)),
            ),
            IconAction(
              icon: Icons.chevron_right_rounded,
              tooltip: 'Next month',
              size: 24,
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
                  child: Text(name, style: sans(11, color: p.inkFaint)),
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
        ? p.onAccent
        : isToday
        ? p.accent
        : inMonth
        ? p.ink
        : p.inkFaint.withValues(alpha: 0.6);

    return Hoverable(
      onTap: () => onSelect(date),
      builder: (context, hovered) => SizedBox(
        height: 28,
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: isSelected
                  ? p.accent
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
                    11.5,
                    color: color,
                    weight: isToday ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                if (marked.contains(date))
                  Positioned(
                    bottom: 2,
                    child: Container(
                      width: 3.5,
                      height: 3.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? p.onAccent : p.accent,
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
  return showAppDialog<CivilDate>(
    context,
    width: 280,
    child: StatefulBuilder(
      builder: (context, setState) => Padding(
        padding: const EdgeInsets.all(14),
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
            const SizedBox(height: 10),
            Row(
              children: [
                AppButton(
                  label: 'Today',
                  onTap: () => Navigator.pop(context, today),
                ),
                const SizedBox(width: 8),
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

  return showAppDialog<({String? folderId})>(
    context,
    width: 340,
    child: Builder(
      builder: (context) {
        final p = context.palette;
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(10),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                child: Text(
                  'Move to',
                  style: sans(15, color: p.ink, weight: FontWeight.w600),
                ),
              ),
              for (final option in options)
                Hoverable(
                  onTap: () => Navigator.pop(context, (folderId: option.id)),
                  builder: (context, hovered) => Container(
                    height: 34,
                    padding: EdgeInsets.only(
                      left: 8.0 + option.depth * 18,
                      right: 8,
                    ),
                    decoration: BoxDecoration(
                      color: hovered ? p.hover : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          option.id == null
                              ? Icons.home_outlined
                              : Icons.folder_outlined,
                          size: 16,
                          color: p.inkSoft,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            option.title,
                            overflow: TextOverflow.ellipsis,
                            style: sans(13.5, color: p.ink),
                          ),
                        ),
                        if (option.id == current)
                          Icon(Icons.check_rounded, size: 15, color: p.accent),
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
    showAppDialog<void>(context, width: 460, child: _ZonePicker(store: store));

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
    return Hoverable(
      onTap: () => _choose(setting),
      builder: (context, hovered) => Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    setting == null ? 'Follow system' : zoneLabel(name),
                    style: sans(13.5, color: p.ink, weight: FontWeight.w500),
                  ),
                  Text(name, style: sans(11.5, color: p.inkFaint)),
                ],
              ),
            ),
            if (zone != null && wall != null) ...[
              Text(
                clock(wall.hour * 60 + wall.minute),
                style: mono(14, color: p.ink),
              ),
              const SizedBox(width: 12),
              Text(
                offsetLabel(zone.offsetAt(now)),
                style: mono(11.5, color: p.inkSoft),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final matches = _matches;
    return SizedBox(
      height: 480,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 18, color: p.inkFaint),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    autofocus: true,
                    style: sans(14, color: p.ink),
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
          Divider(height: 1, color: p.line),
          if (_query.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: _row(null, widget.store.systemZoneName),
            ),
          Expanded(
            child: matches.isEmpty
                ? Center(
                    child: Text(
                      'No matching time zone',
                      style: sans(13, color: p.inkFaint),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemExtent: 46,
                    itemCount: matches.length,
                    itemBuilder: (context, i) => _row(matches[i], matches[i]),
                  ),
          ),
        ],
      ),
    );
  }
}
