/// A calendar date (year, month, day) without a time zone.
class CivilDate implements Comparable<CivilDate> {
  const CivilDate._(this.year, this.month, this.day);

  /// Out-of-range months and days roll over: November 31 is December 1.
  factory CivilDate(int year, int month, int day) =>
      CivilDate.of(DateTime.utc(year, month, day));

  /// Takes the year, month and day of [value] and ignores the time of day.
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

  /// Midnight of this date as UTC; only used for date arithmetic.
  DateTime get asUtc => DateTime.utc(year, month, day);

  /// 1 = Monday ... 7 = Sunday.
  int get weekday => asUtc.weekday;

  CivilDate addDays(int days) => CivilDate(year, month, day + days);

  /// Moves by whole months, clamping to the last day of the target month.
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
