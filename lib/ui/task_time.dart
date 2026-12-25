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
    final active = store.activeRecord;
    final timing = active != null && active.taskIds.contains(item.id);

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
                  '${end == null ? 'now' : clockAt(end, store.zone)}',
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
                  if (!fixed)
                    AppButton(
                      label: timing
                          ? 'Timing now'
                          : active == null
                          ? 'Start timer'
                          : 'Add to timer',
                      icon: timing
                          ? Icons.timer_outlined
                          : active == null
                          ? Icons.play_arrow_rounded
                          : Icons.add_link_rounded,
                      tone: active == null
                          ? ButtonTone.primary
                          : ButtonTone.glass,
                      onTap: () {
                        if (timing) {
                          ui.openRecord(active.id);
                        } else if (active == null) {
                          store.startTimer(tasks: [item.id]);
                        } else {
                          store.linkTask(active.id, item.id);
                        }
                      },
                    ),
                ],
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
