/// 每日提醒的纯逻辑（不依赖 Flutter、不碰系统时钟/IO）。
///
/// M4：主动通知默认关闭；只有用户亲手开启并设置时间后才会提醒。
/// - Windows：应用内计时器到点后通过托盘气泡通知（应用退出后不再提醒）。
/// - Android：这里算好「今天还有哪些账号没确认」与文案，交给原生 AlarmManager 排程；
///   应用进程不在时由系统广播触发通知。
library;

import 'calendar.dart';

/// 默认提醒时间：21:00；默认不重复。
const int defaultReminderMinute = 21 * 60;

/// Windows 托盘气泡正文有限长；超出时截断并加省略号。
const int reminderBodyMaxChars = 200;

/// 设置页提供的重复间隔（分钟）；0 = 当天只提醒一次。
const List<int> reminderRepeatOptions = [0, 15, 30, 60];

int? normalizeReminderMinute(int? raw) =>
    (raw != null && raw >= 0 && raw < 1440) ? raw : null;

int normalizeReminderRepeat(int? raw) =>
    reminderRepeatOptions.contains(raw) ? raw! : 0;

/// `21:00` 形式。
String formatReminderMinute(int minute) {
  final m = normalizeReminderMinute(minute) ?? defaultReminderMinute;
  final h = m ~/ 60;
  final mm = m % 60;
  return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
}

String formatReminderRepeat(int minutes) {
  if (minutes <= 0) return '不重复';
  if (minutes == 60) return '每 1 小时';
  return '每 $minutes 分钟';
}

/// 设置页「下次提醒」预览：`今天 21:00` / `明天 21:00`；[slot] 为 null 时返回 null。
String? formatReminderWhen(DateTime? slot, DateTime now) {
  if (slot == null) return null;
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(slot.year, slot.month, slot.day);
  final diff = day.difference(today).inDays;
  final prefix = diff == 0 ? '今天' : (diff == 1 ? '明天' : '${slot.month} 月 ${slot.day} 日');
  final hh = slot.hour.toString().padLeft(2, '0');
  final mm = slot.minute.toString().padLeft(2, '0');
  return '$prefix $hh:$mm';
}

/// 一个今天还没确认的账号（提醒正文按游戏分组用）。
class ReminderPending {
  final String gameId;
  final String gameName;
  final String accountId;
  final String accountName;

  const ReminderPending({
    required this.gameId,
    required this.gameName,
    required this.accountId,
    required this.accountName,
  });
}

/// 一条提醒的标题与正文。
class ReminderContent {
  /// 今天还没确认的账号数；兜底文案不知道当天情况时为 null。
  final int? pendingCount;
  final String title;
  final String body;

  const ReminderContent({required this.pendingCount, required this.title, required this.body});
}

String _clip(String s, int max) => s.length <= max ? s : '${s.substring(0, max - 1)}…';

/// 今日提醒文案：按传入顺序（与首页一致）分组，每款游戏一行「原神：主账号、小号」。
ReminderContent todayReminderContent(List<ReminderPending> pending) {
  if (pending.isEmpty) {
    return const ReminderContent(pendingCount: 0, title: '每日二游 · 今天全部确认完了', body: '');
  }
  final order = <String>[];
  final names = <String, String>{};
  final grouped = <String, List<String>>{};
  for (final p in pending) {
    if (!grouped.containsKey(p.gameId)) {
      grouped[p.gameId] = [];
      names[p.gameId] = p.gameName;
      order.add(p.gameId);
    }
    grouped[p.gameId]!.add(p.accountName);
  }
  final lines = <String>[
    for (final id in order) '${names[id]}：${grouped[id]!.join('、')}',
  ];
  return ReminderContent(
    pendingCount: pending.length,
    title: '每日二游 · 还有 ${pending.length} 个账号没确认',
    body: _clip(lines.join('\n'), reminderBodyMaxChars),
  );
}

/// 没有当天完成情况时（Android 排到未来某天、应用还没再刷新）的兜底文案。
ReminderContent fallbackReminderContent() => const ReminderContent(
      pendingCount: null,
      title: '每日二游 · 今日奖励别忘了确认',
      body: '打开每日二游，看看今天的清单还有哪些账号没确认。',
    );

/// 今天（按调用时的本机时间）已到点或即将到点的「最近一个提醒槽位」。
///
/// 例如 21:00 开始、每 30 分钟重复：20:59 → null；21:00 → 21:00；21:10 → 21:00；
/// 21:35 → 21:30；23:59 → 23:30（不跨到次日）。不重复时只有 minute 那一个槽位。
DateTime? latestReminderSlot(DateTime now, int minute, int repeatMinutes) {
  final m = normalizeReminderMinute(minute) ?? defaultReminderMinute;
  final rep = normalizeReminderRepeat(repeatMinutes);
  final start = DateTime(now.year, now.month, now.day, m ~/ 60, m % 60);
  if (now.isBefore(start)) return null;
  if (rep <= 0) return start;
  final elapsed = now.difference(start).inMinutes;
  final maxK = (1439 - m) ~/ rep;
  var k = elapsed ~/ rep;
  if (k > maxK) k = maxK;
  return start.add(Duration(minutes: k * rep));
}

/// 下一个应提醒的时刻（纯计算；Android 原生排程与设置页预览都按同一规则）。
///
/// [todayPending] 为 true 时才安排今天的槽位；否则今天不再提醒，直接落到明天 [minute]。
/// 重复只在当天内有效（最多到 23:59 之前的最后一个槽位）。
DateTime? nextReminderSlot(
  DateTime now,
  int minute,
  int repeatMinutes, {
  required bool todayPending,
}) {
  final m = normalizeReminderMinute(minute) ?? defaultReminderMinute;
  final rep = normalizeReminderRepeat(repeatMinutes);
  final start = DateTime(now.year, now.month, now.day, m ~/ 60, m % 60);
  if (todayPending) {
    if (!now.isAfter(start)) return start;
    if (rep > 0) {
      final elapsed = now.difference(start).inMinutes;
      final maxK = (1439 - m) ~/ rep;
      var k = elapsed ~/ rep + 1;
      if (k <= maxK) return start.add(Duration(minutes: k * rep));
    }
  }
  return DateTime(now.year, now.month, now.day + 1, m ~/ 60, m % 60);
}

/// 某个提醒槽位的去重键：`yyyy-MM-dd HH:mm`。
String reminderSlotKey(DateTime slot) {
  final hh = slot.hour.toString().padLeft(2, '0');
  final mm = slot.minute.toString().padLeft(2, '0');
  return '${dayKey(slot)} $hh:$mm';
}

/// 交给 Android 原生排程的一整份数据（纯数据，可 JSON 编码）。
class ReminderSchedule {
  final bool enabled;
  final int minute;
  final int repeatMinutes;

  /// 生成这份排程时，本机本地自然日（`yyyy-MM-dd`）。
  final String todayKey;

  /// 这一天按各游戏自己的日界是否还有账号没确认（没有账号 / 全部完成 → false）。
  final bool todayPending;

  /// 今天还有未确认账号时：精准文案（待确认数 + 游戏分组）。
  final String todayTitle;
  final String todayBody;

  /// 今天已全部完成 / 或到了未来的日期：不暴露具体账号的兜底文案。
  final String allTitle;
  final String allBody;

  const ReminderSchedule({
    required this.enabled,
    required this.minute,
    required this.repeatMinutes,
    required this.todayKey,
    required this.todayPending,
    required this.todayTitle,
    required this.todayBody,
    required this.allTitle,
    required this.allBody,
  });

  Map<String, Object?> toMap() => {
        'enabled': enabled,
        'minute': minute,
        'repeatMinutes': repeatMinutes,
        'todayKey': todayKey,
        'todayPending': todayPending,
        'todayTitle': todayTitle,
        'todayBody': todayBody,
        'allTitle': allTitle,
        'allBody': allBody,
      };

  /// 内容签名：和上次推给系统的相同就不必重复跨平台调用。
  String get signature =>
      '${enabled ? 1 : 0}|$minute|$repeatMinutes|$todayKey|${todayPending ? 1 : 0}|'
      '$todayTitle|$todayBody|$allTitle|$allBody';
}
