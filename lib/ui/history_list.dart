import 'package:material_ui/material_ui.dart';

import '../core/line_diff.dart';
import '../data/event.dart';
import '../data/item.dart';
import '../data/store.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

/// Every operation on an item, newest first.
class HistoryList extends StatefulWidget {
  const HistoryList({super.key, required this.item});

  final Item item;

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
    final events = store.historyOf(widget.item.id);
    final versions = store.noteVersions(widget.item.id);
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
                    color: event.type == EventType.complete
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
                    // Not while deleted: its note can only be added to.
                    if (version!.text != widget.item.note &&
                        store.isVisible(widget.item)) ...[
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
    scope.store.setNote(
      widget.item.id,
      version.text,
      restoredFrom: version.number,
    );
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
      case EventType.note:
        final restored = data['restoredFrom'];
        return restored == null
            ? 'Updated note  ·  version ${version?.number}'
            : 'Restored note to version $restored  ·  saved as version ${version?.number}';
      case EventType.delete:
        return 'Deleted';
      case EventType.restore:
        return 'Restored';
      default:
        return event.type;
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
