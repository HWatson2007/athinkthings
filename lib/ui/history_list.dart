import 'package:material_ui/material_ui.dart';

import '../core/civil_date.dart';
import '../core/line_diff.dart';
import '../data/event.dart';
import '../data/item.dart';
import '../data/store.dart';
import '../data/time_record.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

/// Every operation on an item or time record, newest first.
class HistoryList extends StatefulWidget {
  const HistoryList({
    super.key,
    required this.id,
    required this.note,
    required this.onRestore,
  });

  final String id;

  /// The note as it is now.
  final String note;

  /// Saves an older revision again; null where the note cannot be replaced.
  final void Function(NoteVersion version)? onRestore;

  @override
  State<HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends State<HistoryList> {
  /// Events whose changes are expanded.
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final events = store.historyOf(widget.id);
    final versions = store.noteVersions(widget.id);
    final byEvent = {for (final v in versions) v.event.id: v};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = events.length - 1; i >= 0; i--)
          _entry(
            store,
            events[i],
            byEvent[events[i].id],
            versions,
            last: i == 0,
          ),
      ],
    );
  }

  Widget _entry(
    Store store,
    LogEvent event,
    NoteVersion? version,
    List<NoteVersion> versions, {
    required bool last,
  }) {
    final p = context.palette;
    final expanded = _open.contains(event.id);
    List<DiffLine>? diff;
    if (version != null) {
      final before = version.number > 1
          ? versions[version.number - 2].text
          : '';
      diff = diffLines(before, version.text);
    }
    final added = diff?.where((l) => l.kind == DiffKind.added).length ?? 0;
    final removed = diff?.where((l) => l.kind == DiffKind.removed).length ?? 0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                const SizedBox(height: 7),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        event.type == EventType.complete ||
                            event.type == EventType.timeStop
                        ? p.accent
                        : p.inkFaint.withValues(alpha: 0.55),
                  ),
                ),
                if (!last)
                  Expanded(child: Container(width: 2, color: p.toggle)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _describe(store, event, version),
                    style: sans(FontSize.label, color: p.ink, height: 1.45),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Tooltip(
                                message:
                                    '${fullStamp(event.at, store.zone)}\n'
                                    'Recorded in time zone: ${event.zone}',
                                child: Text(
                                  stamp(
                                    event.at,
                                    store.zone,
                                    store.today,
                                    seconds: true,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: mono(13.5, color: p.inkFaint),
                                ),
                              ),
                            ),
                            if (version != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                '+$added',
                                style: mono(13.5, color: p.added),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '−$removed',
                                style: mono(13.5, color: p.removed),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (version != null)
                        Hoverable(
                          onTap: () => setState(() {
                            if (!_open.remove(event.id)) _open.add(event.id);
                          }),
                          builder: (context, hovered) => Glass(
                            color: hovered
                                ? p.accentSoft
                                : p.accentSoft.withValues(alpha: 0),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            child: Text(
                              expanded ? 'Hide' : 'View diff',
                              style: sans(FontSize.caption, color: p.accent),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (expanded && diff != null) ...[
                    const SizedBox(height: 8),
                    _DiffBox(diff),
                    if (version!.text != widget.note &&
                        widget.onRestore != null) ...[
                      const SizedBox(height: 8),
                      AppButton(
                        label: 'Restore version ${version.number}',
                        icon: Icons.restore_rounded,
                        onTap: () => _restore(version),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Restoring creates a new revision; the ones in between are kept.
  void _restore(NoteVersion version) {
    final scope = AppScope.of(context);
    // Save what is being edited as a revision first so it is not overwritten.
    if (!scope.ui.drafts.flush()) return;
    widget.onRestore?.call(version);
  }

  String _describe(Store store, LogEvent event, NoteVersion? version) {
    final data = event.data;
    String when(Object? json) {
      final schedule = Schedule.fromJson(json);
      if (schedule == null) return 'not scheduled';
      final local = store.localize(schedule);
      final time = local.minutes == null ? '' : ' ${clock(local.minutes!)}';
      return '${shortDate(local.date, store.today)}$time';
    }

    String folder(Object? id) => store.pathLabel(id is String ? id : null);

    switch (event.type) {
      case EventType.create:
        final what = data['kind'] == ItemKind.folder.name ? 'folder' : 'task';
        final schedule = data['schedule'];
        return schedule == null
            ? 'Created $what'
            : 'Created $what  ·  scheduled: ${when(schedule)}';
      case EventType.rename:
        return 'Renamed: “${data['from']}” → “${data['title']}”';
      case EventType.move:
        return 'Moved: ${folder(data['from'])} → ${folder(data['parent'])}';
      case EventType.schedule:
        if (data['schedule'] == null) {
          return 'Unscheduled (was ${when(data['from'])})';
        }
        if (data['from'] == null) return 'Scheduled: ${when(data['schedule'])}';
        return 'Rescheduled: ${when(data['from'])} → ${when(data['schedule'])}';
      case EventType.complete:
        return 'Marked as done';
      case EventType.reopen:
        return 'Marked as not done';
      case EventType.note || EventType.timeNote:
        final restored = data['restoredFrom'];
        return restored == null
            ? 'Updated note  ·  version ${version?.number}'
            : 'Restored note to version $restored  ·  saved as version ${version?.number}';
      case EventType.delete || EventType.timeDelete:
        return 'Deleted';
      case EventType.restore || EventType.timeRestore:
        return 'Restored';
      default:
        return _describeTime(store, event) ?? event.type;
    }
  }

  /// What an operation on a time record did; null for one not known here.
  String? _describeTime(Store store, LogEvent event) {
    final data = event.data;
    final from = data['from'] is Map ? data['from'] as Map : const {};

    String when(Object? json) {
      final instant = parseInstant(json);
      return instant == null
          ? 'running'
          : stamp(instant, store.zone, store.today, inline: true);
    }

    String time(Object? json) {
      final instant = parseInstant(json);
      return instant == null ? 'now' : clockAt(instant, store.zone);
    }

    String pauses(Object? json) {
      final list = json is List ? json : const [];
      if (list.isEmpty) return 'none';
      return [
        for (final pause in list)
          if (pause is Map) '${time(pause['from'])}–${time(pause['to'])}',
      ].join(', ');
    }

    String task(Object? id) {
      final title = store.item(id is String ? id : null)?.title;
      return title == null ? 'a task' : '“$title”';
    }

    String label(Object? text) => text is String ? ' “$text”' : '';

    switch (event.type) {
      case EventType.timeCreate:
        if (data['end'] == null) return 'Started the timer';
        final start = parseInstant(data['start']);
        final end = parseInstant(data['end']);
        if (start == null || end == null) return 'Added by hand';
        final sameDay =
            CivilDate.of(store.zone.toWall(start)) ==
            CivilDate.of(store.zone.toWall(end));
        return 'Added by hand: ${when(data['start'])} – '
            '${sameDay ? time(data['end']) : when(data['end'])}';
      case EventType.timePause:
        return 'Paused';
      case EventType.timeResume:
        return 'Resumed';
      case EventType.timeStop:
        return 'Finished';
      case EventType.timeReopen:
        return 'Took back the finish';
      case EventType.timeAdjust:
        return [
          if (data.containsKey('start'))
            'Start: ${when(from['start'])} → ${when(data['start'])}',
          if (data.containsKey('end'))
            'End: ${when(from['end'])} → ${when(data['end'])}',
          if (data.containsKey('pauses'))
            'Pauses: ${pauses(from['pauses'])} → ${pauses(data['pauses'])}',
        ].join('\n');
      case EventType.timeMark:
        if (from.isEmpty) return 'Flag at ${time(data['at'])}';
        return 'Changed a flag: ${time(from['at'])}${label(from['label'])} → '
            '${time(data['at'])}${label(data['label'])}';
      case EventType.timeUnmark:
        return 'Removed the flag at ${time(data['at'])}';
      case EventType.timeLink:
        return 'Linked ${task(data['task'])}';
      case EventType.timeUnlink:
        return 'Unlinked ${task(data['task'])}';
      default:
        return null;
    }
  }
}

class _DiffBox extends StatelessWidget {
  const _DiffBox(this.lines);

  final List<DiffLine> lines;

  /// Very long diffs are cut off to keep the UI responsive.
  static const _limit = 200;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipPath(
      clipper: ShapeBorderClipper(shape: squircle(24)),
      child: Container(
        width: double.infinity,
        color: p.well,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final line in lines.take(_limit))
              Container(
                color: switch (line.kind) {
                  DiffKind.added => p.addedSoft,
                  DiffKind.removed => p.removedSoft,
                  DiffKind.same => null,
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                child: Text(
                  '${switch (line.kind) {
                    DiffKind.added => '+',
                    DiffKind.removed => '−',
                    DiffKind.same => ' ',
                  }} ${line.text}',
                  style: sans(
                    FontSize.caption,
                    height: 1.5,
                    color: switch (line.kind) {
                      DiffKind.added => p.added,
                      DiffKind.removed => p.removed,
                      DiffKind.same => p.inkSoft,
                    },
                  ),
                ),
              ),
            if (lines.length > _limit)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Text(
                  'More lines not shown: ${lines.length - _limit}',
                  style: sans(FontSize.caption, color: p.inkFaint),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
