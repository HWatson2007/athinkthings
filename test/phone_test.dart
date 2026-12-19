import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/data/sync.dart';
import 'package:athinkthings/ui/detail_panel.dart';
import 'package:athinkthings/ui/sidebar.dart';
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
    expect(find.text('Task'), findsOneWidget);

    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);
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

  phoneTest('the menu holds the rest, and closes after a choice', (
    tester,
  ) async {
    final sync = SyncService(
      store: store,
      storage: storage,
      interval: const Duration(hours: 1),
    );
    addTearDown(sync.dispose);
    await pumpApp(tester, store, size: phone, sync: sync);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.text('Not set up'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);

    await tester.tap(find.text('Trash').last);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);
    expect(find.text('Trash is empty'), findsOneWidget);

    // A day chosen in the calendar shows that day.
    await tester.tap(
      find.descendant(of: find.byType(PhoneBar), matching: find.text('Trash')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('25').first);
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);
    expect(find.text('Wednesday'), findsOneWidget);
  });

  phoneTest('Back closes the menu before anything else', (tester) async {
    await pumpApp(tester, store, size: phone);
    await tester.tap(find.text('Directory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);

    await back(tester);
    expect(find.byType(Sidebar), findsNothing);
    // Still where it was; one more Back goes on to the schedule.
    expect(find.text('The directory is empty'), findsOneWidget);
    await back(tester);
    expect(find.text('Nothing scheduled for this day'), findsOneWidget);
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

    // The menu is still open behind it; a tap on the dimmed rest closes it.
    await tester.tapAt(const Offset(340, 400));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);

    // The message after deleting, with Undo.
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    expect(tester.getRect(find.text('Undo')).right, lessThan(phone.width));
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
