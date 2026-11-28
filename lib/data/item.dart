import '../core/civil_date.dart';

enum ItemKind { folder, task }

/// When a task is scheduled.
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

/// An all-day entry is only a date; changing time zone does not move it.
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

/// A timed entry is a fixed instant, shown in whatever zone is current.
class Timed extends Schedule {
  const Timed(this.instant, this.zone);

  final DateTime instant;

  /// The zone in use when the time was set.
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

/// Current state of a folder or task.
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

  /// Creation sequence.
  final int order;

  String title;
  String? parentId;
  Schedule? schedule;
  String note = '';
  DateTime updatedAt;
  DateTime? completedAt;
  DateTime? deletedAt;

  /// A separate item in the same state.
  Item copy() =>
      Item(id: id, kind: kind, title: title, createdAt: createdAt, order: order)
        ..takeStateOf(this);

  /// Takes over everything that can change from [other], a version of this item.
  void takeStateOf(Item other) {
    title = other.title;
    parentId = other.parentId;
    schedule = other.schedule;
    note = other.note;
    updatedAt = other.updatedAt;
    completedAt = other.completedAt;
    deletedAt = other.deletedAt;
  }

  bool get isFolder => kind == ItemKind.folder;
  bool get isDone => completedAt != null;
}
