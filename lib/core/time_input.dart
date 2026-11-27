/// Parses times typed by the user. Results are minutes from midnight.
library;

int? _minutes(int hour, int minute) =>
    hour < 24 && minute < 60 ? hour * 60 + minute : null;

/// Time field: accepts `9`, `9:30`, `09:30`, `930` and `0930`.
int? parseTimeOfDay(String source) {
  // \uFF1A is the full-width colon that CJK input methods type.
  final text = source.trim().replaceAll('\uFF1A', ':');
  final colon = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text);
  if (colon != null) {
    return _minutes(int.parse(colon[1]!), int.parse(colon[2]!));
  }
  if (!RegExp(r'^\d{1,4}$').hasMatch(text)) return null;
  if (text.length <= 2) return _minutes(int.parse(text), 0);
  final split = text.length - 2;
  return _minutes(
    int.parse(text.substring(0, split)),
    int.parse(text.substring(split)),
  );
}

/// Quick-add box: a leading `H:MM` becomes the time, the rest is the title.
({int? minutes, String title}) parseQuickAdd(String source) {
  final text = source.trim();
  final m = RegExp(r'^(\d{1,2})[:\uFF1A](\d{2})(?!\d)\s*(\S.*)$')
      .firstMatch(text);
  if (m != null) {
    final minutes = _minutes(int.parse(m[1]!), int.parse(m[2]!));
    if (minutes != null) return (minutes: minutes, title: m[3]!);
  }
  return (minutes: null, title: text);
}
