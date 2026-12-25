import 'package:material_ui/material_ui.dart';

import '../core/time_input.dart';
import '../data/item.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'history_list.dart';
import 'item_actions.dart';
import 'notes.dart';
import 'pickers.dart';
import 'side_panel.dart';
import 'theme.dart';
import 'task_time.dart';
import 'widgets.dart';

/// Right-hand panel: title, schedule, note and history. A deleted item is shown
/// as it is, and only its note can be added to.
class DetailPanel extends StatelessWidget {
  const DetailPanel({
    super.key,
    required this.item,
    required this.floating,
    this.fullScreen = false,
  });

  final Item item;

  /// Whether the panel lies over the list rather than beside it.
  final bool floating;

  /// Whether the panel is the whole screen, with the list hidden behind it.
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final deleted = !store.isVisible(item);
    final titleStyle = sans(
      FontSize.heading,
      color: p.ink,
      weight: FontWeight.w600,
      height: 1.3,
    );

    return SidePanel(
      floating: floating,
      fullScreen: fullScreen,
      subject: item.id,
      caption: store.pathLabel(item.parentId),
      actions: [
        if (!deleted && ui.view != MainView.directory)
          IconAction(
            icon: Icons.account_tree_outlined,
            tooltip: 'Show in directory',
            size: 40,
            onTap: () => ui.reveal(item.id),
          ),
        if (!deleted)
          IconAction(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Delete',
            size: 40,
            onTap: () => deleteItem(context, item),
          ),
      ],
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.isFolder)
                Padding(
                  padding: const EdgeInsets.only(top: 3, right: 12),
                  child: Icon(Icons.folder_rounded, size: 30, color: p.accent),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: CheckDot(
                    size: 30,
                    done: item.isDone,
                    onTap: deleted
                        ? null
                        : () => store.setDone(item.id, !item.isDone),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: deleted
                      ? Text(item.title, style: titleStyle)
                      : CommitField(
                          key: const ValueKey('detail-title'),
                          value: item.title,
                          maxLines: null,
                          style: titleStyle,
                          onCommit: (text) =>
                              text.trim().isEmpty ||
                              store.rename(item.id, text.replaceAll('\n', ' ')),
                        ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          child: Text(
            [
              'Created ${stamp(item.createdAt, store.zone, store.today, inline: true)}',
              if (item.completedAt != null)
                'Done ${stamp(item.completedAt!, store.zone, store.today, inline: true)}',
              if (item.deletedAt != null)
                'Deleted ${stamp(item.deletedAt!, store.zone, store.today, inline: true)}',
            ].join('\n'),
            style: sans(FontSize.caption, color: p.inkFaint, height: 1.6),
          ),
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
                  onTap: () => restoreItem(context, item),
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
        PropertyCard(
          children: [
            if (!item.isFolder) _ScheduleRows(item: item, fixed: deleted),
            Property(
              icon: Icons.folder_outlined,
              label: 'Folder',
              child: PropertyButton(
                text: store.pathLabel(item.parentId),
                onTap: deleted ? null : () => moveItem(context, item),
              ),
            ),
          ],
        ),
        const SectionLabel('Notes'),
        if (deleted)
          NoteAppender(
            note: item.note,
            onSave: (text) => store.setNote(item.id, text),
          )
        else
          NoteEditor(
            id: item.id,
            note: item.note,
            onSave: (text) => store.setNote(item.id, text),
          ),
        if (!item.isFolder) TaskTime(item: item, fixed: deleted),
        const SectionLabel('History'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: HistoryList(
            id: item.id,
            note: item.note,
            // Not while deleted: its note can only be added to.
            onRestore: deleted
                ? null
                : (version) => store.setNote(
                    item.id,
                    version.text,
                    restoredFrom: version.number,
                  ),
          ),
        ),
      ],
    );
  }
}

class _ScheduleRows extends StatelessWidget {
  const _ScheduleRows({required this.item, required this.fixed});

  final Item item;

  /// Whether the schedule is only shown.
  final bool fixed;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final schedule = item.schedule;
    final local = schedule == null ? null : store.localize(schedule);

    return Column(
      children: [
        Property(
          icon: Icons.event_outlined,
          label: 'Date',
          child: Row(
            children: [
              Flexible(
                child: PropertyButton(
                  text: local == null
                      ? 'Not scheduled'
                      : longDate(local.date, store.today),
                  muted: local == null,
                  onTap: fixed
                      ? null
                      : () async {
                          final date = await pickDate(
                            context,
                            today: store.today,
                            selected: local?.date,
                          );
                          if (date == null) return;
                          // The time may have just been edited elsewhere, so
                          // read it again.
                          final current = item.schedule;
                          store.setSchedule(
                            item.id,
                            store.scheduleFor(
                              date,
                              current == null
                                  ? null
                                  : store.localize(current).minutes,
                            ),
                          );
                        },
                ),
              ),
              if (local != null && !fixed)
                IconAction(
                  icon: Icons.close_rounded,
                  tooltip: 'Unschedule',
                  size: 30,
                  onTap: () => store.setSchedule(item.id, null),
                ),
            ],
          ),
        ),
        if (local != null && fixed)
          Property(
            icon: Icons.schedule_rounded,
            label: 'Time',
            child: PropertyButton(
              text: local.minutes == null ? 'All day' : clock(local.minutes!),
              onTap: null,
            ),
          ),
        if (local != null && !fixed)
          Property(
            icon: Icons.schedule_rounded,
            label: 'Time',
            child: Align(
              alignment: Alignment.centerLeft,
              child: Glass(
                color: p.well,
                width: 112,
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  child: CommitField(
                    key: const ValueKey('detail-time'),
                    value: local.minutes == null ? '' : clock(local.minutes!),
                    hint: 'All day',
                    style: mono(FontSize.body, color: p.ink),
                    onCommit: (text) {
                      final minutes = parseTimeOfDay(text);
                      // Unrecognised input simply reverts.
                      if (minutes == null && text.trim().isNotEmpty) {
                        return true;
                      }
                      return store.setSchedule(
                        item.id,
                        store.scheduleFor(local.date, minutes),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        if (schedule is Timed && schedule.zone != store.zone.name)
          Property(
            icon: Icons.public_rounded,
            label: 'Zone',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                'Set in ${zoneCity(schedule.zone)}',
                style: sans(FontSize.label, color: p.inkSoft),
              ),
            ),
          ),
      ],
    );
  }
}
