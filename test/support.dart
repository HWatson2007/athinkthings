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
    if (failing) throw const FileSystemException('disk full');
    events.add(event);
  }
}

/// A clock that can be moved by hand.
class FakeClock {
  FakeClock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration by) => now = now.add(by);
}

/// Loads fonts so test layout is close to the real app; missing ones are skipped.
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
  // The test engine has no system fonts, so the icon font is loaded as well.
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
