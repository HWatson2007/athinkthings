import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../data/item.dart';
import '../data/store.dart';
import '../data/time_record.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'timer.dart';
import 'widgets.dart';

/// The time spent on a task, in its details.
class TaskTime extends StatelessWidget {
  const TaskTime({super.key, required this.item, required this.fixed});

  final Item item;

  /// Whether the task is deleted, so that no time can be added to it.
  final bool fixed;

  /// How many records are listed.
  static const _listed = 5;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final records = store.recordsOfTask(item.id);
    if (fixed && records.isEmpty) return const SizedBox.shrink();

    final total = records.fold(
      Duration.zero,
      (sum, r) => sum + r.active(store.now),
    );
    final unfinished = store.runningRecords;
    final active = unfinished.firstOrNull;
    // The unfinished record of this task, being measured or left paused.
    final own = unfinished
        .where((r) => r.taskIds.contains(item.id))
        .firstOrNull;
    // Start, or go on with, the task's own time. Whatever else is being
    // measured is paused.
    final timer = own == null
        ? AppButton(
            label: 'Start timer',
            icon: Icons.play_arrow_rounded,
            tone: ButtonTone.primary,
            onTap: () => store.startTimer(tasks: [item.id]),
          )
        : own.isPaused
        ? AppButton(
            label: 'Resume',
            icon: Icons.play_arrow_rounded,
            tone: ButtonTone.primary,
            onTap: () => store.resumeTimer(own.id),
          )
        : AppButton(
            label: 'Timing now',
            icon: Icons.timer_outlined,
            onTap: () => ui.openRecord(own.id),
          );
    // Or count it as part of the record the controls are on.
    final join = active == null || active.taskIds.contains(item.id)
        ? null
        : AppButton(
            label: 'Add to timer',
            icon: Icons.add_link_rounded,
            onTap: () => store.linkTask(active.id, item.id),
          );

    Widget row(TimeRecord record) {
      final date = CivilDate.of(store.zone.toWall(record.start));
      final end = record.end;
      return Hoverable(
        onTap: () => ui.openRecord(record.id),
        builder: (context, hovered) => Glass(
          color: hovered ? p.hover : p.hover.withValues(alpha: 0),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${shortDate(date, store.today)}  ·  '
                  '${clockAt(record.start, store.zone)}–'
                  '${end != null
                      ? clockAt(end, store.zone)
                      : record.isPaused
                      ? 'paused'
                      : 'now'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sans(FontSize.caption, color: p.inkSoft),
                ),
              ),
              LiveDuration(
                record: record,
                format: span,
                style: monoSpan(FontSize.caption, color: p.ink),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Time'),
        Glass(
          shape: squircle(30),
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      records.isEmpty
                          ? 'No time recorded'
                          : '${span(total)} in ${plural(records.length, 'record')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(FontSize.label, color: p.ink),
                    ),
                  ),
                  if (!fixed && join == null) timer,
                ],
              ),
              // Side by side the two do not fit after the total.
              if (!fixed && join != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [join, timer],
                  ),
                ),
              if (records.isNotEmpty) const SizedBox(height: 4),
              for (final record in records.take(_listed)) row(record),
              if (records.length > _listed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Text(
                    'And ${records.length - _listed} earlier',
                    style: sans(FontSize.caption, color: p.inkFaint),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
