/// 中文日期、时间和时区的显示格式。
library;

import '../core/civil_date.dart';
import '../core/timezone.dart';

const weekdayShort = ['一', '二', '三', '四', '五', '六', '日'];

String weekdayName(CivilDate date) => '星期${weekdayShort[date.weekday - 1]}';

String _two(int n) => n.toString().padLeft(2, '0');

String clock(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';

String? relativeDay(CivilDate date, CivilDate today) =>
    switch (date.differenceInDays(today)) {
      0 => '今天',
      1 => '明天',
      -1 => '昨天',
      _ => null,
    };

/// `今天`、`11月3日`、`2025年11月3日`。
String shortDate(CivilDate date, CivilDate today) =>
    relativeDay(date, today) ??
    (date.year == today.year
        ? '${date.month}月${date.day}日'
        : '${date.year}年${date.month}月${date.day}日');

/// 操作时间：`今天 14:03`；[seconds] 时精确到秒。
String stamp(
  DateTime instant,
  Zone zone,
  CivilDate today, {
  bool seconds = false,
}) {
  final wall = zone.toWall(instant);
  final time = '${_two(wall.hour)}:${_two(wall.minute)}';
  return '${shortDate(CivilDate.of(wall), today)} '
      '$time${seconds ? ':${_two(wall.second)}' : ''}';
}

String offsetLabel(Duration offset) {
  final minutes = offset.inMinutes.abs();
  final sign = offset.isNegative ? '−' : '+';
  return 'UTC$sign${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
}

/// 不含任何省略的时间戳。
String fullStamp(DateTime instant, Zone zone) {
  final wall = zone.toWall(instant);
  return '${CivilDate.of(wall)} ${_two(wall.hour)}:${_two(wall.minute)}:'
      '${_two(wall.second)}  ${offsetLabel(zone.offsetAt(instant))}';
}

/// 常用时区的中文名，也用于在时区列表里搜索。
const zoneCities = {
  'Asia/Shanghai': '北京 · 上海',
  'Asia/Urumqi': '乌鲁木齐',
  'Asia/Hong_Kong': '香港',
  'Asia/Macau': '澳门',
  'Asia/Taipei': '台北',
  'Asia/Tokyo': '东京',
  'Asia/Seoul': '首尔',
  'Asia/Singapore': '新加坡',
  'Asia/Kuala_Lumpur': '吉隆坡',
  'Asia/Bangkok': '曼谷',
  'Asia/Ho_Chi_Minh': '胡志明市',
  'Asia/Jakarta': '雅加达',
  'Asia/Kolkata': '新德里 · 孟买',
  'Asia/Dubai': '迪拜',
  'Europe/Moscow': '莫斯科',
  'Europe/Istanbul': '伊斯坦布尔',
  'Europe/London': '伦敦',
  'Europe/Dublin': '都柏林',
  'Europe/Paris': '巴黎',
  'Europe/Berlin': '柏林',
  'Europe/Amsterdam': '阿姆斯特丹',
  'Europe/Madrid': '马德里',
  'Europe/Rome': '罗马',
  'Europe/Zurich': '苏黎世',
  'Europe/Stockholm': '斯德哥尔摩',
  'Africa/Cairo': '开罗',
  'Africa/Johannesburg': '约翰内斯堡',
  'America/New_York': '纽约',
  'America/Chicago': '芝加哥',
  'America/Denver': '丹佛',
  'America/Los_Angeles': '洛杉矶 · 旧金山',
  'America/Toronto': '多伦多',
  'America/Vancouver': '温哥华',
  'America/Mexico_City': '墨西哥城',
  'America/Sao_Paulo': '圣保罗',
  'Pacific/Honolulu': '檀香山',
  'Pacific/Auckland': '奥克兰',
  'Australia/Sydney': '悉尼',
  'Australia/Melbourne': '墨尔本',
  'UTC': '协调世界时',
};

String zoneCity(String name) =>
    zoneCities[name] ?? name.split('/').last.replaceAll('_', ' ');
