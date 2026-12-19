import 'package:material_ui/material_ui.dart';

import '../core/time_input.dart';
import '../data/item.dart';
import '../data/store.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

const _timeColumn = 68.0;
double _margin(BuildContext context) => isCompact(context) ? 16 : 28;

/// The schedule of one day.
class ScheduleView extends StatelessWidget {
  const ScheduleView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final date = scope.ui.date;
    final entries = store.agenda(date);
    final margin = _margin(context);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: isCompact(context)
                  ? EdgeInsets.fromLTRB(margin - 8, 10, margin - 8, 12)
                  : EdgeInsets.fromLTRB(margin, 26, margin, 20),
              child: _Header(entries: entries),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: margin),
              child: const _QuickAdd(),
            ),
            const SizedBox(height: 6),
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
    final compact = isCompact(context);
    // On a phone the tag also tells that the date can be touched to return.
    final relative =
        relativeDay(date, store.today) ??
        (compact && date != store.today ? 'Back to today' : null);
    final done = entries.where((e) => e.item.isDone).length;

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          date.day.toString().padLeft(2, '0'),
          style: sans(
            compact ? 56 : FontSize.numeral,
            color: p.ink,
            weight: FontWeight.w200,
            height: 1,
            spacing: compact ? -2 : -3,
          ).copyWith(fontVariations: const [FontVariation('wght', 220)]),
        ),
        SizedBox(width: compact ? 10 : 18),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The tag drops below the weekday when they do not fit together.
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text(
                      weekdayName(date),
                      maxLines: 1,
                      style: sans(
                        FontSize.weekday,
                        color: p.ink,
                        weight: FontWeight.w600,
                      ),
                    ),
                    if (relative != null)
                      Glass(
                        color: p.accentSoft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 3,
                        ),
                        child: Text(
                          relative,
                          maxLines: 1,
                          style: sans(
                            FontSize.caption,
                            color: p.accent,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${monthName(date)}'
                  '${date.year == store.today.year ? '' : ' ${date.year}'}'
                  '${entries.isEmpty ? '' : '  ·  $done of ${entries.length} done'}',
                  maxLines: 1,
                  style: sans(FontSize.label, color: p.inkSoft),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (compact) {
      // Previous and next flank the date. Touching the date itself goes back
      // to today, so there is no button for that.
      final away = date != store.today;
      return Row(
        children: [
          IconAction(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Previous day',
            size: 40,
            onTap: () => ui.showDate(date.addDays(-1)),
          ),
          Expanded(
            child: Center(
              child: Semantics(
                button: away,
                label: away ? 'Back to today' : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: away ? () => ui.showDate(store.today) : null,
                  child: title,
                ),
              ),
            ),
          ),
          IconAction(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next day',
            size: 40,
            onTap: () => ui.showDate(date.addDays(1)),
          ),
        ],
      );
    }

    // Previous, today and next share one capsule.
    final navigation = Glass(
      padding: const EdgeInsets.all(5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconAction(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Previous day (Alt ←)',
            size: 40,
            onTap: () => ui.showDate(date.addDays(-1)),
          ),
          const SizedBox(width: 4),
          AppButton(
            label: 'Today',
            height: 40,
            tone: date == store.today ? ButtonTone.solid : ButtonTone.plain,
            onTap: () => ui.showDate(store.today),
          ),
          const SizedBox(width: 4),
          IconAction(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next day (Alt →)',
            size: 40,
            onTap: () => ui.showDate(date.addDays(1)),
          ),
        ],
      ),
    );

    // The buttons wrap below when the date leaves no room beside it.
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 16,
        runSpacing: 12,
        children: [title, navigation],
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
    final focused = _focus.hasFocus;
    return GestureDetector(
      onTap: _focus.requestFocus,
      child: Glass(
        color: focused ? p.glassHover : p.glass,
        shadow: focused ? p.accent.withValues(alpha: 0.28) : null,
        height: 60,
        padding: const EdgeInsets.fromLTRB(9, 9, 22, 9),
        child: Row(
          children: [
            Glass(
              shape: const CircleBorder(),
              color: focused ? p.active : p.toggle,
              width: 42,
              height: 42,
              child: Icon(
                Icons.add_rounded,
                size: 24,
                color: focused ? p.onActive : p.inkSoft,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextField(
                onTapOutside: dropFocus,
                key: const ValueKey('quick-add'),
                controller: _controller,
                focusNode: _focus,
                style: sans(FontSize.body, color: p.ink),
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
      padding: EdgeInsets.fromLTRB(
        _margin(context),
        0,
        _margin(context),
        28 + barClearance(context),
      ),
      children: [
        if (allDay.isNotEmpty) ...[
          const SectionLabel('All day'),
          for (final entry in allDay) _EntryRow(entry),
        ],
        if (timed.isNotEmpty) ...[
          const SectionLabel('Timeline'),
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

class _NowLine extends StatelessWidget {
  const _NowLine(this.minutes);

  final int minutes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: _timeColumn,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                clock(minutes),
                style: mono(14, color: p.accent, weight: FontWeight.w700),
              ),
            ),
          ),
          Expanded(child: Glass(color: p.accent, height: 3)),
        ],
      ),
    );
  }
}

/// A time, and beside it the task as a capsule.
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
    final compact = isCompact(context);

    Color fill(bool hovered) => selected
        ? Color.alphaBlend(p.accentSoft, p.glass)
        : hovered
        ? p.glassHover
        : p.glass;

    if (compact) {
      // No column for the time: the capsule takes the whole width and shows
      // the time at its end.
      return Padding(
        key: ValueKey(item.id),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Hoverable(
          onTap: () => ui.select(item.id),
          builder: (context, hovered) => Glass(
            shape: squircle(33),
            color: fill(hovered),
            constraints: const BoxConstraints(minHeight: 66),
            padding: const EdgeInsets.fromLTRB(10, 9, 18, 9),
            child: Row(
              children: [
                CheckDot(
                  size: 32,
                  done: item.isDone,
                  onTap: () => store.setDone(item.id, !item.isDone),
                ),
                const SizedBox(width: 10),
                Expanded(child: _EntryText(item)),
                if (entry.minutes != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    clock(entry.minutes!),
                    style: mono(
                      FontSize.body,
                      color: item.isDone ? p.inkFaint : p.ink,
                      weight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      key: ValueKey(item.id),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: _timeColumn,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                entry.minutes == null ? '' : clock(entry.minutes!),
                style: mono(
                  FontSize.body,
                  color: item.isDone ? p.inkFaint : p.ink,
                ),
              ),
            ),
          ),
          Expanded(
            child: Hoverable(
              onTap: () => ui.select(item.id),
              builder: (context, hovered) => Glass(
                color: fill(hovered),
                constraints: const BoxConstraints(minHeight: 66),
                padding: const EdgeInsets.fromLTRB(13, 9, 24, 9),
                child: Row(
                  children: [
                    CheckDot(
                      size: 32,
                      done: item.isDone,
                      onTap: () => store.setDone(item.id, !item.isDone),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: _EntryText(item)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryText extends StatelessWidget {
  const _EntryText(this.item);

  final Item item;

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
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StruckText(
          item.title,
          maxLines: 2,
          struck: item.isDone,
          lineColor: p.inkFaint,
          style: sans(
            FontSize.title,
            color: item.isDone ? p.inkFaint : p.ink,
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
    );
  }
}
