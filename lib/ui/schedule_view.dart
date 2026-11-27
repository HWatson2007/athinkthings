import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../core/time_input.dart';
import '../data/item.dart';
import '../data/store.dart';
import 'app_state.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

const _timeColumn = 52.0;

/// The schedule of one day.
class ScheduleView extends StatelessWidget {
  const ScheduleView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final date = scope.ui.date;
    final entries = store.agenda(date);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 18),
              child: _Header(entries: entries),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: _QuickAdd(),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: entries.isEmpty
                  ? const EmptyState(
                      icon: Icons.wb_twilight_rounded,
                      title: 'Nothing scheduled for this day',
                      hint: 'Type above and press Enter to add',
                    )
                  : _Agenda(entries: entries),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.entries});

  final List<AgendaEntry> entries;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final date = ui.date;
    final relative = relativeDay(date, store.today);
    final done = entries.where((e) => e.item.isDone).length;

    final title = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          date.day.toString().padLeft(2, '0'),
          style: sans(
            68,
            color: p.ink,
            weight: FontWeight.w200,
            height: 1,
            spacing: -2,
          ).copyWith(fontVariations: const [FontVariation('wght', 220)]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        weekdayName(date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(19, color: p.ink, weight: FontWeight.w600),
                      ),
                    ),
                    if (relative != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          relative,
                          style: sans(
                            11.5,
                            color: p.accent,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${monthName(date)}'
                  '${date.year == store.today.year ? '' : ' ${date.year}'}'
                  '${entries.isEmpty ? '' : '  ·  $done of ${entries.length} done'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sans(13, color: p.inkSoft),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final navigation = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(
          icon: Icons.chevron_left_rounded,
          tooltip: 'Previous day (Alt ←)',
          size: 30,
          onTap: () => ui.showDate(date.addDays(-1)),
        ),
        const SizedBox(width: 4),
        AppButton(label: 'Today', onTap: () => ui.showDate(store.today)),
        const SizedBox(width: 4),
        IconAction(
          icon: Icons.chevron_right_rounded,
          tooltip: 'Next day (Alt →)',
          size: 30,
          onTap: () => ui.showDate(date.addDays(1)),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 440
          // The buttons move below when the date would not fit beside them.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 8), navigation],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: title),
                navigation,
              ],
            ),
    );
  }
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd();

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final scope = AppScope.of(context);
    final input = parseQuickAdd(_controller.text);
    final created = scope.store.create(
      ItemKind.task,
      input.title,
      schedule: scope.store.scheduleFor(scope.ui.date, input.minutes),
    );
    // Keep the text if the write failed.
    if (created != null) _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _focus.hasFocus ? p.canvas : p.rail,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _focus.hasFocus ? p.accent : p.line),
      ),
      child: Row(
        children: [
          Icon(
            Icons.add_rounded,
            size: 18,
            color: _focus.hasFocus ? p.accent : p.inkFaint,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const ValueKey('quick-add'),
              controller: _controller,
              focusNode: _focus,
              style: sans(14, color: p.ink),
              decoration: bareInput(
                context,
                hint: 'Add a task, e.g. 9:30 Standup',
              ),
              // Keep focus after Enter so entries can be typed one after another.
              onEditingComplete: _submit,
            ),
          ),
        ],
      ),
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({required this.entries});

  final List<AgendaEntry> entries;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final isToday = scope.ui.date == store.today;
    final wall = store.zone.toWall(store.now);
    final now = wall.hour * 60 + wall.minute;

    final allDay = entries.where((e) => e.minutes == null).toList();
    final timed = entries.where((e) => e.minutes != null).toList();
    // The now line goes before the first entry that is still ahead.
    var nowAt = timed.indexWhere((e) => e.minutes! > now);
    if (nowAt < 0) nowAt = timed.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
      children: [
        if (allDay.isNotEmpty) ...[
          const _SectionLabel('ALL DAY'),
          for (final entry in allDay) _EntryRow(entry),
        ],
        if (timed.isNotEmpty) ...[
          const _SectionLabel('TIMELINE'),
          for (var i = 0; i < timed.length; i++) ...[
            if (isToday && i == nowAt) _NowLine(now),
            _EntryRow(timed[i]),
          ],
          if (isToday && nowAt == timed.length) _NowLine(now),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
      child: Row(
        children: [
          Text(
            label,
            style: sans(
              11.5,
              color: p.inkFaint,
              weight: FontWeight.w600,
              spacing: 1.5,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Divider(height: 1, color: p.line)),
        ],
      ),
    );
  }
}

class _NowLine extends StatelessWidget {
  const _NowLine(this.minutes);

  final int minutes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: _timeColumn,
            child: Text(
              clock(minutes),
              style: mono(11.5, color: p.accent, weight: FontWeight.w700),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
          ),
          Expanded(
            child: Container(height: 1, color: p.accent.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow(this.entry);

  final AgendaEntry entry;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final item = entry.item;
    final selected = ui.selectedId == item.id;

    return Hoverable(
      key: ValueKey(item.id),
      onTap: () => ui.select(item.id),
      builder: (context, hovered) => Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? p.accentSoft
              : hovered
              ? p.hover
              : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _timeColumn,
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  entry.minutes == null ? '' : clock(entry.minutes!),
                  style: mono(13, color: item.isDone ? p.inkFaint : p.ink),
                ),
              ),
            ),
            CheckDot(
              done: item.isDone,
              onTap: () => store.setDone(item.id, !item.isDone),
            ),
            const SizedBox(width: 8),
            Expanded(child: _EntryText(item, scope.ui.date)),
          ],
        ),
      ),
    );
  }
}

class _EntryText extends StatelessWidget {
  const _EntryText(this.item, this.date);

  final Item item;
  final CivilDate date;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final firstNoteLine = item.note.trim().split('\n').first;
    final completed = item.completedAt;
    final meta = [
      if (completed != null)
        'Done ${stamp(completed, store.zone, store.today, inline: true)}',
      if (item.parentId != null) store.pathLabel(item.parentId),
      if (firstNoteLine.isNotEmpty) firstNoteLine,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Text(
            item.title,
            style:
                sans(
                  14.5,
                  color: item.isDone ? p.inkFaint : p.ink,
                  height: 1.4,
                ).copyWith(
                  decoration: item.isDone ? TextDecoration.lineThrough : null,
                  decorationColor: p.inkFaint,
                ),
          ),
        ),
        if (meta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              meta.join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sans(12, color: p.inkFaint),
            ),
          ),
      ],
    );
  }
}
