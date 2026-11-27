import 'dart:convert';
import 'dart:math';

/// 事件类型。每一次用户操作对应日志中的一条事件。
abstract final class EventType {
  static const create = 'item.create';
  static const rename = 'item.rename';
  static const move = 'item.move';
  static const schedule = 'item.schedule';
  static const delete = 'item.delete';
  static const restore = 'item.restore';
  static const complete = 'task.complete';
  static const reopen = 'task.reopen';
  static const note = 'note.update';
  static const setting = 'settings.change';
}

/// 一条不可修改的操作记录。
class LogEvent {
  LogEvent({
    required this.id,
    required this.at,
    required this.zone,
    required this.type,
    this.itemId,
    this.data = const {},
  });

  final String id;

  /// 操作发生的时刻（UTC）。
  final DateTime at;

  /// 记录这条事件时应用所用的时区。
  final String zone;

  final String type;
  final String? itemId;
  final Map<String, Object?> data;

  static final _random = Random.secure();

  static String newId() => [
    for (var i = 0; i < 10; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  String encode() => jsonEncode({
    'v': 1,
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'tz': zone,
    'type': type,
    if (itemId != null) 'item': itemId,
    if (data.isNotEmpty) 'data': data,
  });

  /// 无法识别的行返回 null。
  static LogEvent? tryDecode(String line) {
    final Object? json;
    try {
      json = jsonDecode(line);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final at = json['at'];
    final type = json['type'];
    if (id is! String || at is! String || type is! String) return null;
    final time = DateTime.tryParse(at);
    if (time == null) return null;
    final zone = json['tz'];
    final item = json['item'];
    final data = json['data'];
    return LogEvent(
      id: id,
      at: time.toUtc(),
      zone: zone is String ? zone : 'UTC',
      type: type,
      itemId: item is String ? item : null,
      data: data is Map<String, Object?> ? data : const {},
    );
  }
}
