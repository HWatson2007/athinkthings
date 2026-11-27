import 'dart:ui';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/ui/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// 按 Linux 桌面的行为运行（点击别处使输入框失焦等）。
void appTest(String description, WidgetTesterCallback body) => testWidgets(
  description,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.linux),
);

void main() {
  late MemorySink sink;
  late FakeClock clock;
  late Store store;
  final today = CivilDate(2026, 11, 27);

  setUpAll(loadFonts);

  setUp(() {
    sink = MemorySink();
    // 上海时间 2026-11-27 10:00。
    clock = FakeClock(DateTime.utc(2026, 11, 27, 2));
    store = makeStore(sink, clock);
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

  appTest('快速添加、连续录入、勾选完成', (tester) async {
    await pumpApp(tester, store);
    expect(find.text('这一天还没有安排'), findsOneWidget);

    await tester.tap(quickAdd);
    await submit(tester, quickAdd, '9:30 晨会');
    // 回车后焦点仍在输入框，直接继续录入。
    expect(tester.widget<TextField>(quickAdd).focusNode!.hasFocus, isTrue);
    await submit(tester, quickAdd, '买菜');

    expect(store.agenda(today).map((e) => (e.item.title, e.minutes)), [
      ('买菜', null),
      ('晨会', 570),
    ]);
    expect(find.text('09:30'), findsOneWidget);

    clock.advance(const Duration(hours: 1));
    await tester.tap(find.byType(CheckDot).first);
    await tester.pumpAndSettle();
    expect(task('买菜').completedAt, clock.now);
    expect(find.textContaining('完成于 今天 11:00'), findsOneWidget);
  });

  appTest('备注：每次保存一个版本，可查看差异并恢复', (tester) async {
    store.create(ItemKind.task, '周报', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('周报'));
    await tester.pumpAndSettle();

    await tester.enterText(note, '第一稿');
    await tester.pump();
    expect(find.text('未保存 · Ctrl+S'), findsOneWidget);
    await shortcut(tester, LogicalKeyboardKey.keyS);
    expect(find.textContaining('第 1 版 ·'), findsOneWidget);

    clock.advance(const Duration(minutes: 5));
    await tester.enterText(note, '第二稿');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.noteVersions(task('周报').id), hasLength(2));

    await tester.ensureVisible(find.text('查看修改').last);
    await tester.tap(find.text('查看修改').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('恢复到第 1 版'));
    await tester.tap(find.text('恢复到第 1 版'));
    await tester.pumpAndSettle();

    final versions = store.noteVersions(task('周报').id);
    expect(versions.map((v) => v.text), ['第一稿', '第二稿', '第一稿']);
    expect(versions.last.event.data['restoredFrom'], 1);
    expect(tester.widget<TextField>(note).controller!.text, '第一稿');
  });

  appTest('离开界面或退出前自动保存草稿', (tester) async {
    store.create(ItemKind.task, '甲', schedule: AllDay(today));
    store.create(ItemKind.task, '乙', schedule: AllDay(today));
    await pumpApp(tester, store);

    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    await tester.enterText(note, '甲的备注');
    await tester.tap(find.text('乙'));
    await tester.pumpAndSettle();
    expect(task('甲').note, '甲的备注');
    expect(tester.widget<TextField>(note).controller!.text, '');

    await tester.enterText(note, '乙的备注');
    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(task('乙').note, '乙的备注');

    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    await tester.enterText(note, '退出前');
    final response = await tester.binding.handleRequestAppExit();
    expect(response, AppExitResponse.exit);
    expect(task('甲').note, '退出前');
    expect(store.noteVersions(task('甲').id), hasLength(2));
  });

  appTest('写入失败时保留草稿、停留原处并提示', (tester) async {
    store.create(ItemKind.task, '甲', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    await tester.enterText(note, '不能丢');
    sink.failing = true;
    await shortcut(tester, LogicalKeyboardKey.digit2);

    expect(find.textContaining('保存失败'), findsOneWidget);
    expect(tester.widget<TextField>(note).controller!.text, '不能丢');
    expect(quickAdd, findsOneWidget);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.cancel);

    sink.failing = false;
    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(task('甲').note, '不能丢');
  });

  appTest('修改标题、时间和日期', (tester) async {
    store.create(ItemKind.task, '原名', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('原名'));
    await tester.pumpAndSettle();
    final id = task('原名').id;

    await submit(tester, find.byKey(const ValueKey('detail-title')), '新名');
    expect(store.item(id)!.title, '新名');

    final time = find.byKey(const ValueKey('detail-time'));
    await submit(tester, time, '1430');
    expect(store.agenda(today).single.minutes, 14 * 60 + 30);
    expect(
      find.descendant(of: time, matching: find.text('14:30')),
      findsOneWidget,
    );

    // 无法识别的输入还原，不写日志。
    final count = sink.events.length;
    await submit(tester, time, '下午');
    expect(sink.events, hasLength(count));
    expect(
      find.descendant(of: time, matching: find.text('14:30')),
      findsOneWidget,
    );

    await tester.tap(find.text('11月27日 星期五'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('明天'));
    await tester.pumpAndSettle();
    expect(store.agenda(today.addDays(1)).single.minutes, 14 * 60 + 30);
  });

  appTest('目录：新建、嵌套、重命名、删除与恢复', (tester) async {
    await pumpApp(tester, store);
    await shortcut(tester, LogicalKeyboardKey.digit2);
    expect(find.text('目录是空的'), findsOneWidget);

    await tester.tap(find.text('文件夹'));
    await tester.pumpAndSettle();
    await submit(tester, newItem, '工作');
    // 空回车结束连续添加。
    await submit(tester, newItem, '');
    expect(newItem, findsNothing);
    final folder = task('工作');

    Future<void> menu(String title, String action) async {
      await tester.tap(find.text(title).first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await menu('工作', '在此新建任务');
    await submit(tester, newItem, '周报');
    await submit(tester, newItem, '');
    expect(task('周报').parentId, folder.id);

    // 折叠后子项不可见。
    await tester.tap(find.text('工作'));
    await tester.pumpAndSettle();
    expect(find.text('周报'), findsNothing);
    await tester.tap(find.text('工作'));
    await tester.pumpAndSettle();

    await menu('周报', '重命名');
    final field = find.descendant(
      of: find.byType(CommitField),
      matching: find.byType(TextField),
    );
    await submit(tester, field, '月报');
    expect(task('月报').parentId, folder.id);
    expect(find.byType(CommitField), findsNothing);

    await menu('月报', '移动到…');
    await tester.tap(find.text('根目录').last);
    await tester.pumpAndSettle();
    expect(task('月报').parentId, isNull);

    await menu('工作', '删除');
    expect(find.text('工作'), findsNothing);
    await tester.tap(find.text('已删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();
    expect(store.isVisible(folder), isTrue);
    expect(sink.events.map((e) => e.type), contains(EventType.restore));
  });

  appTest('目录：拖动任务到文件夹', (tester) async {
    final folder = store.create(ItemKind.folder, '归档')!;
    store.create(ItemKind.task, '散件');
    await pumpApp(tester, store);
    await shortcut(tester, LogicalKeyboardKey.digit2);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('散件')),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('归档')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(task('散件').parentId, folder.id);
  });

  appTest('切换窗口时不提交输入到一半的单行内容', (tester) async {
    store.create(ItemKind.task, '甲', schedule: AllDay(today));
    await pumpApp(tester, store);
    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    final count = sink.events.length;
    final time = find.byKey(const ValueKey('detail-time'));
    final field = find.descendant(of: time, matching: find.byType(TextField));

    Future<void> window(AppLifecycleState state) async {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
    }

    await tester.tap(field);
    await tester.enterText(field, '1');
    await window(AppLifecycleState.inactive);
    expect(sink.events, hasLength(count));
    await window(AppLifecycleState.resumed);
    await submit(tester, field, '15:00');
    expect(store.agenda(today).single.minutes, 15 * 60);
    expect(sink.events, hasLength(count + 1));

    // 备注例外：切走窗口时先存一版。
    await tester.tap(note);
    await tester.enterText(note, '半截备注');
    await window(AppLifecycleState.inactive);
    expect(task('甲').note, '半截备注');
    await window(AppLifecycleState.resumed);
  });

  appTest('改完时间直接点日期，时间不会被旧值覆盖', (tester) async {
    store.create(
      ItemKind.task,
      '甲',
      schedule: store.scheduleFor(today, 9 * 60),
    );
    await pumpApp(tester, store);
    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    final time = find.byKey(const ValueKey('detail-time'));
    await tester.tap(time);
    await tester.enterText(time, '16:00');
    await tester.tap(find.text('11月27日 星期五'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('明天'));
    await tester.pumpAndSettle();
    expect(store.agenda(today.addDays(1)).single.minutes, 16 * 60);
  });

  appTest('输入框失焦后快捷键仍然可用', (tester) async {
    await pumpApp(tester, store);
    await tester.tap(quickAdd);
    await tester.pump();
    // 点击空白处。
    await tester.tapAt(const Offset(900, 700));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(quickAdd).focusNode!.hasFocus, isFalse);

    await shortcut(
      tester,
      LogicalKeyboardKey.arrowRight,
      modifier: LogicalKeyboardKey.altLeft,
    );
    expect(find.text('明天'), findsOneWidget);
    await shortcut(
      tester,
      LogicalKeyboardKey.keyT,
      modifier: LogicalKeyboardKey.altLeft,
    );
    expect(find.text('明天'), findsNothing);
    await shortcut(tester, LogicalKeyboardKey.keyN);
    expect(newItem, findsOneWidget);
    // Esc 关掉新建行之后依然可以切换视图。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(newItem, findsNothing);
    await shortcut(tester, LogicalKeyboardKey.digit1);
    expect(quickAdd, findsOneWidget);
  });

  appTest('手动指定时区', (tester) async {
    store.create(
      ItemKind.task,
      '电话会',
      schedule: store.scheduleFor(today, 9 * 60),
    );
    await pumpApp(tester, store);
    expect(find.text('09:00'), findsOneWidget);

    await tester.tap(find.text('北京 · 上海'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '东京');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asia/Tokyo'));
    await tester.pumpAndSettle();

    expect(store.zoneSetting, 'Asia/Tokyo');
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('东京'), findsOneWidget);
  });

  appTest('最小窗口尺寸与深色外观下布局不溢出', (tester) async {
    final folder = store.create(ItemKind.folder, '很长的文件夹名称' * 6)!;
    final long = store.create(
      ItemKind.task,
      '一条标题非常非常长的安排' * 8,
      parentId: folder.id,
      schedule: Timed(DateTime.utc(2026, 11, 27, 1), 'America/Los_Angeles'),
    )!;
    store.setNote(long.id, '备注\n' * 40);
    store.setDone(long.id, true);
    store.setTheme(ThemeSetting.dark);
    await pumpApp(tester, store, size: const Size(960, 600));

    await tester.tap(find.textContaining('一条标题').first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await shortcut(tester, LogicalKeyboardKey.digit2);
    await tester.tap(find.textContaining('一条标题').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
