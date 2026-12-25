/// The Time page: what was recorded on one day, as a timeline.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../data/store.dart';
import '../data/time_record.dart';
import 'app_state.dart';
import 'day_header.dart';
import 'format.dart';
import 'glass.dart';
import 'pickers.dart';
import 'theme.dart';
import 'timer.dart';
import 'widgets.dart';

const _timeColumn = 68.0;

/// The rail beside the capsules, with the room after it.
const _rail = 18.0;

/// Shorter stretches between records are not remarked on.
const _smallestGap = Duration(minutes: 5);

class TimeView extends StatelessWidget {
  const TimeView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final date = ui.date;
    final compact = isCompact(context);
    final margin = compact ? 16.0 : 28.0;
    final total = span(store.timeOn(date), seconds: false);
    final week = span(store.timeInWeekOf(date), seconds: false);

    final header = Padding(
      padding: compact
          ? EdgeInsets.fromLTRB(margin - 8, 10, margin - 8, 12)
          : EdgeInsets.fromLTRB(margin, 26, margin, 20),
      // A phone has room for one of the two.
      child: DayHeader(
        detail: compact ? '$total recorded' : '$total recorded  ·  week $week',
      ),
    );
    Widget inset(Widget child) => Padding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: child,
    );
    final body = _timeline(context, date).map(inset).toList();
    final end = SizedBox(height: 28 + barClearance(context));

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        // A phone's page scrolls as a whole, and has the timer on it, which
        // elsewhere is in the sidebar.
        child: compact
            ? ListView(
                padding: EdgeInsets.zero,
                children: [
                  header,
                  inset(
                    TimerCard(
                      onOpen: (record) => record == null
                          ? ui.showTime()
                          : ui.openRecord(record.id),
                    ),
                  ),
                  ...body,
                  end,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [...body, end],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  List<Widget> _timeline(BuildContext context, CivilDate date) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final p = context.palette;
    final records = store.recordsOn(date);
    final (:from, :to) = store.dayBounds(date);
    final now = store.now;

    final byTask = <String, Duration>{};
    for (final record in records) {
      final length = record.activeBetween(from, to, now);
      for (final task in record.taskIds) {
        byTask[task] = (byTask[task] ?? Duration.zero) + length;
      }
    }
    final totals = [
      for (final MapEntry(key: id, value: length) in byTask.entries)
        if (store.item(id) case final item?) (item: item, length: length),
    ]..sort((a, b) => b.length.compareTo(a.length));

    final rows = <Widget>[];
    // Where the latest of the records so far ends.
    DateTime? covered;
    for (final record in records) {
      if (covered != null && record.start.difference(covered) >= _smallestGap) {
        rows.add(_Gap(record.start.difference(covered)));
      }
      rows.add(_RecordRow(record, date));
      // A record that was left paused covers nothing after that.
      final end = record.isPaused ? record.openPause!.from : record.end ?? now;
      if (covered == null || end.isAfter(covered)) covered = end;
    }

    return [
      if (totals.isNotEmpty) ...[
        const SectionLabel('By task'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final total in totals)
              Hoverable(
                onTap: () => scope.ui.reveal(total.item.id),
                builder: (context, hovered) => Glass(
                  color: hovered ? p.glassHover : p.glass,
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(
                          total.item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(FontSize.caption, color: p.ink),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        span(total.length, seconds: false),
                        style: monoSpan(FontSize.caption, color: p.inkSoft),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
      Row(
        children: [
          const Expanded(child: SectionLabel('Timeline')),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: AppButton(
              label: 'Add time',
              icon: Icons.add_rounded,
              tone: ButtonTone.plain,
              onTap: () => _addTime(context, date),
            ),
          ),
        ],
      ),
      if (rows.isEmpty)
        const SizedBox(
          height: 240,
          child: EmptyState(
            icon: Icons.timer_outlined,
            title: 'No time recorded on this day',
            hint: 'Start the timer, or add time by hand',
          ),
        )
      else
        ...rows,
    ];
  }

  /// Writes down time that the timer did not measure.
  Future<void> _addTime(BuildContext context, CivilDate date) async {
    final scope = AppScope.of(context);
    final store = scope.store;
    if (!scope.ui.drafts.flush()) return;

    // The hour just gone, or a morning hour of another day.
    var from = 9 * 60;
    var to = 10 * 60;
    if (date == store.today) {
      final wall = store.zone.toWall(store.now);
      final minutes = wall.hour * 60 + wall.minute;
      to = max(5, minutes - minutes % 5);
      from = max(0, to - 60);
    }
    final range = await pickRange(
      context,
      title: 'Add time',
      action: 'Add',
      from: from,
      to: to,
    );
    if (range == null) return;
    // An end that is not after the start is that of the next day.
    final record = store.addRecord(
      store.zone.instantOf(date, range.from),
      store.zone.instantOf(
        range.to > range.from ? date : date.addDays(1),
        range.to,
      ),
    );
    if (record != null) scope.ui.select(record.id);
  }
}

/// Time between two records that is in neither.
class _Gap extends StatelessWidget {
  const _Gap(this.length);

  final Duration length;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      isCompact(context) ? 16 : _timeColumn + _rail + 16,
      4,
      16,
      4,
    ),
    child: Text(
      '${span(length, seconds: false)} unrecorded',
      style: sans(FontSize.caption, color: context.palette.inkFaint),
    ),
  );
}

/// When a record started and ended, a rail, and the record as a capsule.
class _RecordRow extends StatelessWidget {
  _RecordRow(this.record, this.date) : super(key: ValueKey(record.id));

  final TimeRecord record;

  /// The day it is shown under, which it may only reach into.
  final CivilDate date;

  Future<void> _menu(BuildContext context, Offset at) async {
    final choice = await showGlassMenu(context, at, [
      (
        value: 'delete',
        icon: Icons.delete_outline_rounded,
        label: 'Delete',
        danger: true,
      ),
    ]);
    if (!context.mounted || choice != 'delete') return;
    deleteRecord(context, record);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final zone = store.zone;
    final p = context.palette;
    final compact = isCompact(context);
    final end = record.end;
    final startDate = CivilDate.of(zone.toWall(record.start));
    final endDate = end == null ? null : CivilDate.of(zone.toWall(end));
    final started = clockAt(record.start, zone);
    // Narrow screens say in the line below that a record is paused.
    final ended = end != null
        ? clockAt(end, zone)
        : record.isPaused && !compact
        ? 'paused'
        : 'now';
    final paused = record.paused(store.now);
    final name = recordName(store, record);
    final note = record.note.trim().split('\n').first;
    final marks = record.marks;

    final capsule = TaskCapsule(
      title: name,
      struck: false,
      meta: [
        // Where the times are told here, "now" already says it is running.
        if (record.isRunning && record.isPaused)
          'Paused'
        else if (record.isRunning && !compact)
          'Recording',
        // With no column for the times, the capsule tells them.
        if (compact) '$started – $ended',
        if (startDate != date) 'From ${shortDate(startDate, store.today)}',
        if (endDate != null && endDate != date)
          'Until ${shortDate(endDate, store.today)}',
        if (paused.inMinutes > 0) '${span(paused)} paused',
        if (marks.isNotEmpty)
          'Flags ${marks.take(3).map((m) => clockAt(m.at, zone)).join(', ')}'
              '${marks.length > 3 ? ' +${marks.length - 3}' : ''}',
        if (note.isNotEmpty && note != name) note,
      ],
      leading: record.isRunning
          ? Padding(
              padding: const EdgeInsets.all(3),
              child: RoundButton(
                icon: record.isPaused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded,
                tooltip: record.isPaused ? 'Resume' : 'Pause',
                primary: true,
                size: 32,
                onTap: () => togglePause(context, record),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(3),
              child: Glass(
                shape: const CircleBorder(),
                color: p.toggle,
                width: 32,
                height: 32,
                child: Icon(
                  Icons.timer_outlined,
                  size: 20,
                  color: p.accent.withValues(alpha: 0.85),
                ),
              ),
            ),
      trailing: LiveDuration(
        record: record,
        format: span,
        style: monoSpan(
          FontSize.body,
          color: record.isRunning ? p.accent : p.ink,
          weight: FontWeight.w500,
        ),
      ),
      selected: ui.selectedId == record.id,
      onTap: () => ui.select(record.id),
      onMenu: (details) => _menu(context, details.globalPosition),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: compact
          ? capsule
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: _timeColumn,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            started,
                            style: mono(FontSize.body, color: p.ink),
                          ),
                          Text(
                            ended,
                            style: mono(
                              FontSize.caption,
                              color: record.isRunning ? p.accent : p.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      right: _rail - 4,
                      top: 10,
                      bottom: 10,
                    ),
                    child: SizedBox(
                      width: 4,
                      child: Glass(
                        color: record.isRunning ? p.accent : p.toggle,
                      ),
                    ),
                  ),
                  Expanded(child: capsule),
                ],
              ),
            ),
    );
  }
}
