/// Editing notes, which keep every revision.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

/// Note editor of an item or time record. Each save (Ctrl+S, the button, or
/// leaving the field) is a revision.
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.id,
    required this.note,
    required this.onSave,
  });

  /// Whose note it is, to tell its revisions.
  final String id;
  final String note;

  /// Saves a revision; false means it failed.
  final bool Function(String text) onSave;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _controller = TextEditingController(text: widget.note);
  final _focus = FocusNode();

  /// The saved text the editor content is based on.
  late String _base = widget.note;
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
  void didUpdateWidget(NoteEditor old) {
    super.didUpdateWidget(old);
    // The note changed elsewhere (an older revision was restored, say).
    if (widget.note != _base) {
      _base = widget.note;
      if (_controller.text != _base) _controller.text = _base;
    }
  }

  bool _save() {
    if (!_dirty) return true;
    final text = _controller.text;
    if (!widget.onSave(text)) return false;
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
    final versions = store.noteVersions(widget.id);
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

/// The note of something deleted: what is there stays as it is, and lines can
/// be added at its end. Each addition is a revision.
class NoteAppender extends StatefulWidget {
  const NoteAppender({super.key, required this.note, required this.onSave});

  final String note;

  /// Saves the note with the new lines; false means it failed.
  final bool Function(String text) onSave;

  @override
  State<NoteAppender> createState() => _NoteAppenderState();
}

class _NoteAppenderState extends State<NoteAppender> {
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
    final note = widget.note;
    final between = note.isEmpty || note.endsWith('\n') ? '' : '\n';
    if (!widget.onSave('$note$between$added')) return false;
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
    final note = widget.note;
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
