import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'item_actions.dart';
import 'theme.dart';
import 'widgets.dart';

double _indent(BuildContext context) => isCompact(context) ? 20 : 28;
const _rowHeight = 50.0;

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
    final margin = isCompact(context) ? 16.0 : 28.0;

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

    // The whole page scrolls, and folders and tasks are made from the bar.
    if (isCompact(context)) {
      return _PhoneDirectory(folders: folders, open: open, rows: rows);
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(margin, 34, margin, 18),
              // The buttons go below the title when there is no room beside it.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Directory',
                        style: sans(
                          FontSize.page,
                          color: p.ink,
                          weight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${plural(folders, 'folder')}  ·  ${plural(open, 'open task')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(FontSize.label, color: p.inkSoft),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppButton(
                        label: 'Folder',
                        icon: Icons.create_new_folder_outlined,
                        height: 48,
                        onTap: () => ui.startAdding(ItemKind.folder),
                      ),
                      const SizedBox(width: 10),
                      AppButton(
                        label: 'Task',
                        icon: Icons.add_rounded,
                        tone: ButtonTone.primary,
                        height: 48,
                        onTap: () => ui.startAdding(ItemKind.task),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              // Dropping on empty space moves to the root.
              child: _DropZone(
                folderId: null,
                builder: (context, active) => Padding(
                  padding: EdgeInsets.fromLTRB(margin, 0, margin, 24),
                  child: rows.isEmpty
                      ? const EmptyState(
                          icon: Icons.folder_open_rounded,
                          title: 'The directory is empty',
                          hint:
                              'Create a folder to organise, or just add a task',
                        )
                      : Align(
                          alignment: Alignment.topCenter,
                          child: Glass(
                            shape: squircle(40),
                            color: active ? p.accentSoft : p.sheet,
                            padding: const EdgeInsets.all(10),
                            child: ListView(shrinkWrap: true, children: rows),
                          ),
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

/// The directory on a phone: one page that scrolls as a whole, so that the
/// title goes out of the way and the list gets the whole screen. A small title
/// takes its place at the top.
class _PhoneDirectory extends StatefulWidget {
  const _PhoneDirectory({
    required this.folders,
    required this.open,
    required this.rows,
  });

  final int folders;
  final int open;
  final List<Widget> rows;

  @override
  State<_PhoneDirectory> createState() => _PhoneDirectoryState();
}

class _PhoneDirectoryState extends State<_PhoneDirectory> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      children: [
        ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(10, 0, 10, 12 + barClearance(context)),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 22, 10, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Directory',
                    style: sans(30, color: p.ink, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${plural(widget.folders, 'folder')}'
                    '  ·  ${plural(widget.open, 'open task')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(FontSize.label, color: p.inkSoft),
                  ),
                ],
              ),
            ),
            if (widget.rows.isEmpty)
              const SizedBox(
                height: 360,
                child: EmptyState(
                  icon: Icons.folder_open_rounded,
                  title: 'The directory is empty',
                  hint: 'Touch Directory below to add a task or a folder',
                ),
              )
            else
              Glass(
                shape: squircle(32),
                color: p.sheet,
                padding: const EdgeInsets.all(6),
                child: Column(children: widget.rows),
              ),
          ],
        ),
        // Appears as the big title scrolls away.
        Positioned(
          top: 6,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, _) {
                final offset = _scroll.hasClients ? _scroll.offset : 0.0;
                final shown = ((offset - 50) / 40).clamp(0.0, 1.0);
                if (shown == 0) return const SizedBox.shrink();
                return Center(
                  child: Opacity(
                    opacity: shown,
                    child: Glass(
                      color: p.float,
                      liquid: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: Text(
                        'Directory',
                        style: sans(
                          FontSize.label,
                          color: p.ink,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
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
    MenuEntry entry(String value, IconData icon, String label) =>
        (value: value, icon: icon, label: label, danger: value == 'delete');

    final choice = await showGlassMenu(context, at, [
      if (item.isFolder) ...[
        entry('task', Icons.add_task_rounded, 'New task here'),
        entry('folder', Icons.create_new_folder_outlined, 'New folder here'),
        entry('info', Icons.info_outline_rounded, 'Notes and history'),
      ],
      entry('rename', Icons.edit_outlined, 'Rename'),
      entry('move', Icons.drive_file_move_outline, 'Move to…'),
      entry('delete', Icons.delete_outline_rounded, 'Delete'),
    ]);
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

    Widget row(bool hovered, bool dropping) => Glass(
      color: dropping || selected
          ? p.accentSoft
          : hovered
          ? p.glassHover
          : p.glassHover.withValues(alpha: 0),
      height: _rowHeight,
      padding: EdgeInsets.only(left: 10 + depth * _indent(context), right: 12),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: item.isFolder
                ? AnimatedRotation(
                    turns: expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 140),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: p.inkFaint,
                    ),
                  )
                : null,
          ),
          SizedBox(
            width: 32,
            child: item.isFolder
                ? Icon(
                    expanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                    size: 23,
                    color: p.accent.withValues(alpha: 0.85),
                  )
                : Center(
                    child: CheckDot(
                      size: 24,
                      done: item.isDone,
                      onTap: () => store.setDone(item.id, !item.isDone),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: renaming
                ? CommitField(
                    value: item.title,
                    autofocus: true,
                    style: sans(FontSize.body, color: p.ink),
                    onCommit: (text) =>
                        text.trim().isEmpty || store.rename(item.id, text),
                    onDone: ui.stopRenaming,
                  )
                : StruckText(
                    item.title,
                    maxLines: 1,
                    struck: item.isDone,
                    lineColor: p.inkFaint,
                    style: sans(
                      FontSize.body,
                      color: item.isDone ? p.inkFaint : p.ink,
                      weight: item.isFolder ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
          ),
          if (hovered && !renaming) ...[
            if (item.isFolder)
              IconAction(
                icon: Icons.add_rounded,
                tooltip: 'New task here',
                onTap: () => ui.startAdding(ItemKind.task, item.id),
              ),
            Builder(
              builder: (button) => IconAction(
                icon: Icons.more_horiz_rounded,
                tooltip: 'More actions',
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

    // A touch screen would start a drag whenever the list is scrolled; there
    // an item is moved with its menu.
    if (renaming || touchScreen) return tile;
    return Draggable<String>(
      data: item.id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        type: MaterialType.transparency,
        child: Glass(
          color: p.float,
          shadow: p.shadow,
          blur: true,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          child: Text(item.title, style: sans(FontSize.label, color: p.ink)),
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
      return Padding(
        padding: const EdgeInsets.only(left: 10, right: 8),
        child: Text(
          open == 0 ? '' : '$open',
          style: mono(14, color: p.inkFaint),
        ),
      );
    }

    final schedule = item.schedule;
    final local = schedule == null ? null : store.localize(schedule);
    return Padding(
      padding: const EdgeInsets.only(left: 10, right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.note.isNotEmpty) ...[
            Icon(Icons.notes_rounded, size: 18, color: p.inkFaint),
            const SizedBox(width: 10),
          ],
          if (local != null)
            Text(
              '${shortDate(local.date, store.today)}'
              '${local.minutes == null ? '' : ' ${clock(local.minutes!)}'}',
              style: sans(FontSize.caption, color: p.inkSoft),
            ),
        ],
      ),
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

class _NewItemRowState extends State<_NewItemRow> with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Drafts? _drafts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_focusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  /// The keyboard takes room from the list after the field is first shown,
  /// and may have covered it by then.
  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focus.hasFocus) {
        Scrollable.ensureVisible(context, alignment: 0.5);
      }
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
    WidgetsBinding.instance.removeObserver(this);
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
    return Glass(
      color: p.glassHover,
      shadow: p.accent.withValues(alpha: 0.3),
      height: _rowHeight,
      padding: EdgeInsets.only(
        left: 36 + widget.depth * _indent(context),
        right: 12,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Icon(
              folder ? Icons.folder_rounded : Icons.add_circle_rounded,
              size: 23,
              color: folder ? p.accent : p.inkFaint,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _cancel,
              },
              child: TextField(
                onTapOutside: dropFocus,
                key: const ValueKey('new-item'),
                controller: _controller,
                focusNode: _focus,
                style: sans(FontSize.body, color: p.ink),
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
