/// The timer's controls: the card in the sidebar, the button that floats over a
/// phone's pages, and what they do.
library;

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../data/time_record.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

/// What a record is called: the tasks the time was spent on, else the first
/// line of its note.
String recordName(
  Store store,
  TimeRecord record, {
  String otherwise = 'Time record',
}) {
  final tasks = [for (final id in record.taskIds) ?store.item(id)?.title];
  if (tasks.isNotEmpty) return tasks.join(', ');
  final note = record.note.trim();
  return note.isEmpty ? otherwise : note.split('\n').first;
}

void togglePause(BuildContext context, TimeRecord record) {
  final store = AppScope.of(context).store;
  record.isPaused ? store.resumeTimer(record.id) : store.pauseTimer(record.id);
}

/// Finishing can be taken back, so there is no confirmation.
void finishRecording(BuildContext context, TimeRecord record) {
  final scope = AppScope.of(context);
  final store = scope.store;
  if (!scope.ui.drafts.flush()) return;
  final pausedFrom = record.openPause?.from;
  if (!store.finishTimer(record.id)) return;
  final length = store.record(record.id)!.active(store.now);
  showToast(
    context,
    'Recorded ${span(length)}',
    onUndo: () => store.reopenTimer(record.id, pausedFrom: pausedFrom),
  );
}

/// A flag shows nothing by itself where the timer is, so it is told.
void flagMoment(BuildContext context, TimeRecord record) {
  final store = AppScope.of(context).store;
  final mark = store.markMoment(record.id);
  if (mark == null) return;
  showToast(
    context,
    'Flagged ${clockAt(store.now, store.zone)}',
    onUndo: () => store.removeMark(record.id, mark),
  );
}

void deleteRecord(BuildContext context, TimeRecord record) {
  final scope = AppScope.of(context);
  final store = scope.store;
  if (!scope.ui.drafts.flush()) return;
  if (scope.ui.selectedId == record.id) scope.ui.select(null);
  if (!store.deleteRecord(record.id)) return;
  showToast(
    context,
    'Deleted the time record',
    onUndo: () => store.restoreRecord(record.id),
  );
}

/// A length of time that grows while the timer runs. It rebuilds itself as the
/// seconds go by, so that nothing around it has to.
class LiveDuration extends StatefulWidget {
  const LiveDuration({
    super.key,
    required this.record,
    required this.format,
    required this.style,
  });

  final TimeRecord record;
  final String Function(Duration length) format;
  final TextStyle style;

  @override
  State<LiveDuration> createState() => _LiveDurationState();
}

class _LiveDurationState extends State<LiveDuration> {
  Timer? _next;

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final length = record.active(AppScope.of(context).store.now);
    _next?.cancel();
    if (record.isRunning && !record.isPaused) {
      // Just as the next second is complete.
      const second = Duration.microsecondsPerSecond;
      _next = Timer(
        Duration(microseconds: second - length.inMicroseconds % second),
        () => setState(() {}),
      );
    }
    return Text(widget.format(length), maxLines: 1, style: widget.style);
  }
}

/// A round button of the timer.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.primary = false,
    this.size = 40,
  });

  final IconData icon;
  final String tooltip;

  final VoidCallback onTap;

  /// Whether it is the thing most likely wanted.
  final bool primary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Hoverable(
          onTap: onTap,
          focusShape: const CircleBorder(),
          builder: (context, hovered) => Glass(
            shape: const CircleBorder(),
            width: size,
            height: size,
            color: primary
                ? (hovered ? p.accent.withValues(alpha: 0.86) : p.accent)
                : (hovered ? p.glassHover : p.toggle),
            child: Icon(
              icon,
              size: size * 0.55,
              color: primary ? p.onAccent : p.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Pause or go on; then flag this moment, or, on a paused record, which cannot
/// be flagged, start another one.
List<Widget> _controls(BuildContext context, TimeRecord record, double gap) {
  final store = AppScope.of(context).store;
  final paused = record.isPaused;
  return [
    RoundButton(
      icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
      tooltip: paused ? 'Resume' : 'Pause',
      onTap: () => togglePause(context, record),
    ),
    SizedBox(width: gap),
    paused
        ? RoundButton(
            icon: Icons.add_rounded,
            tooltip: 'Start another timer',
            onTap: () => store.startTimer(),
          )
        : RoundButton(
            icon: Icons.flag_outlined,
            tooltip: 'Flag this moment',
            onTap: () => flagMoment(context, record),
          ),
  ];
}

/// The running time over a word about it, with the number of records that wait
/// [unlisted] beside it.
Widget _reading(
  BuildContext context,
  Store store,
  TimeRecord record, {
  int unlisted = 0,
}) {
  final p = context.palette;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            LiveDuration(
              record: record,
              format: stopwatch,
              style: mono(18, color: p.ink, weight: FontWeight.w600),
            ),
            if (unlisted > 0) ...[
              const SizedBox(width: 6),
              Text('+$unlisted', style: sans(13, color: p.inkFaint)),
            ],
          ],
        ),
      ),
      Text(
        recordName(
          store,
          record,
          otherwise: record.isPaused ? 'Paused' : 'Recording',
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: sans(13, color: record.isPaused ? p.accent : p.inkFaint),
      ),
    ],
  );
}

/// A record that waits behind the one the controls act on: what it is, how long
/// it has, and a button to go back to it.
class _WaitingRow extends StatelessWidget {
  _WaitingRow({required this.record, required this.onOpen})
    : super(key: ValueKey(record.id));

  final TimeRecord record;
  final VoidCallback onOpen;

  static const height = 40.0;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    return Hoverable(
      onTap: onOpen,
      builder: (context, hovered) => Glass(
        color: hovered ? p.hover : p.hover.withValues(alpha: 0),
        height: height,
        padding: const EdgeInsets.only(left: 4, right: 10),
        child: Row(
          children: [
            // Two devices may have left more than one being measured.
            RoundButton(
              icon: record.isPaused
                  ? Icons.play_arrow_rounded
                  : Icons.pause_rounded,
              tooltip: record.isPaused ? 'Switch to this' : 'Pause this',
              size: 32,
              onTap: () => togglePause(context, record),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                recordName(
                  store,
                  record,
                  otherwise: 'From ${clockAt(record.start, store.zone)}',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sans(FontSize.caption, color: p.inkSoft),
              ),
            ),
            const SizedBox(width: 8),
            LiveDuration(
              record: record,
              format: span,
              style: monoSpan(FontSize.caption, color: p.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

/// The waiting records, as many as [listed], and a way to the rest of them.
List<Widget> _waitingRows(
  BuildContext context,
  List<TimeRecord> waiting, {
  required int listed,
  required ValueChanged<TimeRecord?> onOpen,
}) {
  final p = context.palette;
  return [
    for (final record in waiting.take(listed))
      _WaitingRow(record: record, onOpen: () => onOpen(record)),
    if (waiting.length > listed)
      Hoverable(
        onTap: () => onOpen(null),
        builder: (context, hovered) => Glass(
          color: hovered ? p.hover : p.hover.withValues(alpha: 0),
          height: _moreHeight,
          child: Center(
            child: Text(
              '${waiting.length - listed} more paused',
              style: sans(FontSize.caption, color: p.inkFaint),
            ),
          ),
        ),
      ),
  ];
}

const _moreHeight = 28.0;

/// Starts the timer, or shows and works the running one, with the paused ones
/// under it. Touching it elsewhere than on a button leads to the records.
class TimerCard extends StatelessWidget {
  const TimerCard({
    super.key,
    required this.onOpen,
    this.selected = false,
    this.listed = 2,
  });

  /// Leads to a record, or, given null, to the records.
  final ValueChanged<TimeRecord?> onOpen;

  /// Whether the page it leads to is shown.
  final bool selected;

  /// The most waiting records shown; with none, only their number is.
  final int listed;

  static const _main = 64.0;
  static const _foot = 6.0;

  /// The height of the card when [waiting] records are behind the current one.
  static double heightFor(int waiting, {int listed = 2}) =>
      waiting <= 0 || listed == 0
      ? _main
      : _main +
            min(waiting, listed) * _WaitingRow.height +
            (waiting > listed ? _moreHeight : 0) +
            _foot;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final records = store.runningRecords;
    final record = records.firstOrNull;
    final waiting = records.skip(1).toList();
    final shown = listed == 0 ? const <TimeRecord>[] : waiting;

    final row = Row(
      children: record == null
          ? [
              RoundButton(
                icon: Icons.play_arrow_rounded,
                tooltip: 'Start the timer',
                primary: true,
                size: 48,
                onTap: () => store.startTimer(),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      clockAt(store.now, store.zone),
                      style: mono(20, color: p.ink, weight: FontWeight.w600),
                    ),
                    Text(
                      'Time records',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(13, color: p.inkFaint),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.inkFaint),
              const SizedBox(width: 4),
            ]
          : [
              ..._controls(context, record, 4),
              const SizedBox(width: 10),
              Expanded(
                child: _reading(
                  context,
                  store,
                  record,
                  unlisted: waiting.length - shown.length,
                ),
              ),
              const SizedBox(width: 4),
              RoundButton(
                icon: Icons.check_rounded,
                tooltip: 'Finish',
                primary: true,
                onTap: () => finishRecording(context, record),
              ),
            ],
    );

    return Hoverable(
      onTap: () => onOpen(record),
      builder: (context, hovered) => Glass(
        shape: shown.isEmpty ? capsule : squircle(32),
        color: selected
            ? Color.alphaBlend(p.accentSoft, p.glass)
            : hovered
            ? p.glassHover
            : p.glass,
        // The height comes from the rows: given one of its own, the card would
        // grow into it gradually, too small for them until it got there.
        padding: EdgeInsets.fromLTRB(8, 0, 8, shown.isEmpty ? 0 : _foot),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: _main, child: row),
            ..._waitingRows(context, shown, listed: listed, onOpen: onOpen),
          ],
        ),
      ),
    );
  }
}

/// The timer over the pages of a phone, which have no sidebar: a button to
/// start it, then a small reading of it that opens into its controls.
class FloatingTimer extends StatefulWidget {
  const FloatingTimer({super.key});

  /// The room it takes above the bar.
  static const space = 64.0;

  @override
  State<FloatingTimer> createState() => _FloatingTimerState();
}

class _FloatingTimerState extends State<FloatingTimer> {
  bool _open = false;

  /// The most waiting records shown.
  static const _listed = 3;

  Widget _surface({
    required Widget child,
    double? height,
    ShapeBorder shape = capsule,
    double? width,
    EdgeInsets? padding,
  }) {
    final p = context.palette;
    return Glass(
      shape: shape,
      color: p.float,
      shadow: p.shadow,
      liquid: true,
      width: width,
      height: height,
      padding: padding,
      child: child,
    );
  }

  Widget _button({
    required String label,
    required VoidCallback onTap,
    required Widget child,
  }) => Semantics(
    button: true,
    label: label,
    child: Hoverable(onTap: onTap, builder: (context, _) => child),
  );

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final p = context.palette;
    final records = store.runningRecords;
    final record = records.firstOrNull;
    final waiting = records.skip(1).toList();

    void open(TimeRecord? other) {
      setState(() => _open = false);
      other == null ? scope.ui.showTime() : scope.ui.openRecord(other.id);
    }

    final Widget shown;
    if (record == null) {
      shown = _button(
        label: 'Start the timer',
        onTap: () {
          if (store.startTimer() != null) setState(() => _open = true);
        },
        child: _surface(
          shape: const CircleBorder(),
          width: 56,
          height: 56,
          child: Icon(Icons.play_arrow_rounded, size: 30, color: p.accent),
        ),
      );
    } else if (!_open) {
      shown = _button(
        label: 'Timer controls',
        onTap: () => setState(() => _open = true),
        child: _surface(
          height: 48,
          padding: const EdgeInsets.fromLTRB(16, 0, 18, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                record.isPaused
                    ? Icons.pause_rounded
                    : Icons.fiber_manual_record_rounded,
                size: record.isPaused ? 20 : 14,
                color: p.accent,
              ),
              const SizedBox(width: 10),
              LiveDuration(
                record: record,
                format: stopwatch,
                style: mono(
                  FontSize.body,
                  color: p.ink,
                  weight: FontWeight.w600,
                ),
              ),
              if (waiting.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  '+${waiting.length}',
                  style: sans(FontSize.caption, color: p.inkFaint),
                ),
              ],
            ],
          ),
        ),
      );
    } else {
      final controls = _surface(
        height: 64,
        width: 272,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            ..._controls(context, record, 8),
            const SizedBox(width: 14),
            Expanded(
              child: _button(
                label: 'Open the time record',
                onTap: () => open(record),
                child: SizedBox(
                  height: 48,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _reading(context, store, record),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            RoundButton(
              icon: Icons.check_rounded,
              tooltip: 'Finish',
              primary: true,
              size: 48,
              onTap: () {
                setState(() => _open = false);
                finishRecording(context, record);
              },
            ),
          ],
        ),
      );
      shown = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (waiting.isNotEmpty) ...[
            _surface(
              shape: squircle(32),
              width: 272,
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _waitingRows(
                  context,
                  waiting,
                  listed: _listed,
                  onOpen: open,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          controls,
        ],
      );
    }

    return TapRegion(
      onTapOutside: (_) {
        if (_open) setState(() => _open = false);
      },
      child: shown,
    );
  }
}
