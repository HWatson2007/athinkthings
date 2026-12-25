// Liquid glass on Android: mostly the drop that slides between the items of the
// bar at the bottom of a phone.
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/ui/glass.dart';
import 'package:athinkthings/ui/liquid.dart';
import 'package:athinkthings/ui/more_view.dart';
import 'package:athinkthings/ui/sidebar.dart';
import 'package:athinkthings/ui/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  onPlatform('the drop goes to More and stays', TargetPlatform.android, (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.pumpAndSettle();
    final to = tester.getCenter(item('More')).dx;
    await tester.tap(item('More'));
    await tester.pumpAndSettle();
    expect(find.byType(MoreView), findsOneWidget);
    expect(dropAt(tester), moreOrLessEquals(to, epsilon: 0.5));
    expect(drop(tester), 0);
    expect(chosen(tester, 'More'), isTrue);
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

  // A phone may have a mouse and a keyboard too, and a desktop window may be as
  // narrow as a phone.
  final both = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.linux,
  });

  onPlatform('a mouse over an item of the bar is shown', TargetPlatform.linux, (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    Color fill() {
      final glass = find.ancestor(
        of: item('Directory'),
        matching: find.byType(Glass),
      );
      return tester.widget<Glass>(glass.first).color!;
    }

    expect(fill().a, 0);
    await mouse.moveTo(tester.getCenter(item('Directory')));
    await tester.pumpAndSettle();
    expect(fill().a, greaterThan(0));
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
  });

  testWidgets('the bar can be used from the keyboard', variant: both, (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    bool focused(String label) =>
        Focus.of(tester.element(item(label))).hasPrimaryFocus;
    for (var i = 0; i < 40 && !focused('Directory'); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focused('Directory'), isTrue, reason: 'Tab reaches it');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen(tester, 'Directory'), isTrue);
    // Chosen, it makes something new, as when touched again.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('New folder'), findsOneWidget);
  });

  testWidgets('another mouse button chooses nothing', variant: both, (
    tester,
  ) async {
    await pumpApp(tester, store, size: phone);
    await tester.tap(
      item('Directory'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(chosen(tester, 'Schedule'), isTrue);
  });

  onPlatform(
    'the top of the directory is blurred once it scrolls',
    TargetPlatform.android,
    (tester) async {
      for (var i = 0; i < 30; i++) {
        store.create(ItemKind.task, 'Task $i');
      }
      // A status bar, as on a phone.
      tester.view.padding = const FakeViewPadding(top: 32);
      await pumpApp(tester, store, size: phone);
      await tester.tap(item('Directory'));
      await tester.pumpAndSettle();
      final top = find.byType(LiquidTop);
      final blur = find.descendant(
        of: top,
        matching: find.byWidgetPredicate(
          (w) => w is GlassSurface && w.fade != null,
        ),
      );
      expect(blur, findsNothing);
      // The page reaches under the status bar, with its title below it.
      expect(tester.getTopLeft(find.byType(PhonePage)).dy, 0);
      expect(tester.getTopLeft(find.text('Directory').first).dy, 32 + 22);

      await tester.drag(find.byType(PhonePage), const Offset(0, -300));
      await tester.pumpAndSettle();
      final capsule = find.descendant(of: top, matching: find.byType(Glass));
      expect(tester.getRect(blur).top, 0);
      expect(tester.getRect(blur).width, phone.width);
      expect(tester.getRect(blur).bottom, tester.getRect(capsule).bottom + 12);

      // The other pages stay below the status bar.
      await tester.tap(item('More'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(PhonePage)).dy, 32);
      expect(find.byType(LiquidTop), findsNothing);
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
    // Its window has a drawer for the rest, not the phone's page.
    await tester.tap(item('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byType(MoreView), findsNothing);
  });
}
