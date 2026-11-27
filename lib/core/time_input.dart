/// 解析用户输入的时间。返回值一律是从零点起的分钟数。
library;

int? _minutes(int hour, int minute) =>
    hour < 24 && minute < 60 ? hour * 60 + minute : null;

/// 时间输入框：接受 `9`、`9:30`、`09：30`、`930`、`0930`。
int? parseTimeOfDay(String source) {
  final text = source.trim().replaceAll('：', ':');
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

/// 快速添加框：开头的 `时:分` 会被识别为安排时间，其余部分是标题。
({int? minutes, String title}) parseQuickAdd(String source) {
  final text = source.trim();
  final m = RegExp(r'^(\d{1,2})[:：](\d{2})(?!\d)\s*(\S.*)$').firstMatch(text);
  if (m != null) {
    final minutes = _minutes(int.parse(m[1]!), int.parse(m[2]!));
    if (minutes != null) return (minutes: minutes, title: m[3]!);
  }
  return (minutes: null, title: text);
}
