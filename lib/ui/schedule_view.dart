import 'package:material_ui/material_ui.dart';

import '../core/time_input.dart';
import '../data/item.dart';
import '../data/store.dart';
import 'app_state.dart';
import 'day_header.dart';
import 'format.dart';
import 'glass.dart';
import 'gliding_column.dart';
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
              child: DayHeader(
                detail: entries.isEmpty
                    ? null
                    : '${entries.where((e) => e.item.isDone).length}'
                          ' of ${entries.length} done',
              ),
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
          GlidingColumn(
            children: [for (final entry in allDay) _EntryRow(entry)],
          ),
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
  // Keyed by task, so that a row keeps its state when checking moves it.
  _EntryRow(this.entry) : super(key: ValueKey(entry.item.id));

  final AgendaEntry entry;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final item = entry.item;
    final compact = isCompact(context);
    final completed = item.completedAt;

    final capsule = TaskCapsule(
      title: item.title,
      struck: item.isDone,
      meta: [
        if (completed != null)
          'Done ${stamp(completed, store.zone, store.today, inline: true)}',
        if (item.parentId != null) store.pathLabel(item.parentId),
        if (item.note.trim().isNotEmpty) item.note.trim().split('\n').first,
      ],
      leading: CheckDot(
        size: 32,
        done: item.isDone,
        onTap: () => store.setDone(item.id, !item.isDone),
      ),
      // With no column for the time, the capsule shows it at its end.
      trailing: compact && entry.minutes != null
          ? Text(
              clock(entry.minutes!),
              style: mono(
                FontSize.body,
                color: item.isDone ? p.inkFaint : p.ink,
                weight: FontWeight.w500,
              ),
            )
          : null,
      selected: ui.selectedId == item.id,
      onTap: () => ui.select(item.id),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: compact
          ? capsule
          : Row(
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
                Expanded(child: capsule),
              ],
            ),
    );
  }
}
