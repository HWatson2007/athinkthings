import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/ui/detail_panel.dart';
import 'package:athinkthings/ui/record_panel.dart';
import 'package:athinkthings/ui/sidebar.dart';
import 'package:athinkthings/ui/timer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const phone = Size(360, 780);

void main() {
  late TestStorage storage;
  late FakeClock clock;
  late Store store;
  setUpAll(loadFonts);

  /// 2026-11-27 in Shanghai.
  DateTime at(int hour, [int minute = 0]) =>
      DateTime.utc(2026, 11, 27, hour - 8, minute);

  setUp(() {
    storage = TestStorage();
    clock = FakeClock(at(10));
    store = makeStore(storage, clock);
  });

  void appTest(
    String description,
    WidgetTesterCallback body, {
    TargetPlatform platform = TargetPlatform.linux,
  }) => testWidgets(
    description,
    body,
    variant: TargetPlatformVariant.only(platform),
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  appTest('the card in the sidebar works the timer', (tester) async {
    await pumpApp(tester, store);
    await tap(tester, find.byTooltip('Start the timer'));
    final id = store.activeRecord!.id;

    clock.now = at(10, 5);
    await tap(tester, find.byTooltip('Flag this moment'));
    await tap(tester, find.byTooltip('Pause'));
    expect(store.record(id)!.isPaused, isTrue);
    // A paused record cannot be flagged, and the dead button does nothing else.
    await tap(tester, find.byTooltip('Flag this moment'));
    expect(store.record(id)!.marks, hasLength(1));
    expect(find.byType(RecordPanel), findsNothing);

    clock.now = at(10, 10);
    await tap(tester, find.byTooltip('Resume'));
    clock.now = at(10, 15);
    await tap(tester, find.byTooltip('Finish'));
    expect(store.activeRecord, isNull);
    expect(store.record(id)!.active(clock.now), const Duration(minutes: 10));

    await tap(tester, find.text('Undo'));
    expect(store.activeRecord!.id, id);
  });

  appTest('a record is corrected on its page, and the change is kept', (
    tester,
  ) async {
    final id = store.addRecord(at(9, 5), at(9, 45))!.id;
    await pumpApp(tester, store);
    await tap(tester, find.text('Time records'));
    await tap(tester, find.text('40m'));
    expect(find.byType(RecordPanel), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('record-end')),
        matching: find.byType(EditableText),
      ),
      '9:55',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(store.record(id)!.end, at(9, 55));
    expect(
      store.historyOf(id).last.data['from'],
      containsPair('end', isNotNull),
    );
    // The history is further down the panel.
    await tester.drag(
      find.descendant(
        of: find.byType(RecordPanel),
        matching: find.byType(ListView),
      ),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('End: '), findsOneWidget);
  });

  appTest('a phone has a floating button for the timer', (tester) async {
    await pumpApp(tester, store, size: phone);
    await tap(tester, find.byType(FloatingTimer));
    final id = store.activeRecord!.id;
    expect(find.byTooltip('Finish'), findsOneWidget);

    // Touched elsewhere it folds away, and opens again when touched.
    await tester.tapAt(const Offset(180, 400));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Finish'), findsNothing);
    await tap(tester, find.byType(FloatingTimer));

    clock.now = at(10, 20);
    await tap(tester, find.byTooltip('Finish'));
    expect(store.record(id)!.end, at(10, 20));

    // The page of the records has the timer itself.
    await tap(
      tester,
      find.descendant(of: find.byType(PhoneBar), matching: find.text('Time')),
    );
    expect(find.byType(FloatingTimer), findsNothing);
    expect(find.byType(TimerCard), findsOneWidget);
    expect(find.text('20m'), findsWidgets);
  }, platform: TargetPlatform.android);

  group('a new task on a full page', () {
    Future<void> startAdding(WidgetTester tester) async {
      for (var i = 0; i < 30; i++) {
        store.create(ItemKind.task, 'Task $i');
      }
      await pumpApp(tester, store, size: phone);
      final directory = find.descendant(
        of: find.byType(PhoneBar),
        matching: find.text('Directory'),
      );
      await tap(tester, directory);
      await tap(tester, directory);
      await tap(tester, find.text('New task'));
    }

    final field = find.byKey(const ValueKey('new-item'));

    appTest('can be given up with its button', (tester) async {
      await startAdding(tester);
      await tester.enterText(field, 'Never mind');
      await tap(tester, find.byTooltip('Cancel'));

      expect(field, findsNothing);
      expect(store.visibleItems, hasLength(30));
      expect(find.byType(DetailPanel), findsNothing);
    }, platform: TargetPlatform.android);

    appTest('is let go along with the keyboard', (tester) async {
      await startAdding(tester);
      addTearDown(tester.view.resetViewInsets);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      // Nothing was typed, so the field goes as well.
      expect(field, findsNothing);
      expect(store.visibleItems, hasLength(30));
    }, platform: TargetPlatform.android);
  });
}
