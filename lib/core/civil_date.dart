/// 不带时区的日历日期（年-月-日）。
class CivilDate implements Comparable<CivilDate> {
  const CivilDate._(this.year, this.month, this.day);

  /// 超出范围的月、日会自动进位，例如 11 月 31 日 → 12 月 1 日。
  factory CivilDate(int year, int month, int day) =>
      CivilDate.of(DateTime.utc(year, month, day));

  /// 取 [value] 的年月日字段，忽略时刻。
  CivilDate.of(DateTime value) : this._(value.year, value.month, value.day);

  final int year;
  final int month;
  final int day;

  static final _pattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static CivilDate? tryParse(Object? source) {
    if (source is! String) return null;
    final m = _pattern.firstMatch(source);
    if (m == null) return null;
    final date = CivilDate(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
    );
    return date.toString() == source ? date : null;
  }

  /// 该日期零点（以 UTC 表示），只用于日期运算。
  DateTime get asUtc => DateTime.utc(year, month, day);

  /// 1 = 星期一 … 7 = 星期日。
  int get weekday => asUtc.weekday;

  CivilDate addDays(int days) => CivilDate(year, month, day + days);

  /// 按月移动；目标月份没有这一天时取该月最后一天。
  CivilDate addMonths(int months) {
    final first = CivilDate(year, month + months, 1);
    final lastDay = DateTime.utc(first.year, first.month + 1, 0).day;
    return CivilDate(first.year, first.month, day < lastDay ? day : lastDay);
  }

  int differenceInDays(CivilDate other) => asUtc.difference(other.asUtc).inDays;

  @override
  int compareTo(CivilDate other) => asUtc.compareTo(other.asUtc);

  @override
  bool operator ==(Object other) =>
      other is CivilDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}
