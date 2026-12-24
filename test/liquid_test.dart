// Liquid glass on Android: mostly the drop that slides between the items of the
// bar at the bottom of a phone.
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/ui/sidebar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g1455/g1455.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const phone = Size(360, 780);

void main() {
  late Store store;

  setUpAll(loadFonts);
  setUp(() {
    final storage = TestStorage();
    store = makeStore(storage, FakeClock(DateTime.utc(2026, 11, 27, 2)));
  });

  void onPlatform(
    String description,
    TargetPlatform platform,
    Future<void> Function(WidgetTester) body,
  ) => testWidgets(
    description,
    body,
    variant: TargetPlatformVariant.only(platform),
  );

  Finder inBar(Finder finder) =>
      find.descendant(of: find.byType(PhoneBar), matching: finder);
  Finder item(String label) => inBar(find.text(label));
  bool chosen(WidgetTester tester, String label) => tester
      .widgetList<Semantics>(inBar(find.byType(Semantics)))
      .any((s) => s.properties.label == label && s.properties.selected == true);

  /// How far the drop has lifted, 0 when it rests.
  double drop(WidgetTester tester) => tester
      .widgetList<GlassSurface>(inBar(find.byType(GlassSurface)))
      .last
      .materialize;

  /// Where the middle of the drop is.
  double dropAt(WidgetTester tester) =>
      tester.getCenter(inBar(find.byType(GlassSurface)).last).dx;

  Future<void> run(WidgetTester tester, int milliseconds) async {
    for (var i = 0; i < milliseconds; i += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  onPlatform(
    'a touch lifts the drop, which slides over and settles',
    TargetPlatform.android,
    (tester) async {
      await pumpApp(tester, store, size: phone);
      await tester.pumpAndSettle();
      expect(drop(tester), 0);
      final from = dropAt(tester);
      final to = tester.getCenter(item('Directory')).dx;

      await tester.tap(item('Directory'));
      await run(tester, 100);
      expect(drop(tester), greaterThan(0.5));
      expect(dropAt(tester), inExclusiveRange(from, to));

      await tester.pumpAndSettle();
      expect(drop(tester), 0);
      expect(dropAt(tester), moreOrLessEquals(to, epsilon: 0.5));
      expect(chosen(tester, 'Directory'), isTrue);
    },
  );

  onPlatform(
    'the drop can be dragged to another item',
    TargetPlatform.android,
    (tester) async {
      await pumpApp(tester, store, size: phone);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(item('Schedule')),
      );
      final to = tester.getCenter(item('Directory'));
      await gesture.moveTo(to, timeStamp: const Duration(milliseconds: 500));
      await run(tester, 300);
      expect(drop(tester), greaterThan(0.9), reason: 'held, it stays up');
      expect(dropAt(tester), moreOrLessEquals(to.dx, epsilon: 0.5));
      expect(chosen(tester, 'Directory'), isFalse);

      await gesture.up(timeStamp: const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(chosen(tester, 'Directory'), isTrue);
      expect(drop(tester), 0);
    },
  );

  onPlatform('the drop visits More and comes back', TargetPlatform.android, (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.pumpAndSettle();
    final from = dropAt(tester);
    await tester.tap(item('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);
    expect(dropAt(tester), moreOrLessEquals(from, epsilon: 0.5));
    expect(drop(tester), 0);
    expect(chosen(tester, 'Schedule'), isTrue);
  });

  onPlatform(
    'a touch let go away from the bar chooses nothing',
    TargetPlatform.android,
    (tester) async {
      await pumpApp(tester, store, size: phone);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(item('Directory')),
      );
      await gesture.moveBy(const Offset(0, -200));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(chosen(tester, 'Schedule'), isTrue);
      expect(drop(tester), 0);
    },
  );

  onPlatform(
    'a text field over glass does not keep the screen drawing',
    TargetPlatform.android,
    (tester) async {
      await pumpApp(tester, store, size: phone);
      await tester.tap(item('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shanghai'));
      await tester.pumpAndSettle();
      // Typing and then touching the text brings up the cursor's handle.
      final field = find.byType(TextField).last;
      await tester.enterText(field, 'Tokyo');
      await tester.tapAt(tester.getTopLeft(field) + const Offset(60, 24));
      // Times out if each frame records the glass again and asks for the next.
      await tester.pumpAndSettle();
      expect(find.byType(CompositedTransformFollower), findsWidgets);
    },
  );

  onPlatform('the desktop keeps the plain bar', TargetPlatform.linux, (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.pumpAndSettle();
    expect(find.byType(GlassHost), findsNothing);
    expect(find.byType(GlassSurface), findsNothing);
    await tester.tap(item('Directory'));
    await tester.pump();
    expect(chosen(tester, 'Directory'), isTrue);
  });
}
