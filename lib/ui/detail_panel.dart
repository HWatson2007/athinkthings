import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time_input.dart';
import '../data/item.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'history_list.dart';
import 'item_actions.dart';
import 'pickers.dart';
import 'theme.dart';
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

  static const width = 390.0;
  static const margin = 12.0;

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

    // Over the list, a blur softens what shows through. Beside it, or with the
    // list hidden, only the smooth backdrop is behind, where a blur shows
    // nothing but still takes GPU memory.
    final overList = floating && !fullScreen;
    return Padding(
      padding: fullScreen
          ? const EdgeInsets.all(8)
          : const EdgeInsets.fromLTRB(0, margin, margin, margin),
      child: Glass(
        shape: squircle(40),
        color: overList ? p.float : p.sheet,
        shadow: overList ? p.shadow : null,
        blur: true,
        blurEnabled: overList,
        width: fullScreen ? null : width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 14, 14, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      store.pathLabel(item.parentId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(FontSize.caption, color: p.inkFaint),
                    ),
                  ),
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
                  IconAction(
                    icon: Icons.close_rounded,
                    tooltip: 'Close (Esc)',
                    size: 40,
                    onTap: () => ui.select(null),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                // Rebuild every field when another item is shown.
                key: ValueKey(item.id),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.isFolder)
                          Padding(
                            padding: const EdgeInsets.only(top: 3, right: 12),
                            child: Icon(
                              Icons.folder_rounded,
                              size: 30,
                              color: p.accent,
                            ),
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
                                        store.rename(
                                          item.id,
                                          text.replaceAll('\n', ' '),
                                        ),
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
                      style: sans(
                        FontSize.caption,
                        color: p.inkFaint,
                        height: 1.6,
                      ),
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
                  Glass(
                    shape: squircle(30),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        if (!item.isFolder)
                          _ScheduleRows(item: item, fixed: deleted),
                        _Property(
                          icon: Icons.folder_outlined,
                          label: 'Folder',
                          child: _PropertyButton(
                            text: store.pathLabel(item.parentId),
                            onTap: deleted
                                ? null
                                : () => moveItem(context, item),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SectionLabel('Notes'),
                  if (deleted)
                    _NoteAppender(item: item)
                  else
                    _NoteEditor(item: item),
                  const SectionLabel('History'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: HistoryList(item: item),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
        _Property(
          icon: Icons.event_outlined,
          label: 'Date',
          child: Row(
            children: [
              Flexible(
                child: _PropertyButton(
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
          _Property(
            icon: Icons.schedule_rounded,
            label: 'Time',
            child: _PropertyButton(
              text: local.minutes == null ? 'All day' : clock(local.minutes!),
              onTap: null,
            ),
          ),
        if (local != null && !fixed)
          _Property(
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
          _Property(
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

class _Property extends StatelessWidget {
  const _Property({
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Icon(icon, size: 19, color: p.inkFaint),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: Text(label, style: sans(FontSize.label, color: p.inkSoft)),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _PropertyButton extends StatelessWidget {
  const _PropertyButton({
    required this.text,
    required this.onTap,
    this.muted = false,
  });

  final String text;

  /// Null where the value cannot be changed; it is then plain text.
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: sans(FontSize.label, color: muted ? p.inkFaint : p.ink),
    );
    const inset = EdgeInsets.symmetric(horizontal: 14, vertical: 8);
    return Align(
      alignment: Alignment.centerLeft,
      child: onTap == null
          ? Padding(padding: inset, child: label)
          : Hoverable(
              onTap: onTap,
              builder: (context, hovered) => Glass(
                color: hovered ? p.hover : p.well,
                padding: inset,
                child: label,
              ),
            ),
    );
  }
}

/// Note editor. Each save (Ctrl+S, the button, or leaving the field) is a revision.
class _NoteEditor extends StatefulWidget {
  const _NoteEditor({required this.item});

  final Item item;

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final _controller = TextEditingController(text: widget.item.note);
  final _focus = FocusNode();

  /// The saved text the editor content is based on.
  late String _base = widget.item.note;
  Drafts? _drafts;

  bool get _dirty => _controller.text != _base;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _controller.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts?.remove(_save);
    _drafts = AppScope.of(context).ui.drafts..add(_save);
  }

  @override
  void didUpdateWidget(_NoteEditor old) {
    super.didUpdateWidget(old);
    // The note changed elsewhere (an older revision was restored, say).
    if (widget.item.note != _base) {
      _base = widget.item.note;
      if (_controller.text != _base) _controller.text = _base;
    }
  }

  bool _save() {
    if (!_dirty) return true;
    final text = _controller.text;
    if (!AppScope.of(context).store.setNote(widget.item.id, text)) return false;
    _base = text;
    return true;
  }

  void _focusChanged() {
    if (!_focus.hasFocus && mounted) _save();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _drafts?.remove(_save);
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final versions = store.noteVersions(widget.item.id);
    final latest = versions.isEmpty ? null : versions.last;
    final focused = _focus.hasFocus;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.escape): _focus.unfocus,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Glass(
            shape: squircle(30),
            color: focused ? p.glassHover : p.glass,
            shadow: focused ? p.accent.withValues(alpha: 0.28) : null,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: TextField(
              onTapOutside: dropFocus,
              key: const ValueKey('note'),
              controller: _controller,
              focusNode: _focus,
              minLines: 4,
              maxLines: 14,
              style: sans(FontSize.body, color: p.ink, height: 1.55),
              decoration: bareInput(context, hint: 'Write something…'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _dirty
                        ? 'Unsaved  ·  Ctrl+S'
                        : latest == null
                        ? 'Every save is kept as a version'
                        : 'Version ${latest.number}  ·  '
                              '${stamp(latest.event.at, store.zone, store.today)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(
                      FontSize.caption,
                      color: _dirty ? p.accent : p.inkFaint,
                    ),
                  ),
                ),
                if (_dirty)
                  AppButton(
                    label: 'Save',
                    tone: ButtonTone.primary,
                    onTap: _save,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The note of a deleted item: what is there stays as it is, and lines can be
/// added at its end. Each addition is a revision.
class _NoteAppender extends StatefulWidget {
  const _NoteAppender({required this.item});

  final Item item;

  @override
  State<_NoteAppender> createState() => _NoteAppenderState();
}

class _NoteAppenderState extends State<_NoteAppender> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Drafts? _drafts;

  bool get _dirty => _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _controller.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts?.remove(_save);
    _drafts = AppScope.of(context).ui.drafts..add(_save);
  }

  bool _save() {
    if (!_dirty) return true;
    final added = _controller.text.trimRight();
    final note = widget.item.note;
    final between = note.isEmpty || note.endsWith('\n') ? '' : '\n';
    final store = AppScope.of(context).store;
    if (!store.setNote(widget.item.id, '$note$between$added')) return false;
    _controller.clear();
    return true;
  }

  void _focusChanged() {
    // What was added cannot be taken back, so a line half typed is not added
    // just because the window lost focus.
    if (!_focus.hasFocus && mounted && !windowInactive()) _save();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _drafts?.remove(_save);
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final note = widget.item.note;
    final style = sans(FontSize.body, color: p.ink, height: 1.55);
    const inset = EdgeInsets.symmetric(horizontal: 20, vertical: 16);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.escape): _focus.unfocus,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note.isNotEmpty) ...[
            Glass(
              shape: squircle(30),
              color: p.well,
              padding: inset,
              child: Text(note, style: style),
            ),
            const SizedBox(height: 8),
          ],
          Glass(
            shape: squircle(30),
            color: _focus.hasFocus ? p.glassHover : p.glass,
            shadow: _focus.hasFocus ? p.accent.withValues(alpha: 0.28) : null,
            padding: inset,
            child: TextField(
              onTapOutside: dropFocus,
              key: const ValueKey('note-add'),
              controller: _controller,
              focusNode: _focus,
              minLines: 1,
              maxLines: 8,
              style: style,
              decoration: bareInput(context, hint: 'Add a line…'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    !_dirty
                        ? 'Added to the end of the note'
                        : touchScreen
                        ? 'Not added yet'
                        : 'Not added yet  ·  Ctrl+S',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(
                      FontSize.caption,
                      color: _dirty ? p.accent : p.inkFaint,
                    ),
                  ),
                ),
                if (_dirty)
                  AppButton(
                    label: 'Add',
                    tone: ButtonTone.primary,
                    onTap: _save,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
