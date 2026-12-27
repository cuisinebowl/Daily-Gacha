import 'package:daily_gacha/core/reminder.dart';
import 'package:flutter_test/flutter_test.dart';

ReminderPending _p(String gameId, String game, String account) =>
    ReminderPending(gameId: gameId, gameName: game, accountId: 'acc-$account', accountName: account);

void main() {
  group('提醒设置与格式', () {
    test('默认值与非法值规整', () {
      expect(defaultReminderMinute, 1260);
      expect(formatReminderMinute(defaultReminderMinute), '21:00');
      expect(formatReminderMinute(0), '00:00');
      expect(formatReminderMinute(3 * 60 + 5), '03:05');
      expect(normalizeReminderMinute(-1), isNull);
      expect(normalizeReminderMinute(1440), isNull);
      expect(normalizeReminderMinute(1260), 1260);
      expect(normalizeReminderRepeat(-5), 0);
      expect(normalizeReminderRepeat(45), 0);
      expect(normalizeReminderRepeat(30), 30);
      expect(formatReminderRepeat(0), '不重复');
      expect(formatReminderRepeat(15), '每 15 分钟');
      expect(formatReminderRepeat(60), '每 1 小时');
    });
  });

  group('提醒文案', () {
    test('按首页顺序分组，每款游戏一行', () {
      final c = todayReminderContent([
        _p('g1', '原神', '主账号'),
        _p('g1', '原神', '小号'),
        _p('g2', '鸣潮', '主账号'),
      ]);
      expect(c.pendingCount, 3);
      expect(c.title, '每日二游 · 还有 3 个账号没确认');
      expect(c.body, '原神：主账号、小号\n鸣潮：主账号');
    });

    test('没有未确认账号时 pendingCount 为 0，正文为空', () {
      final c = todayReminderContent(const []);
      expect(c.pendingCount, 0);
      expect(c.body, isEmpty);
    });

    test('兜底文案不暴露具体账号', () {
      final c = fallbackReminderContent();
      expect(c.pendingCount, isNull);
      expect(c.title, contains('每日二游'));
      expect(c.body, contains('打开每日二游'));
    });

    test('正文过长时截断并以省略号结尾，不超过上限', () {
      final many = [for (var i = 0; i < 40; i++) _p('g1', '原神', '很长的账号名$i')];
      final c = todayReminderContent(many);
      expect(c.body.length, lessThanOrEqualTo(reminderBodyMaxChars));
      expect(c.body.endsWith('…'), isTrue);
      expect(c.pendingCount, 40);
    });
  });

  group('提醒槽位', () {
    DateTime at(int h, int m, [int s = 0]) => DateTime(2026, 12, 27, h, m, s);

    test('latestReminderSlot：到点前没有，到点/之后是最近一个槽位', () {
      expect(latestReminderSlot(at(20, 59), 1260, 0), isNull);
      expect(latestReminderSlot(at(21, 0), 1260, 0), at(21, 0));
      expect(latestReminderSlot(at(23, 59), 1260, 0), at(21, 0));
    });

    test('latestReminderSlot：重复提醒只在当天内取最后一个已到点的槽位', () {
      expect(latestReminderSlot(at(21, 10), 1260, 30), at(21, 0));
      expect(latestReminderSlot(at(21, 30), 1260, 30), at(21, 30));
      expect(latestReminderSlot(at(21, 44), 1260, 30), at(21, 30));
      expect(latestReminderSlot(at(23, 59), 1260, 30), at(23, 30));
      expect(latestReminderSlot(at(3, 0), 21 * 60, 60), isNull);
    });

    test('nextReminderSlot：今天还有未确认 → 今天下一个槽位；全部完成 → 明天', () {
      expect(nextReminderSlot(at(20, 0), 1260, 0, todayPending: true), at(21, 0));
      expect(nextReminderSlot(at(21, 0), 1260, 0, todayPending: true), at(21, 0));
      expect(nextReminderSlot(at(21, 0, 5), 1260, 0, todayPending: true), DateTime(2026, 12, 28, 21, 0));
      expect(nextReminderSlot(at(20, 0), 1260, 0, todayPending: false), DateTime(2026, 12, 28, 21, 0));
      expect(nextReminderSlot(at(21, 5), 1260, 30, todayPending: true), at(21, 30));
      expect(nextReminderSlot(at(23, 31), 1260, 30, todayPending: true), DateTime(2026, 12, 28, 21, 0));
      expect(nextReminderSlot(at(23, 0), 1260, 30, todayPending: true), at(23, 30));
      // 到了明天（今天已全部确认）：明天仍提醒一次（兜底文案，不暴露账号）。
      expect(nextReminderSlot(at(23, 40), 1260, 30, todayPending: false), DateTime(2026, 12, 28, 21, 0));
    });

    test('reminderSlotKey 用本地自然日与 HH:mm', () {
      expect(reminderSlotKey(at(21, 0)), '2026-12-27 21:00');
    });
  });

  group('ReminderSchedule', () {
    test('toMap 包含原生排程需要的全部字段', () {
      const s = ReminderSchedule(
        enabled: true,
        minute: 1260,
        repeatMinutes: 30,
        todayKey: '2026-12-27',
        todayPending: true,
        todayTitle: 'T',
        todayBody: 'B',
        allTitle: 'AT',
        allBody: 'AB',
      );
      final m = s.toMap();
      expect(m.keys.toSet(), {
        'enabled', 'minute', 'repeatMinutes', 'todayKey', 'todayPending',
        'todayTitle', 'todayBody', 'allTitle', 'allBody',
      });
      expect(m['enabled'], true);
      expect(m['minute'], 1260);
      expect(m['repeatMinutes'], 30);
      expect(m['todayKey'], '2026-12-27');
      expect(m['todayPending'], true);
      final s2 = ReminderSchedule(
        enabled: true, minute: 1260, repeatMinutes: 30, todayKey: '2026-12-27', todayPending: true,
        todayTitle: 'T2', todayBody: 'B', allTitle: 'AT', allBody: 'AB',
      );
      expect(s.signature, isNot(s2.signature));
    });
  });
}
