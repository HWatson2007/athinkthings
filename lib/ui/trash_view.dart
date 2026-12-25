import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import '../data/store.dart';
import '../data/time_record.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'item_actions.dart';
import 'theme.dart';
import 'timer.dart';
import 'widgets.dart';

/// Deleted items and time records. Deleting erases no history; they can be
/// restored at any time. Until then, all that can be done to one is adding lines
/// to its note.
class TrashView extends StatelessWidget {
  const TrashView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    // Both kinds together, the latest deleted first.
    final deleted = <({DateTime at, Widget row})>[
      for (final item in store.deletedItems)
        (at: item.deletedAt!, row: _TrashRow(item, key: ValueKey(item.id))),
      for (final record in store.deletedRecords)
        (
          at: record.deletedAt!,
          row: _TrashRecord(record, key: ValueKey(record.id)),
        ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final margin = isCompact(context) ? 16.0 : 28.0;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(margin, 34, margin, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trash',
                    style: sans(
                      FontSize.page,
                      color: p.ink,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Contents and history are kept. Open an item to restore it.',
                    style: sans(FontSize.label, color: p.inkSoft),
                  ),
                ],
              ),
            ),
            Expanded(
              child: deleted.isEmpty
                  ? const EmptyState(
                      icon: Icons.delete_outline_rounded,
                      title: 'Trash is empty',
                      hint:
                          'Deleted tasks, folders and time records appear here',
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        margin,
                        0,
                        margin,
                        24 + barClearance(context),
                      ),
                      itemCount: deleted.length,
                      itemBuilder: (context, i) => deleted[i].row,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrashRow extends StatelessWidget {
  const _TrashRow(this.item, {super.key});

  final Item item;

  Future<void> _menu(BuildContext context, Offset at) async {
    final choice = await showGlassMenu(context, at, [
      (
        value: 'restore',
        icon: Icons.restore_rounded,
        label: 'Restore',
        danger: false,
      ),
    ]);
    if (!context.mounted || choice != 'restore') return;
    restoreItem(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final note = item.note.trim();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TaskCapsule(
        title: item.title,
        struck: item.isDone,
        meta: [
          'Deleted ${stamp(item.deletedAt!, store.zone, store.today, inline: true)}',
          if (item.parentId != null) 'from ${store.pathLabel(item.parentId)}',
          if (note.isNotEmpty) note.split('\n').first,
        ],
        leading: item.isFolder
            ? Padding(
                padding: const EdgeInsets.all(3),
                child: Glass(
                  shape: const CircleBorder(),
                  color: p.toggle,
                  width: 32,
                  height: 32,
                  child: Icon(
                    Icons.folder_rounded,
                    size: 20,
                    color: p.accent.withValues(alpha: 0.85),
                  ),
                ),
              )
            : CheckDot(size: 32, done: item.isDone, onTap: null),
        selected: ui.selectedId == item.id,
        onTap: () => ui.select(item.id),
        onMenu: (details) => _menu(context, details.globalPosition),
      ),
    );
  }
}

class _TrashRecord extends StatelessWidget {
  const _TrashRecord(this.record, {super.key});

  final TimeRecord record;

  Future<void> _menu(BuildContext context, Offset at) async {
    final scope = AppScope.of(context);
    final choice = await showGlassMenu(context, at, [
      (
        value: 'restore',
        icon: Icons.restore_rounded,
        label: 'Restore',
        danger: false,
      ),
    ]);
    if (choice != 'restore' || !scope.ui.drafts.flush()) return;
    scope.store.restoreRecord(record.id);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TaskCapsule(
        title: recordName(store, record),
        struck: false,
        meta: [
          'Deleted ${stamp(record.deletedAt!, store.zone, store.today, inline: true)}',
          '${span(record.active(store.now))} from '
              '${stamp(record.start, store.zone, store.today, inline: true)}',
        ],
        leading: Padding(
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
        selected: ui.selectedId == record.id,
        onTap: () => ui.select(record.id),
        onMenu: (details) => _menu(context, details.globalPosition),
      ),
    );
  }
}
