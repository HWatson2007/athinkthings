import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/data/sync.dart';
import 'package:athinkthings/ui/detail_panel.dart';
import 'package:athinkthings/ui/glass.dart';
import 'package:athinkthings/ui/more_view.dart';
import 'package:athinkthings/ui/sidebar.dart';
import 'package:athinkthings/ui/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// A narrow phone held upright, with Android behaviour (touch, a back button).
const phone = Size(360, 780);

void phoneTest(String description, WidgetTesterCallback body) => testWidgets(
  description,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.android),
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

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  phoneTest('one column with a bar at the bottom', (tester) async {
    await pumpApp(tester, store, size: phone);
    expect(find.byType(PhoneBar), findsOneWidget);
    expect(find.byType(Sidebar), findsNothing);
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);

    await tester.tap(find.text('Directory'));
    await tester.pumpAndSettle();
    expect(find.text('The directory is empty'), findsOneWidget);
    // Folders and tasks are made from the bar, not from buttons on the page.
    expect(find.text('Task'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PhoneBar),
        matching: find.byIcon(Icons.add_rounded),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);
  });

  phoneTest('a task takes the whole width, with its time at the end', (
    tester,
  ) async {
    store.create(
      ItemKind.task,
      'Standup',
      schedule: store.scheduleFor(today, 9 * 60 + 30),
    );
    await pumpApp(tester, store, size: phone);

    final title = tester.getTopLeft(find.text('Standup'));
    final time = tester.getTopRight(find.text('09:30'));
    expect(time.dx, greaterThan(title.dx));
    expect(time.dx, lessThan(phone.width));
    // Nothing is kept free for a time column in front of the capsule.
    final capsule = tester.getRect(
      find
          .ancestor(of: find.text('Standup'), matching: find.byType(Glass))
          .first,
    );
    expect(capsule.left, lessThan(20));
    expect(capsule.right, greaterThan(phone.width - 20));
  });

  phoneTest('the date has the arrows beside it and takes back to today', (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    // No button of its own for today.
    expect(find.widgetWithText(AppButton, 'Today'), findsNothing);
    final date = tester.getCenter(find.text('Friday'));
    expect(date.dx, closeTo(phone.width / 2, 40));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
    }
    expect(find.text('Tuesday'), findsOneWidget);
    await tester.tap(find.text('Back to today'));
    await tester.pumpAndSettle();
    expect(find.text('Friday'), findsOneWidget);
    expect(find.text('Back to today'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Saturday'), findsOneWidget);
    await tester.tap(find.text('Saturday'));
    await tester.pumpAndSettle();
    expect(find.text('Friday'), findsOneWidget);
  });

  phoneTest('a struck-through title is one unbroken line', (tester) async {
    final paid = store.create(
      ItemKind.task,
      '缴纳学费 (15000) paid',
      schedule: AllDay(today),
    )!;
    store.setDone(paid.id, true);
    final long = store.create(
      ItemKind.task,
      '处理好 5th 版本的发布说明，然后给 everyone 发一封很长很长的邮件说明情况并且附上全部的链接和日期',
      schedule: AllDay(today),
    )!;
    store.setDone(long.id, true);
    await pumpApp(tester, store, size: phone);

    int lines(String title) {
      final paint = find
          .descendant(
            of: find.ancestor(
              of: find.text(title),
              matching: find.byType(StruckText),
            ),
            matching: find.byType(CustomPaint),
          )
          .first;
      final box = tester.renderObject<RenderCustomPaint>(paint);
      final recorder = _Counting();
      box.foregroundPainter!.paint(recorder, box.size);
      return recorder.lines;
    }

    expect(lines('缴纳学费 (15000) paid'), 1);
    // Two lines of text, and the line cut short with an ellipsis.
    expect(lines(long.title), 2);
  });

  phoneTest('a landscape phone has the sidebar of a desktop', (tester) async {
    await pumpApp(tester, store, size: const Size(850, 390));
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byType(PhoneBar), findsNothing);
  });

  phoneTest('the details fill the screen and Back closes them', (tester) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    await pumpApp(tester, store, size: phone);

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.byType(DetailPanel), findsOneWidget);
    expect(find.byType(PhoneBar), findsNothing);
    // Within the margin, edge to edge.
    expect(tester.getSize(find.byType(DetailPanel)).width, phone.width);

    await back(tester);
    expect(find.byType(DetailPanel), findsNothing);
    expect(find.byType(PhoneBar), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
  });

  phoneTest('Back goes to the schedule before it leaves the app', (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.tap(find.text('Directory'));
    await tester.pumpAndSettle();
    expect(find.text('The directory is empty'), findsOneWidget);

    await back(tester);
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);
    // On the schedule, Back is left to the system.
    final handled = await tester.binding.handlePopRoute();
    expect(handled, isFalse);
  });

  phoneTest('a long press opens the menu of an item, and nothing drags', (
    tester,
  ) async {
    store.create(ItemKind.folder, 'Work');
    await pumpApp(tester, store, size: phone);
    await tester.tap(find.text('Directory'));
    await tester.pumpAndSettle();
    expect(find.byType(Draggable<String>), findsNothing);

    await tester.longPress(find.text('Work'));
    await tester.pumpAndSettle();
    expect(find.text('New task here'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Move to…'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  Finder inBar(String label) =>
      find.descendant(of: find.byType(PhoneBar), matching: find.text(label));

  /// Whether the bar has [label] as the chosen item.
  bool chosen(WidgetTester tester, String label) => tester
      .widgetList<Semantics>(
        find.descendant(
          of: find.byType(PhoneBar),
          matching: find.byType(Semantics),
        ),
      )
      .any((s) => s.properties.label == label && s.properties.selected == true);

  phoneTest('More is a page with the rest', (tester) async {
    final sync = SyncService(
      store: store,
      storage: storage,
      interval: const Duration(hours: 1),
    );
    addTearDown(sync.dispose);
    await pumpApp(tester, store, size: phone, sync: sync);

    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();
    expect(find.byType(MoreView), findsOneWidget);
    expect(find.byType(Sidebar), findsNothing);
    expect(tester.state<ScaffoldState>(find.byType(Scaffold)).hasDrawer, false);
    expect(chosen(tester, 'More'), isTrue);
    expect(find.text('Not set up'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Shanghai'), findsOneWidget);

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Light'), findsOneWidget);

    // A day chosen in the calendar shows that day.
    await tester.tap(find.text('25').first);
    await tester.pumpAndSettle();
    expect(find.byType(MoreView), findsNothing);
    expect(find.text('Wednesday'), findsOneWidget);
    expect(chosen(tester, 'Schedule'), isTrue);
  });

  phoneTest('the trash is part of More, and Back returns there', (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();

    Future<void> openTrash() async {
      await tester.tap(find.text('Trash'));
      await tester.pumpAndSettle();
      expect(find.text('Trash is empty'), findsOneWidget);
      expect(chosen(tester, 'More'), isTrue);
    }

    await openTrash();
    await back(tester);
    expect(find.byType(MoreView), findsOneWidget);

    await openTrash();
    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();
    expect(find.byType(MoreView), findsOneWidget);

    await back(tester);
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
  });

  phoneTest('a deleted task is added to and restored on a phone', (
    tester,
  ) async {
    final alpha = store.create(ItemKind.task, 'Alpha')!;
    final folder = store.create(ItemKind.folder, 'Old things')!;
    store.delete(alpha.id);
    store.delete(folder.id);
    await pumpApp(tester, store, size: const Size(320, 640));
    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskCapsule), findsNWidgets(2));

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(DetailPanel)).width, 320);
    final added = find.byKey(const ValueKey('note-add'));
    await tester.enterText(added, 'why it went');
    // Back closes the details, keeping what was typed, then leaves the trash.
    await back(tester);
    expect(find.byType(DetailPanel), findsNothing);
    expect(alpha.note, 'why it went');
    expect(find.textContaining('why it went'), findsOneWidget);

    // A folder is held in the same way.
    await tester.tap(find.text('Old things'));
    await tester.pumpAndSettle();
    expect(added, findsOneWidget);
    expect(find.byType(CommitField), findsNothing);
    await back(tester);

    await tester.longPress(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(store.isVisible(alpha), isTrue);
    expect(find.byType(TaskCapsule), findsOneWidget);
    await back(tester);
    expect(find.byType(MoreView), findsOneWidget);
  });

  phoneTest('turning the phone on More shows the schedule, and back', (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(850, 390);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byType(MoreView), findsNothing);
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);

    tester.view.physicalSize = phone;
    await tester.pumpAndSettle();
    expect(find.byType(MoreView), findsOneWidget);
  });

  phoneTest('the More page fits the narrowest phone', (tester) async {
    await pumpApp(tester, store, size: const Size(320, 640));
    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();
    expect(find.byType(MoreView), findsOneWidget);
    // Every entry can be brought above the bar.
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('Appearance')).bottom,
      lessThan(tester.getTopLeft(find.byType(PhoneBar)).dy),
    );
  });

  phoneTest('tasks and folders are made from the Directory item', (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    final directory = find.descendant(
      of: find.byType(PhoneBar),
      matching: find.text('Directory'),
    );
    await tester.tap(directory);
    await tester.pumpAndSettle();
    // Chosen, it opens a menu above itself instead.
    await tester.tap(directory);
    await tester.pumpAndSettle();
    expect(find.text('New folder'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('New task')).dy,
      lessThan(tester.getTopLeft(directory).dy),
    );

    await tester.tap(find.text('New task'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('new-item'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'Buy milk');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(store.visibleItems.single.title, 'Buy milk');
  });

  phoneTest('the field for a new task is in sight above the keyboard', (
    tester,
  ) async {
    for (var i = 0; i < 30; i++) {
      store.create(ItemKind.task, 'Task $i');
    }
    await pumpApp(tester, store, size: phone);
    final directory = find.descendant(
      of: find.byType(PhoneBar),
      matching: find.text('Directory'),
    );
    await tester.tap(directory);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new-item')), findsNothing);

    await tester.tap(directory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New task'));
    await tester.pumpAndSettle();
    // The keyboard comes up a moment after the field.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final field = tester.getRect(find.byKey(const ValueKey('new-item')));
    expect(field.top, greaterThan(0));
    expect(field.bottom, lessThanOrEqualTo(phone.height - 300));
    addTearDown(tester.view.resetViewInsets);
  });

  phoneTest('the bar and the details keep clear of the system buttons', (
    tester,
  ) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    await pumpApp(tester, store, size: phone);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpAndSettle();

    // The page runs to the edge; only the bar is lifted clear.
    final bar = tester.getRect(find.byType(PhoneBar));
    expect(bar.bottom, phone.height);
    expect(
      tester.getRect(find.byType(Glass).last).bottom,
      lessThanOrEqualTo(phone.height - 48),
    );
    expect(find.byType(BackdropFilter), findsWidgets);

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(DetailPanel)).bottom, phone.height - 48);
  });

  phoneTest('the Directory has a button for its options, always at the top', (
    tester,
  ) async {
    for (var i = 0; i < 30; i++) {
      store.create(ItemKind.task, 'Task $i');
    }
    store.setDone(store.children(null).first.id, true);
    await pumpApp(tester, store, size: phone);
    await tester.tap(inBar('Directory'));
    await tester.pumpAndSettle();
    final button = find.byTooltip('Directory options');

    // Before anything is scrolled it is at the right edge.
    expect(tester.getRect(button).right, phone.width - 12);
    expect(tester.getRect(button).bottom, lessThan(80));

    // Scrolled, it stays, to the right of the small title and level with it.
    await tester.drag(find.text('Task 5'), const Offset(0, -300));
    await tester.pumpAndSettle();
    final small = tester.getRect(
      find
          .ancestor(of: find.text('Directory'), matching: find.byType(Glass))
          .first,
    );
    final beside = tester.getRect(button);
    expect(beside.left - small.right, moreOrLessEquals(0, epsilon: 2));
    expect(beside.center.dy, moreOrLessEquals(small.center.dy, epsilon: 1));
    // The two are centred as one; the glass of the button is narrower than what
    // can be touched by 4 on each side. So is the menu.
    expect(
      (small.left + beside.right - 4) / 2,
      moreOrLessEquals(phone.width / 2, epsilon: 1),
    );

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Hide completed tasks')).dx,
      moreOrLessEquals(phone.width / 2, epsilon: 20),
    );
    final entry = find.ancestor(
      of: find.text('Hide completed tasks'),
      matching: find.byType(Glass),
    );
    expect(tester.getCenter(entry.first).dx, phone.width / 2);
    // With as much room before the icon as after the words.
    final row = tester.getRect(entry.first);
    final icon = find.byIcon(Icons.visibility_off_outlined);
    expect(
      tester.getRect(icon).left - row.left,
      moreOrLessEquals(
        row.right - tester.getRect(find.text('Hide completed tasks')).right,
        epsilon: 1,
      ),
    );
    await tester.tap(find.text('Hide completed tasks'));
    await tester.pumpAndSettle();
    expect(store.showDone, isFalse);
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.text('Task 0'), findsNothing);
    expect(find.text('Task 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  phoneTest('the title scrolls away and the list gets the screen', (
    tester,
  ) async {
    for (var i = 0; i < 30; i++) {
      store.create(ItemKind.task, 'Task $i');
    }
    await pumpApp(tester, store, size: phone);
    await tester.tap(
      find.descendant(
        of: find.byType(PhoneBar),
        matching: find.text('Directory'),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.text('Directory').first;
    expect(find.text('Directory'), findsNWidgets(2));

    await tester.drag(find.text('Task 3'), const Offset(0, -300));
    await tester.pumpAndSettle();
    // The big title is gone from the screen; the small one shows at the top.
    expect(tester.getBottomLeft(title).dy, lessThan(80));
    expect(find.byType(PhoneBar), findsOneWidget);
    // The list reaches under the bar, with room to scroll it clear.
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final last = tester.getRect(find.text(store.children(null).last.title));
    expect(last.bottom, lessThan(tester.getTopLeft(find.byType(PhoneBar)).dy));
  });

  phoneTest('dialogs and messages fit a narrow screen', (tester) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    final sync = SyncService(
      store: store,
      storage: storage,
      interval: const Duration(hours: 1),
    );
    addTearDown(sync.dispose);
    await pumpApp(tester, store, size: phone, sync: sync);

    // The sync dialog asks for 540 wide, and has fields for the keyboard.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not set up'));
    await tester.pumpAndSettle();
    final dialog = find.byKey(const ValueKey('sync-address'));
    expect(dialog, findsOneWidget);
    final field = tester.getRect(dialog);
    expect(field.left, greaterThanOrEqualTo(0));
    expect(field.right, lessThanOrEqualTo(phone.width));
    await tester.tapAt(const Offset(2, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync-address')), findsNothing);

    // The page is still behind it.
    expect(find.byType(MoreView), findsOneWidget);
    await tester.tap(inBar('Schedule'));
    await tester.pumpAndSettle();

    // The message after deleting, with Undo.
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    expect(tester.getRect(find.text('Undo')).right, lessThan(phone.width));
  });

  phoneTest(
    'a field in the details keeps its focus when the keyboard comes up',
    (tester) async {
      store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
      await pumpApp(tester, store, size: phone);
      // System buttons below the screen, which the keyboard covers.
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();

      final note = find.byKey(const ValueKey('note'));
      await tester.scrollUntilVisible(
        note,
        120,
        scrollable: find
            .descendant(
              of: find.byType(DetailPanel),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(note);
      await tester.pumpAndSettle();
      EditableText field() => tester.widget<EditableText>(
        find.descendant(of: note, matching: find.byType(EditableText)),
      );
      expect(field().focusNode.hasFocus, isTrue);

      // The keyboard takes the room, and with it the padding for the buttons.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.view.padding = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('note')), findsOneWidget);
      expect(field().focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
    },
  );

  phoneTest('touching elsewhere closes the keyboard, scrolling does not', (
    tester,
  ) async {
    for (var i = 0; i < 20; i++) {
      store.create(ItemKind.task, 'Task $i', schedule: AllDay(today));
    }
    await pumpApp(tester, store, size: phone);
    final field = find.byKey(const ValueKey('quick-add'));
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    // Moving the finger over the list is scrolling.
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    // A tap on the page, which is no field, lets go.
    await tester.tapAt(const Offset(180, 40));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)),
          )
          .focusNode
          .hasFocus,
      isFalse,
    );
  });

  phoneTest('touching elsewhere ends the new item in the directory', (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    final directory = find.descendant(
      of: find.byType(PhoneBar),
      matching: find.text('Directory'),
    );
    await tester.tap(directory);
    await tester.pumpAndSettle();
    await tester.tap(directory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New task'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new-item')), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.enterText(find.byKey(const ValueKey('new-item')), 'Tea');
    await tester.tapAt(const Offset(180, 60));
    await tester.pumpAndSettle();
    // What was typed is kept, and the field is gone with the keyboard.
    expect(store.visibleItems.single.title, 'Tea');
    expect(find.byKey(const ValueKey('new-item')), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  phoneTest('a note is saved when the app goes out of sight', (tester) async {
    store.create(ItemKind.task, 'Alpha', schedule: AllDay(today));
    await pumpApp(tester, store, size: phone);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    final note = find.byKey(const ValueKey('note'));
    await tester.scrollUntilVisible(
      note,
      120,
      scrollable: find
          .descendant(
            of: find.byType(DetailPanel),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(note);
    await tester.enterText(note, 'half a note');
    // The system may end the app from here without telling it.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(store.item(store.visibleItems.single.id)!.note, 'half a note');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  });

  phoneTest('a phone that travels moves the schedule to its new zone', (
    tester,
  ) async {
    var zone = 'Asia/Shanghai';
    await pumpApp(tester, store, size: phone, readSystemZone: () async => zone);
    expect(store.zone.name, 'Asia/Shanghai');

    zone = 'America/New_York';
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(store.zone.name, 'America/New_York');
  });

  phoneTest('the narrowest phone shows the long date whole', (tester) async {
    clock.now = DateTime.utc(2026, 10, 1, 2);
    await pumpApp(tester, store, size: const Size(320, 640));
    await tester.tap(find.byIcon(Icons.chevron_left_rounded).first);
    await tester.pumpAndSettle();
    for (final text in ['Wednesday', 'Yesterday']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }
  });
}

/// A canvas that only counts the lines drawn on it.
class _Counting implements Canvas {
  int lines = 0;

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => lines++;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
