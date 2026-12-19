import 'dart:async';
import 'dart:io';

import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/storage.dart';
import 'package:athinkthings/data/sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';
import 'support.dart';

/// Waits until [condition] holds, without waiting for ever.
Future<void> until(
  bool Function() condition, {
  Duration within = const Duration(seconds: 5),
}) async {
  final end = DateTime.now().add(within);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('Gave up waiting');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  // Tests of widgets turn real connections off; these need them.
  HttpOverrides.global = null;

  late FakeServer server;
  late Device a;
  late Device b;
  const token = FakeServer.goodToken;

  SyncService serviceFor(
    Device device, {
    Duration interval = const Duration(hours: 1),
  }) {
    final service = SyncService(
      store: device.store,
      storage: device.storage,
      delay: const Duration(milliseconds: 20),
      interval: interval,
      timeout: const Duration(seconds: 3),
    );
    addTearDown(service.dispose);
    return service;
  }

  setUp(() async {
    server = await FakeServer.start();
    addTearDown(server.close);
    a = Device(DateTime.utc(2026, 11, 27, 1));
    b = Device(DateTime.utc(2026, 11, 27, 1));
  });

  group('the address and token', () {
    test('accept what a person would type', () {
      final settings = ServerSettings.parse(
        '  https://athinkthings.example.workers.dev/ ',
        ' $token ',
      );
      expect(
        settings.url.toString(),
        'https://athinkthings.example.workers.dev',
      );
      expect(
        settings.events.toString(),
        'https://athinkthings.example.workers.dev/events',
      );
      expect(settings.token, token);
      // Plain http is fine for development on this machine.
      expect(
        ServerSettings.parse('http://localhost:8787', token).events.toString(),
        'http://localhost:8787/events',
      );
      expect(ServerSettings.parse('http://[::1]:8787', token).url.host, '::1');
    });

    test('refuse what would not work or would give the token away', () {
      for (final address in [
        '',
        'workers.dev',
        'ftp://example.com',
        'http://example.com',
        'https://example.com/?a=1',
        'https://example.com/#x',
      ]) {
        expect(
          () => ServerSettings.parse(address, token),
          throwsA(isA<SyncError>()),
          reason: address,
        );
      }
      for (final bad in [
        '',
        'short',
        'has a space in it, so no',
        'tökën-with-accents-1234',
      ]) {
        expect(
          () => ServerSettings.parse('https://example.com', bad),
          throwsA(isA<SyncError>()),
          reason: bad,
        );
      }
    });
  });

  test('is off until a server is given', () async {
    final service = serviceFor(a);
    expect(service.phase, SyncPhase.off);
    a.store.create(ItemKind.task, 'One');
    await service.syncNow();
    expect(server.events, isEmpty);
    expect(service.phase, SyncPhase.off);
  });

  test('sends what was made here and takes in what others made', () async {
    a.at(1, 1);
    a.store.create(ItemKind.folder, 'Work');
    a.store.create(ItemKind.task, 'Report');
    final serviceA = serviceFor(a);
    await serviceA.configure(server.address, token);

    expect(serviceA.phase, SyncPhase.idle);
    expect(serviceA.error, isNull);
    expect(serviceA.lastSynced, isNotNull);
    expect(serviceA.pending, 0);
    expect(server.events.map((e) => e['id']), a.made.map((e) => e.id));

    final serviceB = serviceFor(b);
    await serviceB.configure(server.address, token);
    expect(describe(b), describe(a));
    expect(b.store.visibleItems.map((i) => i.title), ['Work', 'Report']);
    // What came from the server is not sent back.
    expect(b.storage.unpushedCount(), 0);
    expect(server.events, hasLength(2));
  });

  test('two devices that both made changes end up the same', () async {
    final serviceA = serviceFor(a);
    final serviceB = serviceFor(b);
    await serviceA.configure(server.address, token);
    await serviceB.configure(server.address, token);

    a.at(1, 1);
    final task = a.store.create(ItemKind.task, 'Report')!;
    await serviceA.syncNow();
    await serviceB.syncNow();

    // Both change it before either has heard of the other's change.
    a.at(1, 5);
    a.store.setNote(task.id, 'from a');
    b.at(1, 6);
    b.store.rename(task.id, 'Weekly report');
    b.store.create(ItemKind.task, 'Groceries');
    await serviceA.syncNow();
    await serviceB.syncNow();
    await serviceA.syncNow();

    expect(describe(a), describe(b));
    expect(a.store.item(task.id)!.title, 'Weekly report');
    expect(a.store.item(task.id)!.note, 'from a');
    expect(a.store.visibleItems.map((i) => i.title), contains('Groceries'));
  });

  test('sends a change soon after it is made, without being asked', () async {
    final service = serviceFor(a);
    await service.configure(server.address, token);

    a.store.create(ItemKind.task, 'One');
    expect(service.pending, 1);
    await until(
      () =>
          server.events.length == 1 &&
          service.pending == 0 &&
          service.phase == SyncPhase.idle,
    );

    // A burst goes together.
    for (var i = 0; i < 5; i++) {
      a.store.create(ItemKind.task, 'More $i');
    }
    await until(
      () =>
          server.events.length == 6 &&
          service.pending == 0 &&
          service.phase == SyncPhase.idle,
    );
    expect(server.pushSizes.length, lessThan(6));
  });

  test('asks the server now and then for what others made', () async {
    final serviceA = serviceFor(a);
    final serviceB = serviceFor(b, interval: const Duration(milliseconds: 50));
    await serviceA.configure(server.address, token);
    await serviceB.configure(server.address, token);
    serviceB.start();

    a.store.create(ItemKind.task, 'From a');
    await until(() => b.store.visibleItems.any((i) => i.title == 'From a'));
  });

  test('keeps what was made while the server cannot be reached', () async {
    final service = serviceFor(a);
    await service.configure(server.address, token);

    server.failWith = 503;
    a.store.create(ItemKind.task, 'One');
    await service.syncNow();
    expect(service.phase, SyncPhase.failed);
    expect(service.error, contains('Down for now'));
    expect(a.storage.unpushedCount(), 1);
    expect(server.events, isEmpty);

    server.failWith = null;
    await service.syncNow();
    expect(service.phase, SyncPhase.idle);
    expect(service.error, isNull);
    expect(a.storage.unpushedCount(), 0);
    expect(server.events, hasLength(1));
  });

  test('says so when there is no server at the address', () async {
    final gone = await FakeServer.start();
    final address = gone.address;
    await gone.close();

    a.store.create(ItemKind.task, 'One');
    final service = serviceFor(a);
    await service.configure(address, token);
    expect(service.phase, SyncPhase.failed);
    expect(service.error, 'Could not reach the server.');
    expect(a.storage.unpushedCount(), 1);
  });

  test('says so when the token is wrong, and sends nothing', () async {
    a.store.create(ItemKind.task, 'One');
    final service = serviceFor(a);
    await service.configure(server.address, 'a-different-token-0123456');
    expect(service.phase, SyncPhase.failed);
    expect(service.error, 'The server did not accept the token.');
    expect(server.events, isEmpty);
    expect(a.storage.unpushedCount(), 1);

    // Putting in the right one is all that is needed.
    await service.configure(server.address, token);
    expect(service.phase, SyncPhase.idle);
    expect(server.events, hasLength(1));
  });

  test('sends in batches the server accepts', () async {
    for (var i = 0; i < 95; i++) {
      a.store.create(ItemKind.task, 'Task $i');
    }
    final service = serviceFor(a);
    await service.configure(server.address, token);
    expect(server.pushSizes, [40, 40, 15]);
    expect(server.events, hasLength(95));
    expect(a.storage.unpushedCount(), 0);
  });

  test('asks page by page and remembers where it was', () async {
    for (var i = 0; i < 450; i++) {
      a.store.create(ItemKind.task, 'Task $i');
    }
    await serviceFor(a).configure(server.address, token);
    server.pullAfter.clear();

    final service = serviceFor(b);
    await service.configure(server.address, token);
    expect(server.pullAfter, [0, 200, 400]);
    expect(b.store.visibleItems, hasLength(450));
    expect(describe(b), describe(a));

    server.pullAfter.clear();
    await service.syncNow();
    expect(server.pullAfter, [450]);

    // A new run of the app goes on from there.
    final again = serviceFor(b);
    server.pullAfter.clear();
    await again.syncNow();
    expect(again.phase, SyncPhase.idle);
    expect(server.pullAfter, [450]);
  });

  test('does not move on when what the server sent cannot be saved', () async {
    a.store.create(ItemKind.task, 'One');
    final serviceA = serviceFor(a);
    await serviceA.configure(server.address, token);
    final service = serviceFor(b);
    await service.configure(server.address, token);
    expect(b.store.visibleItems, hasLength(1));

    a.store.create(ItemKind.task, 'Two');
    await serviceA.syncNow();
    final cursor = b.storage.setting(SettingKey.syncCursor);

    b.storage.failing = true;
    await service.syncNow();
    expect(service.phase, SyncPhase.failed);
    expect(service.error, startsWith('Could not save what the server sent.'));
    expect(b.storage.setting(SettingKey.syncCursor), cursor);

    b.storage.failing = false;
    await service.syncNow();
    expect(service.phase, SyncPhase.idle);
    expect(b.store.visibleItems.map((i) => i.title), ['One', 'Two']);
  });

  test(
    'stops with a message at what it cannot read, and does not skip it',
    () async {
      final service = serviceFor(a);
      await service.configure(server.address, token);
      final cursor = a.storage.setting(SettingKey.syncCursor);

      server.pullOverride = {
        'events': [
          {'nonsense': 1},
        ],
        'next': 5,
        'more': false,
      };
      await service.syncNow();
      expect(service.phase, SyncPhase.failed);
      expect(service.error, contains('cannot read'));
      expect(a.storage.setting(SettingKey.syncCursor), cursor);

      server.pullOverride = {'something': 'else'};
      await service.syncNow();
      expect(service.error, contains('does not know'));

      server.pullOverride = null;
      await service.syncNow();
      expect(service.phase, SyncPhase.idle);
    },
  );

  test('a different server gets everything, and is read from the start', () async {
    a.store.create(ItemKind.task, 'One');
    a.store.create(ItemKind.task, 'Two');
    final service = serviceFor(a);
    await service.configure(server.address, token);
    expect(server.events, hasLength(2));

    final other = await FakeServer.start();
    addTearDown(other.close);
    final stranger = Device(DateTime.utc(2026, 11, 27, 2));
    stranger.store.create(ItemKind.task, 'Three');
    await serviceFor(stranger).configure(other.address, token);

    await service.configure(other.address, token);
    expect(other.events, hasLength(3));
    // It read the new server from the start, not from the place on the old one.
    expect(other.pullAfter.last, 0);
    await service.syncNow();
    expect(other.pullAfter.last, 3);
    expect(a.store.visibleItems.map((i) => i.title).toSet(), {
      'One',
      'Two',
      'Three',
    });
    expect(server.events, hasLength(2));
  });

  test('turning it off forgets the server and keeps the data', () async {
    final service = serviceFor(a);
    await service.configure(server.address, token);
    a.store.create(ItemKind.task, 'One');
    await until(() => server.events.length == 1);

    service.turnOff();
    expect(service.phase, SyncPhase.off);
    expect(service.config, isNull);
    expect(a.storage.setting(SettingKey.syncUrl), isNull);
    expect(a.storage.setting(SettingKey.syncToken), isNull);

    a.store.create(ItemKind.task, 'Two');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(server.events, hasLength(1));
    expect(a.store.visibleItems.map((i) => i.title), ['One', 'Two']);
    // Turned on again, even for the same server, everything is sent afresh.
    expect(a.storage.unpushedCount(), 2);
    await service.configure(server.address, token);
    expect(server.events, hasLength(2));
  });

  test(
    'what was sent just as sync was turned off is sent again later',
    () async {
      final service = serviceFor(a);
      await service.configure(server.address, token);
      server.holdAnswers = Completer<void>();
      a.store.create(ItemKind.task, 'One');
      await until(() => server.events.length == 1);

      // The server has it, but has not answered yet.
      service.turnOff();
      server.holdAnswers!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(a.storage.unpushedCount(), 1);
      server.holdAnswers = null;
      await service.configure(server.address, token);
      expect(a.storage.unpushedCount(), 0);
    },
  );

  test('remembers the server from one run of the app to the next', () async {
    await serviceFor(a).configure(server.address, token);

    final next = serviceFor(a);
    expect(next.config?.url.toString(), server.address);
    expect(next.phase, SyncPhase.idle);
    a.store.create(ItemKind.task, 'One');
    await next.syncNow();
    expect(server.events, hasLength(1));
  });

  group('against a real server', () {
    final url = Platform.environment['SYNC_URL'];
    final realToken = Platform.environment['SYNC_TOKEN'];
    final skip = url == null || realToken == null
        ? 'Set SYNC_URL and SYNC_TOKEN to a running server to run this.'
        : false;

    test('two devices end up the same', () async {
      final serviceA = serviceFor(a);
      final serviceB = serviceFor(b);
      a.at(1, 1);
      a.store.create(
        ItemKind.folder,
        'Work ${DateTime.now().microsecondsSinceEpoch}',
      );
      b.at(1, 2);
      b.store.create(
        ItemKind.task,
        'Groceries ${DateTime.now().microsecondsSinceEpoch}',
      );
      b.store.setNote(b.store.visibleItems.first.id, 'milk 日本語 😀\nline two');
      await serviceA.configure(url!, realToken!);
      await serviceB.configure(url, realToken);
      await serviceA.syncNow();
      expect(serviceA.error, isNull);
      expect(serviceB.error, isNull);
      expect(describe(a), describe(b));
      expect(a.storage.unpushedCount(), 0);
      expect(b.storage.unpushedCount(), 0);
    }, skip: skip);
  });
}
