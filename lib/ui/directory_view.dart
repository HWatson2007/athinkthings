import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import 'app_state.dart';
import 'format.dart';
import 'item_actions.dart';
import 'theme.dart';
import 'widgets.dart';

const _indent = 22.0;
const _rowHeight = 38.0;

/// The folder-like hierarchy.
class DirectoryView extends StatelessWidget {
  const DirectoryView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final visible = store.visibleItems.toList();
    final folders = visible.where((i) => i.isFolder).length;
    final open = visible.where((i) => !i.isFolder && !i.isDone).length;

    final rows = <Widget>[];
    void walk(String? parentId, int depth) {
      for (final item in store.children(parentId)) {
        rows.add(_TreeRow(key: ValueKey(item.id), item: item, depth: depth));
        if (item.isFolder && !ui.collapsed.contains(item.id)) {
          walk(item.id, depth + 1);
        }
      }
      final adding = ui.adding;
      if (adding != null && adding.parentId == parentId) {
        rows.add(
          _NewItemRow(
            key: ValueKey(('new', adding.kind, parentId)),
            kind: adding.kind,
            parentId: parentId,
            depth: depth,
          ),
        );
      }
    }

    walk(null, 0);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 36, 32, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Directory',
                          style: sans(
                            28,
                            color: p.ink,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${plural(folders, 'folder')}  ·  ${plural(open, 'open task')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(13, color: p.inkSoft),
                        ),
                      ],
                    ),
                  ),
                  AppButton(
                    label: 'Folder',
                    icon: Icons.create_new_folder_outlined,
                    onTap: () => ui.startAdding(ItemKind.folder),
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: 'Task',
                    icon: Icons.add_rounded,
                    tone: ButtonTone.primary,
                    onTap: () => ui.startAdding(ItemKind.task),
                  ),
                ],
              ),
            ),
            Expanded(
              // Dropping on empty space moves to the root.
              child: _DropZone(
                folderId: null,
                builder: (context, active) => Container(
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: active
                          ? p.accent.withValues(alpha: 0.5)
                          : Colors.transparent,
                    ),
                  ),
                  child: rows.isEmpty
                      ? const EmptyState(
                          icon: Icons.folder_open_rounded,
                          title: 'The directory is empty',
                          hint:
                              'Create a folder to organise, or just add a task',
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          children: rows,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Accepts a dragged item and moves it into [folderId].
class _DropZone extends StatelessWidget {
  const _DropZone({required this.folderId, required this.builder});

  final String? folderId;
  final Widget Function(BuildContext context, bool active) builder;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) {
        final item = store.item(details.data);
        return item != null &&
            item.parentId != folderId &&
            !store.isSameOrInside(folderId, item.id);
      },
      onAcceptWithDetails: (details) => store.move(details.data, folderId),
      builder: (context, candidates, _) =>
          builder(context, candidates.isNotEmpty),
    );
  }
}

class _TreeRow extends StatelessWidget {
  const _TreeRow({super.key, required this.item, required this.depth});

  final Item item;
  final int depth;

  Future<void> _menu(BuildContext context, Offset at) async {
    final ui = AppScope.of(context).ui;
    final size = MediaQuery.sizeOf(context);
    PopupMenuItem<String> entry(String value, IconData icon, String label) {
      final p = context.palette;
      final color = value == 'delete' ? p.danger : p.ink;
      return PopupMenuItem(
        value: value,
        height: 34,
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 10),
            Text(label, style: sans(13.5, color: color)),
          ],
        ),
      );
    }

    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        at.dx,
        at.dy,
        size.width - at.dx,
        size.height - at.dy,
      ),
      items: [
        if (item.isFolder) ...[
          entry('task', Icons.add_task_rounded, 'New task here'),
          entry('folder', Icons.create_new_folder_outlined, 'New folder here'),
          entry('info', Icons.info_outline_rounded, 'Notes and history'),
        ],
        entry('rename', Icons.edit_outlined, 'Rename'),
        entry('move', Icons.drive_file_move_outline, 'Move to…'),
        entry('delete', Icons.delete_outline_rounded, 'Delete'),
      ],
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'task':
        ui.startAdding(ItemKind.task, item.id);
      case 'folder':
        ui.startAdding(ItemKind.folder, item.id);
      case 'info':
        ui.select(item.id);
      case 'rename':
        ui.startRenaming(item.id);
      case 'move':
        await moveItem(context, item);
      case 'delete':
        deleteItem(context, item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final selected = ui.selectedId == item.id;
    final renaming = ui.renamingId == item.id;
    final expanded = !ui.collapsed.contains(item.id);

    Widget row(bool hovered, bool dropping) => Container(
      height: _rowHeight,
      padding: EdgeInsets.only(left: 8 + depth * _indent, right: 8),
      decoration: BoxDecoration(
        color: dropping || selected
            ? p.accentSoft
            : hovered
            ? p.hover
            : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: item.isFolder
                ? AnimatedRotation(
                    turns: expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 140),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: p.inkFaint,
                    ),
                  )
                : null,
          ),
          SizedBox(
            width: 26,
            child: item.isFolder
                ? Icon(
                    expanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                    size: 18,
                    color: p.accent.withValues(alpha: 0.85),
                  )
                : Center(
                    child: CheckDot(
                      size: 16,
                      done: item.isDone,
                      onTap: () => store.setDone(item.id, !item.isDone),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: renaming
                ? CommitField(
                    value: item.title,
                    autofocus: true,
                    style: sans(14, color: p.ink),
                    onCommit: (text) =>
                        text.trim().isEmpty || store.rename(item.id, text),
                    onDone: ui.stopRenaming,
                  )
                : Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        sans(
                          14,
                          color: item.isDone ? p.inkFaint : p.ink,
                          weight: item.isFolder
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ).copyWith(
                          decoration: item.isDone
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: p.inkFaint,
                        ),
                  ),
          ),
          if (hovered && !renaming) ...[
            if (item.isFolder)
              IconAction(
                icon: Icons.add_rounded,
                tooltip: 'New task here',
                size: 26,
                onTap: () => ui.startAdding(ItemKind.task, item.id),
              ),
            Builder(
              builder: (button) => IconAction(
                icon: Icons.more_horiz_rounded,
                tooltip: 'More actions',
                size: 26,
                onTap: () {
                  final box = button.findRenderObject()! as RenderBox;
                  _menu(context, box.localToGlobal(Offset(0, box.size.height)));
                },
              ),
            ),
          ] else
            _Trailing(item),
        ],
      ),
    );

    final tile = _DropZone(
      // Dropping on a task row moves into that task's folder.
      folderId: item.isFolder ? item.id : item.parentId,
      builder: (context, dropping) => Hoverable(
        onTap: () {
          if (item.isFolder) {
            ui.toggleFolder(item.id);
          } else {
            ui.select(item.id);
          }
        },
        onSecondaryTapUp: (details) => _menu(context, details.globalPosition),
        builder: (context, hovered) => row(hovered, dropping && item.isFolder),
      ),
    );

    if (renaming) return tile;
    return Draggable<String>(
      data: item.id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        color: p.raised,
        elevation: 6,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(item.title, style: sans(13, color: p.ink)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: tile,
    );
  }
}

class _Trailing extends StatelessWidget {
  const _Trailing(this.item);

  final Item item;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;

    if (item.isFolder) {
      // Includes unfinished tasks in all subfolders.
      int openIn(String folderId) => store
          .children(folderId)
          .fold(
            0,
            (sum, i) => sum + (i.isFolder ? openIn(i.id) : (i.isDone ? 0 : 1)),
          );
      final open = openIn(item.id);
      return Text(open == 0 ? '' : '$open', style: mono(12, color: p.inkFaint));
    }

    final schedule = item.schedule;
    final local = schedule == null ? null : store.localize(schedule);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (item.note.isNotEmpty) ...[
          Icon(Icons.notes_rounded, size: 14, color: p.inkFaint),
          const SizedBox(width: 8),
        ],
        if (local != null)
          Text(
            '${shortDate(local.date, store.today)}'
            '${local.minutes == null ? '' : ' ${clock(local.minutes!)}'}',
            style: sans(12, color: p.inkSoft),
          ),
      ],
    );
  }
}

/// The input row stays after Enter so items can be added one after another.
class _NewItemRow extends StatefulWidget {
  const _NewItemRow({
    super.key,
    required this.kind,
    required this.parentId,
    required this.depth,
  });

  final ItemKind kind;
  final String? parentId;
  final int depth;

  @override
  State<_NewItemRow> createState() => _NewItemRowState();
}

class _NewItemRowState extends State<_NewItemRow> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Drafts? _drafts;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts?.remove(_create);
    _drafts = AppScope.of(context).ui.drafts..add(_create);
  }

  @override
  void dispose() {
    _drafts?.remove(_create);
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool _create() {
    final title = _controller.text.trim();
    if (title.isEmpty) return true;
    final created = AppScope.of(context).store
        .create(widget.kind, title, parentId: widget.parentId);
    if (created != null) _controller.clear();
    return created != null;
  }

  void _focusChanged() {
    if (_focus.hasFocus || !mounted || windowInactive()) return;
    final ui = AppScope.of(context).ui;
    if (_create()) ui.stopAdding();
  }

  void _cancel() {
    _controller.clear();
    AppScope.of(context).ui.stopAdding();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final folder = widget.kind == ItemKind.folder;
    return Container(
      height: _rowHeight,
      padding: EdgeInsets.only(left: 30 + widget.depth * _indent, right: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.accent),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Icon(
              folder ? Icons.folder_rounded : Icons.circle_outlined,
              size: folder ? 18 : 17,
              color: folder ? p.accent : p.inkFaint,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _cancel,
              },
              child: TextField(
                key: const ValueKey('new-item'),
                controller: _controller,
                focusNode: _focus,
                style: sans(14, color: p.ink),
                decoration: bareInput(
                  context,
                  hint: folder ? 'Folder name' : 'Task name',
                ),
                onEditingComplete: () {
                  if (_controller.text.trim().isEmpty) {
                    _cancel();
                  } else {
                    _create();
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
