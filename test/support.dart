import 'dart:io';

import 'package:athinkthings/core/timezone.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/sqlite_storage.dart';
import 'package:athinkthings/data/storage.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/ui/app.dart';
import 'package:athinkthings/ui/fonts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A database in memory that notes the operations written and can be made to fail.
class TestStorage implements Storage {
  final _database = SqliteStorage.memory();
  final events = <LogEvent>[];
  bool failing = false;

  void _check() {
    if (failing) throw StorageException('disk full');
  }

  @override
  Snapshot load() => _database.load();

  @override
  void save(LogEvent event, Item item) {
    _check();
    _database.save(event, item);
    events.add(event);
  }

  @override
  void saveSetting(String key, String? value) {
    _check();
    _database.saveSetting(key, value);
  }

  @override
  int merge(Iterable<LogEvent> events) {
    _check();
    return _database.merge(events);
  }

  @override
  List<LogEvent> historyOf(String itemId) => _database.historyOf(itemId);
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
  TestStorage storage,
  FakeClock clock, {
  String zone = 'Asia/Shanghai',
}) => Store(
  storage: storage,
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
