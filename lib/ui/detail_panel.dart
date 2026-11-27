import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time_input.dart';
import '../data/item.dart';
import 'app_state.dart';
import 'format.dart';
import 'history_list.dart';
import 'item_actions.dart';
import 'pickers.dart';
import 'theme.dart';
import 'widgets.dart';

/// 右侧详情：标题、安排、备注和历史。
class DetailPanel extends StatelessWidget {
  const DetailPanel({super.key, required this.item});

  final Item item;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;

    return Container(
      // 窄窗口下让出一些空间给中间的列表。
      width: MediaQuery.sizeOf(context).width < 1100 ? 320 : 360,
      decoration: BoxDecoration(
        color: p.canvas,
        border: Border(left: BorderSide(color: p.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    store.pathLabel(item.parentId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(12, color: p.inkFaint),
                  ),
                ),
                if (ui.view != MainView.directory)
                  IconAction(
                    icon: Icons.account_tree_outlined,
                    tooltip: '在目录中显示',
                    onTap: () => ui.reveal(item.id),
                  ),
                IconAction(
                  icon: Icons.delete_outline_rounded,
                  tooltip: '删除',
                  onTap: () => deleteItem(context, item),
                ),
                IconAction(
                  icon: Icons.close_rounded,
                  tooltip: '关闭（Esc）',
                  onTap: () => ui.select(null),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              // 切换项目时重建全部输入框。
              key: ValueKey(item.id),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.isFolder)
                      Padding(
                        padding: const EdgeInsets.only(top: 1, right: 8),
                        child: Icon(
                          Icons.folder_rounded,
                          size: 22,
                          color: p.accent,
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: CheckDot(
                          size: 19,
                          done: item.isDone,
                          onTap: () => store.setDone(item.id, !item.isDone),
                        ),
                      ),
                    Expanded(
                      child: CommitField(
                        key: const ValueKey('detail-title'),
                        value: item.title,
                        maxLines: null,
                        style: sans(
                          18,
                          color: p.ink,
                          weight: FontWeight.w600,
                          height: 1.35,
                        ),
                        onCommit: (text) =>
                            text.trim().isEmpty ||
                            store.rename(item.id, text.replaceAll('\n', ' ')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    '创建于 ${stamp(item.createdAt, store.zone, store.today)}',
                    if (item.completedAt != null)
                      '完成于 ${stamp(item.completedAt!, store.zone, store.today)}',
                  ].join('\n'),
                  style: sans(12, color: p.inkFaint, height: 1.6),
                ),
                const SizedBox(height: 16),
                if (!item.isFolder) _ScheduleRows(item: item),
                _Property(
                  icon: Icons.folder_outlined,
                  label: '位置',
                  child: _PropertyButton(
                    text: store.pathLabel(item.parentId),
                    onTap: () => moveItem(context, item),
                  ),
                ),
                const SizedBox(height: 18),
                const _Heading('备注'),
                _NoteEditor(item: item),
                const SizedBox(height: 22),
                const _Heading('历史'),
                HistoryList(item: item),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleRows extends StatelessWidget {
  const _ScheduleRows({required this.item});

  final Item item;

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
          label: '日期',
          child: Row(
            children: [
              Flexible(
                child: _PropertyButton(
                  text: local == null
                      ? '未安排'
                      : '${local.date.month}月${local.date.day}日 '
                            '${weekdayName(local.date)}',
                  muted: local == null,
                  onTap: () async {
                    final date = await pickDate(
                      context,
                      today: store.today,
                      selected: local?.date,
                    );
                    if (date == null) return;
                    // 时间可能刚在别处改过，这里重新读取。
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
              if (local != null)
                IconAction(
                  icon: Icons.close_rounded,
                  tooltip: '取消安排',
                  size: 22,
                  onTap: () => store.setSchedule(item.id, null),
                ),
            ],
          ),
        ),
        if (local != null)
          _Property(
            icon: Icons.schedule_rounded,
            label: '时间',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: CommitField(
                key: const ValueKey('detail-time'),
                value: local.minutes == null ? '' : clock(local.minutes!),
                hint: '全天',
                style: mono(13.5, color: p.ink),
                onCommit: (text) {
                  final minutes = parseTimeOfDay(text);
                  // 无法识别的输入直接还原。
                  if (minutes == null && text.trim().isNotEmpty) return true;
                  return store.setSchedule(
                    item.id,
                    store.scheduleFor(local.date, minutes),
                  );
                },
              ),
            ),
          ),
        if (schedule is Timed && schedule.zone != store.zone.name)
          _Property(
            icon: Icons.public_rounded,
            label: '时区',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '设定于 ${zoneCity(schedule.zone)}',
                style: sans(12.5, color: p.inkSoft),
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
      height: 34,
      child: Row(
        children: [
          Icon(icon, size: 15, color: p.inkFaint),
          const SizedBox(width: 8),
          SizedBox(
            width: 44,
            child: Text(label, style: sans(12.5, color: p.inkSoft)),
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
  final VoidCallback onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: Hoverable(
        onTap: onTap,
        builder: (context, hovered) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: hovered ? p.hover : null,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sans(13.5, color: muted ? p.inkFaint : p.ink),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: sans(
        11.5,
        color: context.palette.inkFaint,
        weight: FontWeight.w600,
        spacing: 1.5,
      ),
    ),
  );
}

/// 备注编辑器。每次保存（Ctrl+S、按钮或离开输入框）形成一个版本。
class _NoteEditor extends StatefulWidget {
  const _NoteEditor({required this.item});

  final Item item;

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final _controller = TextEditingController(text: widget.item.note);
  final _focus = FocusNode();

  /// 编辑器当前内容所基于的已保存版本。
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
    // 备注在别处被改动（例如恢复旧版本）。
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

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.escape): _focus.unfocus,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _focus.hasFocus ? p.canvas : p.rail,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _focus.hasFocus ? p.accent : p.line),
            ),
            child: TextField(
              key: const ValueKey('note'),
              controller: _controller,
              focusNode: _focus,
              minLines: 4,
              maxLines: 14,
              style: sans(13.5, color: p.ink, height: 1.6),
              decoration: bareInput(context, hint: '写点什么…', size: 13.5),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 30,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _dirty
                        ? '未保存 · Ctrl+S'
                        : latest == null
                        ? '每次保存都会保留为一个版本'
                        : '第 ${latest.number} 版 · '
                              '${stamp(latest.event.at, store.zone, store.today)}',
                    style: sans(12, color: _dirty ? p.accent : p.inkFaint),
                  ),
                ),
                if (_dirty)
                  AppButton(
                    label: '保存',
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
