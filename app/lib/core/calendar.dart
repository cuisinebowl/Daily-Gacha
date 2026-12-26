/// 纯 Dart 的每日计算：没有 I/O、没有系统时钟依赖。
///
/// 第一版只支持整分钟偏移（中国不实行夏令时；以后扩展时改这里）。
library;

/// 运行应用时用到的「现在」。测试可以注入固定时钟。
typedef Now = DateTime Function();

/// 把重置时间解析成分钟偏移；只接受 0..1439。
int parseResetMinute(int minuteOfDay) {
  if (minuteOfDay < 0 || minuteOfDay > 1439) {
    throw RangeError.range(minuteOfDay, 0, 1439, 'minuteOfDay');
  }
  return minuteOfDay;
}

/// 用重置分钟和本地瞬时时间判断这一轮属于哪一天。
///
/// 判定是把本地时间减去重置偏移后取日期。例如 04:00 重置：
/// 27 日 03:59 → 26 日；27 日 04:00 → 27 日。
/// `DateTime` 的本地偏移来自这台设备的时区；传入 `least` 时按设备边界
/// 的日期构造，保证只因日期变化、不夹带非法 DST 时刻。
DateTime serviceDayAt(DateTime instant, int resetMinute) {
  parseResetMinute(resetMinute);
  final local = instant.isUtc ? instant.toLocal() : instant;
  final shifted = local.subtract(Duration(minutes: resetMinute));
  return least(shifted.year, shifted.month, shifted.day);
}

DateTime least(int year, int month, int day) =>
    DateTime(year, month, day);

/// 给某个每日窗口 (serviceDay, 该窗口的 [start, end)) 计算起止边界。
/// 返回值只用于展示和边界校验；存储时仍以 serviceDay 字符串为键。
({DateTime start, DateTime end}) serviceWindow(
    DateTime day, int resetMinute) {
  final r = parseResetMinute(resetMinute);
  final start = DateTime(day.year, day.month, day.day, 0, r);
  return (start: start, end: DateTime(start.year, start.month,
      start.day + 1, 0, r));
}

String dayKey(DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

DateTime? parseDayKey(String? value) {
  if (value == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final date = DateTime(y, mo, d);
  // DateTime 对 2026-02-31 会产生 3 月日期；校验往返不变。
  if (date.year != y || date.month != mo || date.day != d) return null;
  return date;
}

/// 新建游戏的默认每日奖励刷新时间（分钟偏移）：04:00。
/// 每款游戏各自保存自己的刷新时间，不再有「全局统一修改」。
const int defaultResetMinute = 4 * 60;

/// 提醒建议默认时间（首日）：21:00，功能默认关闭。
const int defaultReminderMinute = 21 * 60;

/// 某个游戏在指定时刻生效的生效重置时刻——仅供展示。
/// 真正的日界线已经固化在每条操作里，不重新归日。
String formatMinute(int minuteOfDay) {
  final v = parseResetMinute(minuteOfDay);
  final h = (v ~/ 60).toString().padLeft(2, '0');
  final m = (v % 60).toString().padLeft(2, '0');
  return '$h:$m';
}

/// 把 HH:mm 或 H:mm 文本转为分钟；无效返回 null。
int? tryParseHhmm(String text) {
  final m = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*$').firstMatch(text);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final mi = int.parse(m.group(2)!);
  if (h > 23 || mi > 59) return null;
  return h * 60 + mi;
}

/// 设置页用：把下一次重置时刻显示成「明天 04:00」「今天 04:00」或「26 日 04:00」。
String formatResetDateTime(DateTime next, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final sameDay = next.year == ref.year && next.month == ref.month && next.day == ref.day;
  final hh = '${next.hour.toString().padLeft(2, '0')}:${next.minute.toString().padLeft(2, '0')}';
  if (sameDay) return '今天 $hh';
  final tomorrow = DateTime(ref.year, ref.month, ref.day + 1);
  if (next.year == tomorrow.year && next.month == tomorrow.month && next.day == tomorrow.day) return '明天 $hh';
  return '${next.month} 月 ${next.day} 日 $hh';
}

/// 刷新时间对话框的预览：从 [now] 开始的下一个刷新时刻。
DateTime nextResetAfter(DateTime now, int resetMinute) {
  final r = parseResetMinute(resetMinute);
  final todayStart = DateTime(now.year, now.month, now.day, r ~/ 60, r % 60);
  return now.isBefore(todayStart)
      ? todayStart
      : DateTime(now.year, now.month, now.day + 1, r ~/ 60, r % 60);
}
