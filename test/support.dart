import 'dart:io';

import 'package:athinkthings/core/timezone.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/journal.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/ui/app.dart';
import 'package:athinkthings/ui/fonts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class MemorySink implements EventSink {
  final events = <LogEvent>[];
  bool failing = false;

  @override
  void append(LogEvent event) {
    if (failing) throw const FileSystemException('磁盘已满');
    events.add(event);
  }
}

/// 可手动拨动的时钟。
class FakeClock {
  FakeClock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration by) => now = now.add(by);
}

/// 加载系统字体，使测试里的排版与真实运行接近；缺字体时静默跳过。
Future<void> loadFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var found = false;
    for (final path in paths) {
      final file = File(path);
      if (!file.existsSync()) continue;
      found = true;
      loader.addFont(file.readAsBytes().then(ByteData.sublistView));
    }
    if (found) await loader.load();
  }

  await loadUiFonts();
  // 测试引擎没有系统字体回退，中文字体和图标字体需要另外加载。
  const noto = '/usr/share/fonts/opentype/noto';
  await load('Noto Sans CJK SC', [
    '$noto/NotoSansCJK-Regular.ttc',
    '$noto/NotoSansCJK-Bold.ttc',
  ]);
  final flutter = Platform.environment['FLUTTER_ROOT'];
  await load('MaterialIcons', [
    '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

Store makeStore(
  MemorySink sink,
  FakeClock clock, {
  String zone = 'Asia/Shanghai',
}) => Store(
  sink: sink,
  zones: ZoneDatabase(),
  systemZoneName: zone,
  clock: clock.call,
);

Future<void> pumpApp(
  WidgetTester tester,
  Store store, {
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AThinkThingsApp(store: store));
  await tester.pumpAndSettle();
}
