import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../core/time_input.dart';
import '../data/item.dart';
import '../data/store.dart';
import '../data/time_record.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'history_list.dart';
import 'notes.dart';
import 'pickers.dart';
import 'side_panel.dart';
import 'theme.dart';
import 'timer.dart';
import 'widgets.dart';

/// Right-hand panel of a time record: its times, tasks, flags, pauses, note and
/// history. A deleted record is shown as it is, and only its note can be added
/// to.
class RecordPanel extends StatelessWidget {
  const RecordPanel({
    super.key,
    required this.record,
    required this.floating,
    this.fullScreen = false,
  });

  final TimeRecord record;
  final bool floating;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final deleted = record.deletedAt != null;

    return SidePanel(
      floating: floating,
      fullScreen: fullScreen,
      subject: record.id,
      caption: 'Time record',
      actions: [
        if (!deleted)
          IconAction(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Delete',
            size: 40,
            onTap: () => deleteRecord(context, record),
          ),
      ],
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
          child: _Summary(record: record),
        ),
        if (deleted)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Row(
              children: [
                AppButton(
                  label: 'Restore',
                  icon: Icons.restore_rounded,
                  tone: ButtonTone.primary,
                  height: 46,
                  onTap: () => store.restoreRecord(record.id),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Until then, only lines can be added to its notes.',
                    style: sans(FontSize.caption, color: p.inkSoft),
                  ),
                ),
              ],
            ),
          ),
        _Times(record: record),
        const SectionLabel('Tasks'),
        _Tasks(record: record),
        const SectionLabel('Flags'),
        _Flags(record: record),
        const SectionLabel('Pauses'),
        _Pauses(record: record),
        const SectionLabel('Notes'),
        if (deleted)
          NoteAppender(
            note: record.note,
            onSave: (text) => store.setRecordNote(record.id, text),
          )
        else
          NoteEditor(
            id: record.id,
            note: record.note,
            onSave: (text) => store.setRecordNote(record.id, text),
          ),
        const SectionLabel('History'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: HistoryList(
            id: record.id,
            note: record.note,
            onRestore: deleted
                ? null
                : (version) => store.setRecordNote(
                    record.id,
                    version.text,
                    restoredFrom: version.number,
                  ),
          ),
        ),
      ],
    );
  }
}

/// How long, what state, and the timer's buttons while it runs.
class _Summary extends StatelessWidget {
  const _Summary({required this.record});

  final TimeRecord record;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final running = record.isRunning && record.deletedAt == null;
    final paused = record.openPause;
    final date = CivilDate.of(store.zone.toWall(record.start));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiveDuration(
          record: record,
          format: record.isRunning ? stopwatch : span,
          style: monoSpan(34, color: p.ink, weight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          !record.isRunning
              ? longDate(date, store.today)
              : paused == null
              ? 'Recording'
              : 'Paused since ${clockAt(paused.from, store.zone)}',
          style: sans(
            FontSize.label,
            color: record.isRunning ? p.accent : p.inkSoft,
          ),
        ),
        if (running) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                label: paused == null ? 'Pause' : 'Resume',
                icon: paused == null
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                onTap: () => togglePause(context, record),
              ),
              if (paused == null)
                AppButton(
                  label: 'Flag',
                  icon: Icons.flag_outlined,
                  onTap: () => flagMoment(context, record),
                ),
              AppButton(
                label: 'Finish',
                icon: Icons.check_rounded,
                tone: ButtonTone.primary,
                onTap: () => finishRecording(context, record),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Says why a typed time was not taken, unless the write failed, which is said
/// at the top.
bool _refused(BuildContext context, Store store, String why) {
  if (store.error != null) return false;
  showToast(context, why);
  // The field shows what there is again.
  return true;
}

/// The same day as [instant] has in the app's zone, at [minutes].
DateTime _at(Store store, DateTime instant, int minutes) =>
    store.zone.instantOf(CivilDate.of(store.zone.toWall(instant)), minutes);

class _Times extends StatelessWidget {
  const _Times({required this.record});

  final TimeRecord record;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final zone = store.zone;
    final fixed = record.deletedAt != null;
    final end = record.end;

    bool save(DateTime instant, {required bool start}) {
      final saved = store.adjustRecord(
        record.id,
        start: start ? instant : null,
        end: start ? null : instant,
      );
      if (saved) return true;
      return _refused(
        context,
        store,
        record.isRunning
            ? 'The start cannot be in the future'
            : 'The end must be after the start',
      );
    }

    Widget row(DateTime instant, {required bool start}) {
      final date = CivilDate.of(zone.toWall(instant));
      final wall = zone.toWall(instant);
      if (fixed) {
        return PropertyButton(
          text: '${shortDate(date, store.today)}, ${clockAt(instant, zone)}',
          onTap: null,
        );
      }
      return Row(
        children: [
          Expanded(
            child: PropertyButton(
              text: shortDate(date, store.today),
              onTap: () async {
                final next = await pickDate(
                  context,
                  today: store.today,
                  selected: date,
                );
                if (next == null || !context.mounted) return;
                save(
                  zone.instantOf(next, wall.hour * 60 + wall.minute),
                  start: start,
                );
              },
            ),
          ),
          const SizedBox(width: 4),
          TimeField(
            key: ValueKey(start ? 'record-start' : 'record-end'),
            width: 80,
            value: clockAt(instant, zone),
            onCommit: (text) {
              final minutes = parseTimeOfDay(text);
              // Unrecognised input simply reverts.
              if (minutes == null) return true;
              return save(_at(store, instant, minutes), start: start);
            },
          ),
        ],
      );
    }

    return PropertyCard(
      children: [
        Property(
          icon: Icons.play_circle_outline_rounded,
          label: 'Start',
          child: row(record.start, start: true),
        ),
        Property(
          icon: Icons.stop_circle_outlined,
          label: 'End',
          child: end == null
              ? const PropertyButton(
                  text: 'Still running',
                  muted: true,
                  onTap: null,
                )
              : row(end, start: false),
        ),
        Property(
          icon: Icons.pause_circle_outline_rounded,
          label: 'Paused',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                span(record.paused(store.now)),
                style: sans(FontSize.label, color: p.ink),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Tasks extends StatelessWidget {
  const _Tasks({required this.record});

  final TimeRecord record;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final p = context.palette;
    final fixed = record.deletedAt != null;

    Widget row(Item task) {
      final there = store.isVisible(task);
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Hoverable(
          onTap: there ? () => scope.ui.reveal(task.id) : null,
          builder: (context, hovered) => Glass(
            color: hovered ? p.glassHover : p.glass,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StruckText(
                        task.title,
                        maxLines: 1,
                        struck: task.isDone,
                        lineColor: p.inkFaint,
                        style: sans(
                          FontSize.body,
                          color: task.isDone ? p.inkFaint : p.ink,
                        ),
                      ),
                      if (!there || task.parentId != null)
                        Text(
                          there ? store.pathLabel(task.parentId) : 'Deleted',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(13, color: p.inkFaint),
                        ),
                    ],
                  ),
                ),
                if (!fixed)
                  IconAction(
                    icon: Icons.close_rounded,
                    tooltip: 'Unlink',
                    size: 32,
                    onTap: () => store.unlinkTask(record.id, task.id),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final tasks = [for (final id in record.taskIds) ?store.item(id)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final task in tasks) row(task),
        if (!fixed)
          AppButton(
            label: 'Link tasks',
            icon: Icons.add_link_rounded,
            onTap: () {
              if (!scope.ui.drafts.flush()) return;
              pickTasks(context, recordId: record.id);
            },
          )
        else if (tasks.isEmpty)
          const _Nothing('No task was linked'),
      ],
    );
  }
}

class _Flags extends StatelessWidget {
  const _Flags({required this.record});

  final TimeRecord record;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final fixed = record.deletedAt != null;

    if (record.marks.isEmpty) {
      return _Nothing(
        record.isRunning && !fixed
            ? 'Flag a moment while the timer runs'
            : 'No moment was flagged',
      );
    }
    return PropertyCard(
      children: [
        for (final mark in record.marks)
          SizedBox(
            key: ValueKey(mark.id),
            height: 48,
            child: Row(
              children: [
                Icon(Icons.flag_outlined, size: 19, color: p.inkFaint),
                const SizedBox(width: 10),
                if (fixed)
                  Text(
                    clockAt(mark.at, store.zone),
                    style: mono(FontSize.body, color: p.ink),
                  )
                else
                  TimeField(
                    width: 80,
                    value: clockAt(mark.at, store.zone),
                    onCommit: (text) {
                      final minutes = parseTimeOfDay(text);
                      if (minutes == null) return true;
                      return store.editMark(
                        record.id,
                        mark.id,
                        at: _at(store, mark.at, minutes),
                      );
                    },
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: fixed
                      ? Text(
                          mark.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(FontSize.label, color: p.ink),
                        )
                      : CommitField(
                          value: mark.label,
                          hint: 'Label',
                          style: sans(FontSize.label, color: p.ink),
                          onCommit: (text) =>
                              store.editMark(record.id, mark.id, label: text),
                        ),
                ),
                if (!fixed)
                  IconAction(
                    icon: Icons.close_rounded,
                    tooltip: 'Remove flag',
                    size: 32,
                    onTap: () => store.removeMark(record.id, mark.id),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Pauses extends StatelessWidget {
  const _Pauses({required this.record});

  final TimeRecord record;

  /// Saves [pauses] if they lie within the record.
  bool _save(BuildContext context, List<Pause> pauses) {
    final store = AppScope.of(context).store;
    final last = record.end ?? store.now;
    final within = pauses.every(
      (p) =>
          !p.from.isBefore(_minute(record.start)) &&
          !(p.to ?? p.from).isAfter(last),
    );
    if (within && store.adjustRecord(record.id, pauses: pauses)) return true;
    return _refused(context, store, 'A pause lies between start and end');
  }

  /// Times typed by hand have no seconds, so a pause may start in the same
  /// minute as the record.
  static DateTime _minute(DateTime instant) => instant.subtract(
    Duration(
      seconds: instant.second,
      milliseconds: instant.millisecond,
      microseconds: instant.microsecond,
    ),
  );

  Future<void> _add(BuildContext context) async {
    final store = AppScope.of(context).store;
    final zone = store.zone;
    final wall = zone.toWall(record.start);
    final from = wall.hour * 60 + wall.minute;
    final range = await pickRange(
      context,
      title: 'Add a pause',
      action: 'Add',
      from: from,
      to: (from + 5) % (24 * 60),
    );
    if (range == null || !context.mounted) return;
    // A time before the start of the record is that of the next day.
    var date = CivilDate.of(wall);
    if (range.from < from) date = date.addDays(1);
    final begin = zone.instantOf(date, range.from);
    final end = zone.instantOf(
      range.to > range.from ? date : date.addDays(1),
      range.to,
    );
    _save(
      context,
      [...record.pauses, Pause(begin, end)]
        ..sort((a, b) => a.from.compareTo(b.from)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final fixed = record.deletedAt != null;
    final pauses = record.pauses;

    Widget time(int index, {required bool from}) {
      final pause = pauses[index];
      final instant = from ? pause.from : pause.to;
      if (instant == null) {
        return SizedBox(
          width: 80,
          child: Center(
            child: Text('now', style: sans(FontSize.label, color: p.accent)),
          ),
        );
      }
      if (fixed) {
        return SizedBox(
          width: 80,
          child: Center(
            child: Text(
              clockAt(instant, store.zone),
              style: mono(FontSize.body, color: p.ink),
            ),
          ),
        );
      }
      return TimeField(
        width: 80,
        value: clockAt(instant, store.zone),
        onCommit: (text) {
          final minutes = parseTimeOfDay(text);
          if (minutes == null) return true;
          final next = _at(store, instant, minutes);
          return _save(context, [
            for (var i = 0; i < pauses.length; i++)
              if (i != index)
                pauses[i]
              else
                Pause(from ? next : pause.from, from ? pause.to : next),
          ]);
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pauses.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PropertyCard(
              children: [
                for (var i = 0; i < pauses.length; i++)
                  SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        Icon(Icons.pause_rounded, size: 19, color: p.inkFaint),
                        const SizedBox(width: 10),
                        time(i, from: true),
                        SizedBox(
                          width: 18,
                          child: Center(
                            child: Text(
                              '–',
                              style: sans(FontSize.label, color: p.inkFaint),
                            ),
                          ),
                        ),
                        time(i, from: false),
                        const Spacer(),
                        if (!fixed && pauses[i].to != null)
                          IconAction(
                            icon: Icons.close_rounded,
                            tooltip: 'Remove pause',
                            size: 32,
                            onTap: () => _save(context, [
                              for (var j = 0; j < pauses.length; j++)
                                if (j != i) pauses[j],
                            ]),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (!fixed)
          AppButton(
            label: 'Add a pause',
            icon: Icons.add_rounded,
            onTap: () => _add(context),
          )
        else if (pauses.isEmpty)
          const _Nothing('It was not paused'),
      ],
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Text(
      text,
      style: sans(FontSize.caption, color: context.palette.inkFaint),
    ),
  );
}
