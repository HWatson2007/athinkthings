import 'dart:io';
import 'dart:ui';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/storage.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/data/sync.dart';
import 'package:athinkthings/ui/detail_panel.dart';
import 'package:athinkthings/ui/sidebar.dart';
import 'package:athinkthings/ui/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Runs with Linux desktop behaviour (clicking elsewhere unfocuses fields, etc.).
void appTest(String description, WidgetTesterCallback body) => testWidgets(
  description,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.linux),
);

void main() {
  late TestStorage storage;
  late FakeClock clock;
  late Store store;
  final today = CivilDate(2026, 11, 27);

  setUpAll(loadFonts);

  setUp(() {
    storage = TestStorage();
    // 2026-11-27 10:00 in Shanghai.
    clock = FakeClock(DateTime.utc(2026, 11, 27, 2));
    store = makeStore(storage, clock);
  });

  Future<void> submit(WidgetTester tester, Finder field, String text) async {
    await tester.enterText(field, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> shortcut(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    LogicalKeyboardKey modifier = LogicalKeyboardKey.controlLeft,
  }) async {
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
  }

  Item task(String title) =>
      store.visibleItems.singleWhere((i) => i.title == title);

  final quickAdd = find.byKey(const ValueKey('quick-add'));
  final note = find.byKey(const ValueKey('note'));
  final newItem = find.byKey(const ValueKey('new-item'));

  appTest('quick add, consecutive entry, checking off', (tester) async {
    await pumpApp(tester, store);
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);

    await tester.tap(quickAdd);
    await submit(tester, quickAdd, '9:30 Standup');
    // Focus stays in the box after Enter, so typing can continue.
    expect(tester.widget<TextField>(quickAdd).focusNode!.hasFocus, isTrue);
    await submit(tester, quickAdd, 'Groceries');

    expect(store.agenda(today).map((e) => (e.item.title, e.minutes)), [
      ('Groceries', null),
      ('Standup', 570),
    ]);
    expect(find.text('09:30'), findsOneWidget);

    clock.advance(const Duration(hours: 1));
    await tester.tap(find.byType(CheckDot).first);
    await tester.pumpAndSettle();
    expect(task('Groceries').completedAt, clock.now);
    expect(find.textContaining('Done today 11:00'), findsOneWidget);
  });

  appTest('completed tasks can be left out of the Directory', (tester) async {
    final done = store.create(ItemKind.task, 'Old')!;
    store.setDone(done.id, true);
    store.create(ItemKind.task, 'New');
    await pumpApp(tester, store);
    await shortcut(tester, LogicalKeyboardKey.digit2);
    final options = find.byTooltip('Directory options');

    Future<void> choose(String entry) async {
      await tester.tap(options);
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry));
      await tester.pumpAndSettle();
    }

    expect(find.text('Old'), findsOneWidget);
    await choose('Hide completed tasks');
    expect(find.text('Old'), findsNothing);
    expect(find.text('New'), findsOneWidget);
    // It is remembered.
    expect(makeStore(storage, clock).showDone, isFalse);

    // Checking one off takes it off the list, with a way back.
    await tester.tap(find.byType(CheckDot));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsNothing);
    expect(find.text('Everything here is done'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsOneWidget);

    // A new task is still typed below the others.
    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();
    await submit(tester, newItem, 'Typed');
    expect(
      tester.getTopLeft(newItem).dy,
      greaterThan(tester.getTopLeft(find.text('Typed')).dy),
    );

    await choose('Show completed tasks');
    expect(find.text('Old'), findsOneWidget);
    expect(makeStore(storage, clock).showDone, isTrue);
  });

  appTest('a done task sinks, and new ones are typed above it', (tester) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    store.create(ItemKind.task, 'Beta', schedule: AllDay(today));
    await pumpApp(tester, store);
    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    Finder dotOf(Type row, String title) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(row)),
      matching: find.byType(CheckDot),
    );

    await tester.tap(dotOf(TaskCapsule, 'Alpha'));
    await tester.pumpAndSettle();
    expect(top('Beta'), lessThan(top('Alpha')));
    // The row that moved up can be checked in its turn.
    expect(task('Beta').isDone, isFalse);

    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(top('Beta'), lessThan(top('Alpha')));
    await shortcut(tester, LogicalKeyboardKey.keyN);
    expect(tester.getTopLeft(newItem).dy, greaterThan(top('Beta')));
    expect(tester.getTopLeft(newItem).dy, lessThan(top('Alpha')));
    await submit(tester, newItem, 'Gamma');
    expect(top('Gamma'), greaterThan(top('Beta')));
    expect(tester.getTopLeft(newItem).dy, greaterThan(top('Gamma')));
    expect(tester.getTopLeft(newItem).dy, lessThan(top('Alpha')));
  });

  appTest('a row glides when its place changes, not for a new neighbour', (
    tester,
  ) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    store.create(ItemKind.task, 'Beta', schedule: AllDay(today));
    await pumpApp(tester, store);
    double top(String title) => tester.getTopLeft(find.text(title)).dy;

    for (final digit in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
    ]) {
      await shortcut(tester, digit);
      final from = top('Beta');
      store.setDone(task('Alpha').id, true);
      await tester.pump();
      // Nothing has moved yet, and then it is on the way.
      expect(top('Beta'), from);
      await tester.pump(const Duration(milliseconds: 260));
      final between = top('Beta');
      expect(between, lessThan(from));
      await tester.pumpAndSettle();
      expect(top('Beta'), lessThan(between));
      expect(top('Beta'), lessThan(top('Alpha')));
      store.setDone(task('Alpha').id, false);
      await tester.pumpAndSettle();
      expect(top('Beta'), from);
    }

    // A task added above a done one pushes it down at once.
    store.setDone(task('Alpha').id, true);
    await tester.pumpAndSettle();
    final before = top('Alpha');
    store.create(ItemKind.task, 'Gamma');
    await tester.pump();
    final after = top('Alpha');
    expect(after, greaterThan(before));
    await tester.pumpAndSettle();
    expect(top('Alpha'), after);
  });

  appTest('the sidebar entries fade in, and out again', (tester) async {
    // Dark, where the words of the chosen entry differ from the others.
    store.setTheme(ThemeSetting.dark);
    await pumpApp(tester, store);
    Finder entry(String name) =>
        find.descendant(of: find.byType(Sidebar), matching: find.text(name));
    // What the capsule under an entry is filled with at this moment.
    Color fill(String name) {
      final box = find.ancestor(
        of: entry(name),
        matching: find.byType(Container),
      );
      final decoration = tester.widget<Container>(box.first).decoration;
      return (decoration! as ShapeDecoration).color!;
    }

    Color words(String name) => tester.widget<Text>(entry(name)).style!.color!;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(900, 700));
    addTearDown(mouse.removePointer);

    // In and out again, for each of them, also the one at the bottom.
    for (final name in ['Directory', 'Trash']) {
      await mouse.moveTo(tester.getCenter(entry(name)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final coming = fill(name).a;
      await tester.pumpAndSettle();
      final full = fill(name).a;
      expect(coming, inExclusiveRange(0, full), reason: name);

      await mouse.moveTo(const Offset(900, 700));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(fill(name).a, inExclusiveRange(0, full), reason: name);
      await tester.pumpAndSettle();
      expect(fill(name).a, 0, reason: name);
    }

    // A click hands the capsule over: one fades in as the other fades out.
    final chosen = fill('Schedule');
    final dark = words('Schedule');
    final light = words('Directory');
    await tester.tap(entry('Directory'));
    await tester.pump();
    var between = 0;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final name in ['Schedule', 'Directory']) {
        final there = fill(name).a / chosen.a;
        if (there > 0.05 && there < 0.95) between++;
        // The words are dark on a capsule that is mostly there, and light on
        // one that is mostly gone.
        if (there > 0.66) expect(words(name), dark, reason: name);
        if (there < 0.34) expect(words(name), light, reason: name);
        // Never a weight in between: laying out each new one is slow enough
        // to make the fade stutter.
        expect(
          tester.widget<Text>(entry(name)).style!.fontWeight,
          isIn([FontWeight.w400, FontWeight.w600]),
          reason: name,
        );
      }
    }
    expect(between, greaterThan(5));
    await tester.pumpAndSettle();
    expect(fill('Directory'), chosen);
    expect(words('Directory'), dark);
    expect(fill('Schedule').a, 0);
    expect(words('Schedule'), light);
  });

  appTest('notes: each save is a revision, with diff and restore', (
    tester,
  ) async {
    store.create(ItemKind.task, 'Weekly report', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('Weekly report'));
    await tester.pumpAndSettle();

    await tester.enterText(note, 'draft one');
    await tester.pump();
    expect(find.text('Unsaved  ·  Ctrl+S'), findsOneWidget);
    await shortcut(tester, LogicalKeyboardKey.keyS);
    expect(find.textContaining('Version 1  ·'), findsOneWidget);

    clock.advance(const Duration(minutes: 5));
    await tester.enterText(note, 'draft two');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.noteVersions(task('Weekly report').id), hasLength(2));

    // The history is below the fold; the list builds it once scrolled to.
    await tester.drag(
      find.descendant(
        of: find.byType(DetailPanel),
        matching: find.byType(ListView),
      ),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View diff').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('View diff').last);
    await tester.pumpAndSettle();
    // The opened diff pushes its button below the fold.
    await tester.drag(
      find.descendant(
        of: find.byType(DetailPanel),
        matching: find.byType(ListView),
      ),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Restore version 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore version 1'));
    await tester.pumpAndSettle();

    final versions = store.noteVersions(task('Weekly report').id);
    expect(versions.map((v) => v.text), [
      'draft one',
      'draft two',
      'draft one',
    ]);
    expect(versions.last.event.data['restoredFrom'], 1);
    expect(tester.widget<TextField>(note).controller!.text, 'draft one');
  });

  appTest('drafts are saved before leaving a screen or exiting', (
    tester,
  ) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    store.create(ItemKind.task, 'Beta', schedule: AllDay(today));
    await pumpApp(tester, store);

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.enterText(note, 'note for Alpha');
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(task('Alpha').note, 'note for Alpha');
    expect(tester.widget<TextField>(note).controller!.text, '');

    await tester.enterText(note, 'note for Beta');
    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(task('Beta').note, 'note for Beta');

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.enterText(note, 'before exit');
    final response = await tester.binding.handleRequestAppExit();
    expect(response, AppExitResponse.exit);
    expect(task('Alpha').note, 'before exit');
    expect(store.noteVersions(task('Alpha').id), hasLength(2));
  });

  appTest('a failed write keeps the draft, stays put and warns', (
    tester,
  ) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.enterText(note, 'keep me');
    storage.failing = true;
    await shortcut(tester, LogicalKeyboardKey.digit2);

    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(tester.widget<TextField>(note).controller!.text, 'keep me');
    expect(quickAdd, findsOneWidget);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.cancel);

    storage.failing = false;
    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(task('Alpha').note, 'keep me');
  });

  appTest('editing title, time and date', (tester) async {
    store.create(ItemKind.task, 'Old name', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('Old name'));
    await tester.pumpAndSettle();
    final id = task('Old name').id;

    await submit(
      tester,
      find.byKey(const ValueKey('detail-title')),
      'New name',
    );
    expect(store.item(id)!.title, 'New name');

    final time = find.byKey(const ValueKey('detail-time'));
    await submit(tester, time, '1430');
    expect(store.agenda(today).single.minutes, 14 * 60 + 30);
    expect(
      find.descendant(of: time, matching: find.text('14:30')),
      findsOneWidget,
    );

    // Unrecognised input reverts and logs nothing.
    final count = storage.events.length;
    await submit(tester, time, 'noon');
    expect(storage.events, hasLength(count));
    expect(
      find.descendant(of: time, matching: find.text('14:30')),
      findsOneWidget,
    );

    await tester.tap(find.text('Friday, Nov 27'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    expect(store.agenda(today.addDays(1)).single.minutes, 14 * 60 + 30);
  });

  appTest('directory: create, nest, rename, delete and restore', (
    tester,
  ) async {
    await pumpApp(tester, store);
    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(find.text('The directory is empty'), findsOneWidget);

    await tester.tap(find.text('Folder'));
    await tester.pumpAndSettle();
    await submit(tester, newItem, 'Work');
    // Enter on an empty row ends consecutive adding.
    await submit(tester, newItem, '');
    expect(newItem, findsNothing);
    final folder = task('Work');

    Future<void> menu(String title, String action) async {
      await tester.tap(find.text(title).first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await menu('Work', 'New task here');
    await submit(tester, newItem, 'Weekly report');
    await submit(tester, newItem, '');
    expect(task('Weekly report').parentId, folder.id);

    // Children of a collapsed folder are hidden.
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly report'), findsNothing);
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();

    await menu('Weekly report', 'Rename');
    final field = find.descendant(
      of: find.byType(CommitField),
      matching: find.byType(TextField),
    );
    await submit(tester, field, 'Monthly report');
    expect(task('Monthly report').parentId, folder.id);
    expect(find.byType(CommitField), findsNothing);

    await menu('Monthly report', 'Move to…');
    await tester.tap(find.text('Root').last);
    await tester.pumpAndSettle();
    expect(task('Monthly report').parentId, isNull);

    await menu('Work', 'Delete');
    expect(find.text('Work'), findsNothing);
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    await menu('Work', 'Restore');
    expect(store.isVisible(folder), isTrue);
    expect(storage.events.map((e) => e.type), contains(EventType.restore));
  });

  appTest('trash: a deleted task can be read, and only added to', (
    tester,
  ) async {
    final folder = store.create(ItemKind.folder, 'Work')!;
    final report = store.create(
      ItemKind.task,
      'Report',
      parentId: folder.id,
      schedule: store.scheduleFor(today, 570),
    )!;
    store.setNote(report.id, 'first');
    store.delete(report.id);
    await pumpApp(tester, store);
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskCapsule), findsOneWidget);
    expect(find.textContaining('from Work  ·  first'), findsOneWidget);

    // The dot shows the state and checks nothing: touching it opens the item.
    await tester.tap(find.byType(CheckDot));
    await tester.pumpAndSettle();
    expect(report.isDone, isFalse);
    expect(find.byType(DetailPanel), findsOneWidget);

    // Nothing to type into but the new lines, and nothing that changes it.
    expect(find.byType(CommitField), findsNothing);
    expect(note, findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    for (final action in ['Delete', 'Show in directory', 'Unschedule']) {
      expect(find.byTooltip(action), findsNothing, reason: action);
    }
    await tester.tap(find.text('09:30').last);
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    await tester.tap(find.byType(CheckDot).last);
    await tester.pumpAndSettle();
    expect(report.isDone, isFalse);

    final added = find.byKey(const ValueKey('note-add'));
    await tester.enterText(added, 'second\nthird\n\n');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(report.note, 'first\nsecond\nthird');
    expect(tester.widget<TextField>(added).controller!.text, isEmpty);
    expect(store.noteVersions(report.id), hasLength(2));

    // Going back to an older note would take lines away.
    await tester.ensureVisible(find.text('View diff').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('View diff').last);
    await tester.pumpAndSettle();
    expect(find.text('Hide'), findsOneWidget);
    expect(find.textContaining('Restore version'), findsNothing);

    // Lines still in the box are kept by closing.
    await tester.ensureVisible(added);
    await tester.pumpAndSettle();
    await tester.enterText(added, 'fourth');
    await tester.tap(find.byTooltip('Close (Esc)'));
    await tester.pumpAndSettle();
    expect(report.note, 'first\nsecond\nthird\nfourth');

    // Restored, it can be changed again, where it is.
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    await tester.enterText(added, 'fifth');
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(store.isVisible(report), isTrue);
    expect(report.note, endsWith('fourth\nfifth'));
    expect(find.text('Trash is empty'), findsOneWidget);
    expect(note, findsOneWidget);
    expect(find.byTooltip('Delete'), findsOneWidget);
  });

  appTest('trash: a half typed line is not added by leaving the window', (
    tester,
  ) async {
    final item = store.create(ItemKind.task, 'Alpha')!;
    store.delete(item.id);
    await pumpApp(tester, store);
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    final added = find.byKey(const ValueKey('note-add'));
    await tester.tap(added);
    await tester.enterText(added, 'half');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(item.note, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  appTest('directory: drag a task into a folder', (tester) async {
    final folder = store.create(ItemKind.folder, 'Archive')!;
    store.create(ItemKind.task, 'Loose end');
    await pumpApp(tester, store);
    await shortcut(tester, LogicalKeyboardKey.digit2);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Loose end')),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('Archive')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(task('Loose end').parentId, folder.id);
  });

  appTest('switching windows does not commit half-typed fields', (
    tester,
  ) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    final count = storage.events.length;
    final time = find.byKey(const ValueKey('detail-time'));
    final field = find.descendant(of: time, matching: find.byType(TextField));

    Future<void> window(AppLifecycleState state) async {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
    }

    await tester.tap(field);
    await tester.enterText(field, '1');
    await window(AppLifecycleState.inactive);
    expect(storage.events, hasLength(count));
    await window(AppLifecycleState.resumed);
    await submit(tester, field, '15:00');
    expect(store.agenda(today).single.minutes, 15 * 60);
    expect(storage.events, hasLength(count + 1));

    // Notes are the exception: leaving the window saves a revision.
    await tester.tap(note);
    await tester.enterText(note, 'half a note');
    await window(AppLifecycleState.inactive);
    expect(task('Alpha').note, 'half a note');
    await window(AppLifecycleState.resumed);
  });

  appTest('a freshly typed time survives picking a date', (tester) async {
    store.create(
      ItemKind.task,
      'Alpha',
      schedule: store.scheduleFor(today, 9 * 60),
    );
    await pumpApp(tester, store);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    final time = find.byKey(const ValueKey('detail-time'));
    await tester.tap(time);
    await tester.enterText(time, '16:00');
    await tester.tap(find.text('Friday, Nov 27'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    expect(store.agenda(today.addDays(1)).single.minutes, 16 * 60);
  });

  appTest('shortcuts still work after a field loses focus', (tester) async {
    await pumpApp(tester, store);
    await tester.tap(quickAdd);
    await tester.pump();
    // Click on empty space.
    await tester.tapAt(const Offset(900, 700));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(quickAdd).focusNode!.hasFocus, isFalse);

    await shortcut(
      tester,
      LogicalKeyboardKey.arrowRight,
      modifier: LogicalKeyboardKey.altLeft,
    );
    expect(find.text('Tomorrow'), findsOneWidget);
    await shortcut(
      tester,
      LogicalKeyboardKey.keyT,
      modifier: LogicalKeyboardKey.altLeft,
    );
    expect(find.text('Tomorrow'), findsNothing);
    await shortcut(tester, LogicalKeyboardKey.keyN);
    expect(newItem, findsOneWidget);
    // Views can still be switched after Esc closes the new-item row.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(newItem, findsNothing);
    await shortcut(tester, LogicalKeyboardKey.digit1);
    expect(quickAdd, findsOneWidget);
  });

  appTest('choosing a time zone', (tester) async {
    store.create(
      ItemKind.task,
      'Call',
      schedule: store.scheduleFor(today, 9 * 60),
    );
    await pumpApp(tester, store);
    expect(find.text('09:00'), findsOneWidget);

    await tester.tap(find.text('Shanghai'));
    await tester.pumpAndSettle();
    // A city without its own zone finds the zone it belongs to.
    await tester.enterText(find.byType(TextField).last, 'beijing');
    await tester.pumpAndSettle();
    expect(find.text('Asia/Shanghai'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Tokyo');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asia/Tokyo'));
    await tester.pumpAndSettle();

    expect(store.zoneSetting, 'Asia/Tokyo');
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('Tokyo'), findsOneWidget);
  });

  appTest('resizing keeps unsaved note text', (tester) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(note);
    await tester.enterText(note, 'half typed');

    DetailPanel panel() => tester.widget(find.byType(DetailPanel));
    // Only a panel floating over the list blurs what is behind it.
    bool blurs() => tester
        .widget<BackdropFilter>(
          find.descendant(
            of: find.byType(DetailPanel),
            matching: find.byType(BackdropFilter),
          ),
        )
        .enabled;
    expect(panel().floating, isFalse);
    expect(blurs(), isFalse);
    tester.view.physicalSize = const Size(1000, 700);
    await tester.pumpAndSettle();
    expect(panel().floating, isTrue);
    expect(blurs(), isTrue);

    expect(tester.widget<TextField>(note).controller!.text, 'half typed');
    expect(tester.widget<TextField>(note).focusNode!.hasFocus, isTrue);
    expect(task('Alpha').note, isEmpty);
  });

  appTest('long dates are not cut off at minimum size', (tester) async {
    // A Thursday, looking back at "Wednesday, Yesterday" in September.
    clock.now = DateTime.utc(2026, 10, 1, 2);
    for (var i = 0; i < 12; i++) {
      final item = store.create(
        ItemKind.task,
        'Task $i',
        schedule: AllDay(CivilDate(2026, 9, 30)),
      )!;
      store.setNote(item.id, 'note');
    }
    await pumpApp(tester, store, size: const Size(960, 600));
    await shortcut(
      tester,
      LogicalKeyboardKey.arrowLeft,
      modifier: LogicalKeyboardKey.altLeft,
    );
    await tester.tap(find.text('Task 0'));
    await tester.pumpAndSettle();

    for (final text in [
      'Wednesday',
      'Yesterday',
      'September  ·  0 of 12 done',
    ]) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }
    // The history is below the fold; the list builds it once scrolled to.
    await tester.scrollUntilVisible(
      find.text('View diff'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(DetailPanel),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    final stamp = tester.renderObject<RenderParagraph>(
      find.textContaining(RegExp(r'^Today \d\d:\d\d:\d\d$')).first,
    );
    expect(stamp.didExceedMaxLines, isFalse);
  });

  appTest('no overflow at minimum size in dark mode', (tester) async {
    final folder = store.create(
      ItemKind.folder,
      'A rather long folder name ' * 6,
    )!;
    final long = store.create(
      ItemKind.task,
      'A very very long task title ' * 8,
      parentId: folder.id,
      schedule: Timed(DateTime.utc(2026, 11, 27, 1), 'America/Los_Angeles'),
    )!;
    store.setNote(long.id, 'note\n' * 40);
    store.setDone(long.id, true);
    store.setTheme(ThemeSetting.dark);
    await pumpApp(tester, store, size: const Size(960, 600));

    await tester.tap(find.textContaining('A very very').first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await shortcut(tester, LogicalKeyboardKey.digit2);
    await tester.tap(find.textContaining('A very very').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('sync', () {
    const token = 'a-token-for-the-tests-only';

    SyncService makeSync() {
      final sync = SyncService(
        store: store,
        storage: storage,
        interval: const Duration(hours: 1),
        timeout: const Duration(seconds: 2),
      );
      addTearDown(sync.dispose);
      return sync;
    }

    void setUpServer(String url) {
      storage.saveSetting(SettingKey.syncUrl, url);
      storage.saveSetting(SettingKey.syncToken, token);
    }

    appTest('says it is not set up, and checks what is typed', (tester) async {
      final sync = makeSync();
      await pumpApp(tester, store, sync: sync);
      expect(find.text('Not set up'), findsOneWidget);

      await tester.tap(find.text('Not set up'));
      await tester.pumpAndSettle();
      expect(find.text('Server address'), findsOneWidget);
      expect(find.text('Turn off'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('sync-address')),
        'example.com',
      );
      await tester.enterText(find.byKey(const ValueKey('sync-token')), token);
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sync-problem')), findsOneWidget);
      expect(find.textContaining('Enter the address'), findsOneWidget);
      expect(storage.setting(SettingKey.syncUrl), isNull);
      expect(sync.phase, SyncPhase.off);
    });

    appTest('shows the server it is set up with, and turns it off', (
      tester,
    ) async {
      setUpServer('https://sync.example.com');
      final sync = makeSync();
      await pumpApp(tester, store, sync: sync);
      expect(find.text('Synced'), findsOneWidget);

      await tester.tap(find.text('Synced'));
      await tester.pumpAndSettle();
      expect(find.text('Turn off'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'https://sync.example.com'),
        findsOneWidget,
      );

      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(find.text('Not set up'), findsOneWidget);
      expect(find.textContaining('Sync is off'), findsOneWidget);
      expect(storage.setting(SettingKey.syncUrl), isNull);
      expect(storage.setting(SettingKey.syncToken), isNull);
    });

    appTest('says so when the server cannot be reached', (tester) async {
      // Widget tests refuse real connections; this one needs the real thing.
      HttpOverrides.global = null;
      setUpServer('http://127.0.0.1:1');
      final sync = makeSync();
      await pumpApp(tester, store, sync: sync);

      await tester.runAsync(sync.syncNow);
      await tester.pumpAndSettle();
      expect(find.text('Not synced'), findsOneWidget);
      expect(find.text('Could not reach the server.'), findsOneWidget);
    });
  });
}
