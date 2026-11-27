import '../core/civil_date.dart';

enum ItemKind { folder, task }

/// 一项任务被安排的时间。
sealed class Schedule {
  const Schedule();

  Map<String, Object?> toJson();

  static Schedule? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = CivilDate.tryParse(json['date']);
    if (date != null) return AllDay(date);
    final at = json['at'];
    final zone = json['zone'];
    if (at is! String || zone is! String) return null;
    final instant = DateTime.tryParse(at);
    return instant == null ? null : Timed(instant.toUtc(), zone);
  }
}

/// 全天安排：只是一个日期，换时区不会移动。
class AllDay extends Schedule {
  const AllDay(this.date);

  final CivilDate date;

  @override
  Map<String, Object?> toJson() => {'date': date.toString()};

  @override
  bool operator ==(Object other) => other is AllDay && other.date == date;

  @override
  int get hashCode => date.hashCode;
}

/// 定时安排：一个确定的时刻，换时区后按新时区显示。
class Timed extends Schedule {
  const Timed(this.instant, this.zone);

  final DateTime instant;

  /// 设定这个时间时所用的时区。
  final String zone;

  @override
  Map<String, Object?> toJson() => {
    'at': instant.toUtc().toIso8601String(),
    'zone': zone,
  };

  @override
  bool operator ==(Object other) =>
      other is Timed && other.instant == instant && other.zone == zone;

  @override
  int get hashCode => Object.hash(instant, zone);
}

/// 文件夹或任务的当前状态，由事件日志推导得出。
class Item {
  Item({
    required this.id,
    required this.kind,
    required this.title,
    required this.createdAt,
    required this.order,
    this.parentId,
    this.schedule,
  }) : updatedAt = createdAt;

  final String id;
  final ItemKind kind;
  final DateTime createdAt;

  /// 创建的先后次序。
  final int order;

  String title;
  String? parentId;
  Schedule? schedule;
  String note = '';
  DateTime updatedAt;
  DateTime? completedAt;
  DateTime? deletedAt;

  bool get isFolder => kind == ItemKind.folder;
  bool get isDone => completedAt != null;
}
