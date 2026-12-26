import 'dart:io';

import 'package:daily_gacha/core/calendar.dart';
import 'package:daily_gacha/core/vectors.dart';
import 'package:daily_gacha/data/app_paths.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('每日日历（本地时间）', () {
    test('04:00 重置：凌晨属于前一天，整点切到新的一天', () {
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 3, 59), 240)), '2026-12-26');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 4, 0), 240)), '2026-12-27');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 23, 59), 240)), '2026-12-27');
    });

    test('00:00 重置与自定义 05:00 / 23:59 重置', () {
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 0, 0), 0)), '2026-12-27');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 26, 23, 59), 0)), '2026-12-26');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 4, 59), 300)), '2026-12-26');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 5, 0), 300)), '2026-12-27');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 23, 58), 1439)), '2026-12-26');
      expect(dayKey(serviceDayAt(DateTime(2026, 12, 27, 23, 59), 1439)), '2026-12-27');
    });

    test('跨月、跨年与闰年', () {
      expect(dayKey(serviceDayAt(DateTime(2027, 1, 1, 2, 0), 240)), '2026-12-31');
      expect(dayKey(serviceDayAt(DateTime(2027, 1, 1, 4, 0), 240)), '2027-01-01');
      expect(dayKey(serviceDayAt(DateTime(2028, 3, 1, 1, 0), 240)), '2028-02-29');
      expect(dayKey(serviceDayAt(DateTime(2028, 3, 1, 4, 0), 240)), '2028-03-01');
    });

    test('每日窗口是 [start, end) 左闭右开，与 serviceDayAt 一致', () {
      final w = serviceWindow(DateTime(2026, 12, 26), 240);
      expect(w.start, DateTime(2026, 12, 26, 4, 0));
      expect(w.end, DateTime(2026, 12, 27, 4, 0));
      expect(dayKey(serviceDayAt(w.start, 240)), '2026-12-26');
      expect(dayKey(serviceDayAt(w.start.subtract(const Duration(seconds: 1)), 240)), '2026-12-25');
    });

    test('日期与 HH:mm 解析校验', () {
      expect(parseDayKey('2026-12-26'), DateTime(2026, 12, 26));
      expect(parseDayKey('2026-02-30'), isNull);
      expect(parseDayKey('2026-2-3'), isNull);
      expect(parseDayKey('2026-02-29'), isNull);
      expect(parseDayKey('2024-02-29'), DateTime(2024, 2, 29));
      expect(tryParseHhmm('4:00'), 240);
      expect(tryParseHhmm(' 04:30 '), 270);
      expect(tryParseHhmm('24:00'), isNull);
      expect(tryParseHhmm('04:60'), isNull);
      expect(tryParseHhmm('凌晨四点'), isNull);
      expect(formatMinute(240), '04:00');
      expect(formatMinute(1439), '23:59');
      expect(() => parseResetMinute(1440), throwsRangeError);
      expect(() => parseResetMinute(-1), throwsRangeError);
    });
  });

  group('合并原语（为多设备同步准备，M1 尚不联网）', () {
    test('Lamport 时钟：本地递增，见到远端后一定更大', () {
      final a = LamportClock()..observe(7);
      expect(a.tick(), 8);
      final b = LamportClock();
      expect(b.tick(), 1);
      b.observe(10);
      expect(b.tick(), 11);
      b.observe(3);
      expect(b.value, 11);
    });

    test('确认/撤回：时钟大者胜，时钟相同按设备 ID 字典序', () {
      VersionVector v(int c, String d) => VersionVector(c, d, 'x');
      expect(v(5, 'a').compareTo(v(4, 'z')), greaterThan(0));
      expect(v(5, 'a').compareTo(v(5, 'b')), lessThan(0));
      expect(compareOpVectors(clockA: 5, deviceA: 'win', clockB: 5, deviceB: 'android'), greaterThan(0));
      // 与输入顺序无关：所有设备选出的赢家一致（同版本再按 opId 字典序）。
      VersionVector win(Iterable<VersionVector> xs) => pickWinner(xs, (v) => v, (v) => v.opId)!;
      final set = [VersionVector(5, 'android', 'c2'), VersionVector(5, 'win', 'c0'), VersionVector(4, 'mac', 'c9')];
      expect(win(set).deviceId, 'win');
      expect(win(set.reversed).deviceId, 'win');
      expect(pickWinner(<VersionVector>[], (v) => v, (v) => v.opId), isNull);
    });
  });

  group('本地 SQLite 存储', () {
    late Directory tmp;
    late LocalStore store;

    LocalStore open([String device = 'win-device']) => LocalStore.open(p.join(tmp.path, 'test.db'), deviceId: device);

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('daily_gacha_test_');
      store = open();
    });

    tearDown(() {
      try {
        store.close();
      } catch (_) {}
      tmp.deleteSync(recursive: true);
    });

    test('新建游戏 → 添加区服/账号；重开文件后数据还在', () {
      final gid = store.addGame('原神');
      final g = store.games().single;
      expect(g.name, '原神');
      expect(g.servers.single.name, '默认区服');
      expect(g.servers.single.accounts.single.name, '主账号');
      expect(g.ownResetMinute, isNull);
      store.addServerAndAccount(gid, '天空岛', '大号');
      store.addServerAndAccount(gid, '天空岛', '小号');
      store.addAccount(g.servers.first.id, '补充号');
      final after = store.games().single;
      expect(after.servers.length, 2);
      expect(after.servers.last.accounts.map((a) => a.name), ['大号', '小号']);
      // 真实文件落盘，并且是 SQLite 格式。
      final bytes = File(p.join(tmp.path, 'test.db')).readAsBytesSync();
      expect(String.fromCharCodes(bytes.take(15)), 'SQLite format 3');
      store.close();
      store = open();
      expect(store.games().single.servers.length, 2);
      expect(store.games().single.servers.last.accounts.length, 2);
    });

    test('改名保留历史操作；空白名称被拒绝', () {
      final gid = store.addGame('原神');
      final sid = store.games().single.servers.single.id;
      final aid = store.games().single.servers.single.accounts.single.id;
      store.renameGame(gid, '原神·国服');
      store.renameServer(sid, '天空岛');
      store.renameAccount(aid, '旅行者');
      final g = store.games().single;
      expect(g.name, '原神·国服');
      expect(g.servers.single.name, '天空岛');
      expect(g.servers.single.accounts.single.name, '旅行者');
      // 重命名后按新名字找同名区服，不会重复建。
      store.addServerAndAccount(gid, '天空岛', '小号');
      expect(store.games().single.servers.length, 1);
      expect(store.games().single.servers.single.accounts.length, 2);
      expect(() => store.addGame('   '), throwsArgumentError);
      expect(() => store.renameAccount(aid, '  '), throwsArgumentError);
    });

    test('确认与撤回是追加式记录：赢家是时钟最大的那条，历史不删除', () {
      final gid = store.addGame('星穹铁道');
      final aid = store.games().single.servers.single.accounts.single.id;
      store.confirm(aid, '2026-12-26');
      expect(store.confirmWinner(aid, '2026-12-26')!.completed, isTrue);
      store.withdraw(aid, '2026-12-26');
      expect(store.confirmWinner(aid, '2026-12-26')!.completed, isFalse);
      store.confirm(aid, '2026-12-26');
      expect(store.confirmWinner(aid, '2026-12-26')!.completed, isTrue);
      final all = store.db.select('SELECT completed FROM confirm_ops WHERE account_id=? ORDER BY clock', [aid]);
      expect(all.map((r) => r['completed']), [1, 0, 1]);
      // 不同日期互不影响；非法日期与不存在的账号被拒绝。
      expect(store.confirmWinner(aid, '2026-12-25'), isNull);
      expect(() => store.confirm(aid, '2026-13-01'), throwsArgumentError);
      expect(() => store.confirm('missing-account', '2026-12-26'), throwsStateError);
      expect(gid, isNotEmpty);
    });

    test('补记是独立事实：保留原未完成记录，可单独撤回', () {
      final store2 = LocalStore.open(p.join(tmp.path, 'b.db'), deviceId: 'android-device');
      addTearDown(store2.close);
      store2.addGame('绝区零');
      final aid = store2.games().single.servers.single.accounts.single.id;
      store2.withdraw(aid, '2026-12-25');
      store2.makeUp(aid, '2026-12-25');
      expect(store2.confirmWinner(aid, '2026-12-25')!.completed, isFalse, reason: '原来的未完成记录必须仍在');
      expect(store2.makeupWinner(aid, '2026-12-25')!.makeup, isTrue);
      expect(store2.confirmWinner(aid, '2026-12-26'), isNull, reason: '补记不影响今天');
      store2.withdrawMakeup(aid, '2026-12-25');
      expect(store2.makeupWinner(aid, '2026-12-25')!.makeup, isFalse);
      expect(store2.confirmWinner(aid, '2026-12-25')!.completed, isFalse);
      expect(store2.makeupWinner(aid, '2026-12-26'), isNull);
    });

    test('重置时间三级继承：区服 > 游戏 > 全局；改设置不改写已写下的确认日期', () {
      expect(store.globalResetMinute, 240);
      final gid = store.addGame('明日方舟');
      final g = store.games().single;
      final sid = g.servers.single.id;
      final aid = g.servers.single.accounts.single.id;
      // 04:30 在 04:00 重置下属于 12-27。
      final now = DateTime(2026, 12, 27, 4, 30);
      int eff() {
        final gg = store.games().single;
        final s = gg.servers.single;
        return store.effectiveResetMinute(gameReset: gg.ownResetMinute, serverReset: s.ownResetMinute);
      }

      expect(dayKey(serviceDayAt(now, eff())), '2026-12-27');
      store.confirm(aid, '2026-12-27');
      expect(eff(), 240);
      store.setGameReset(gid, 300);
      expect(eff(), 300);
      expect(dayKey(serviceDayAt(now, eff())), '2026-12-26', reason: '05:00 重置下 04:30 仍属于前一天');
      // 之前的确认仍归属 12-27，没有被改写。
      expect(store.confirmWinner(aid, '2026-12-27')!.completed, isTrue);
      expect(store.confirmWinner(aid, '2026-12-26'), isNull);
      store.setServerReset(sid, 0);
      expect(eff(), 0);
      store.setServerReset(sid, null);
      expect(eff(), 300, reason: '区服清空后继承游戏');
      store.setGameReset(gid, null);
      expect(eff(), 240, reason: '游戏清空后继承全局');
      store.globalResetMinute = 1260;
      expect(eff(), 1260);
      expect(store.globalResetMinute, 1260);
      store.globalResetMinute = 240;
    });

    test('软删除：清单隐藏、历史确认保留、再次添加同游戏不受影响', () {
      final gid = store.addGame('鸣潮');
      final aid = store.games().single.servers.single.accounts.single.id;
      store.confirm(aid, '2026-12-26');
      store.deleteGame(gid);
      expect(store.games(), isEmpty);
      expect(store.confirmWinner(aid, '2026-12-26')!.completed, isTrue, reason: '历史确认仍在库里');
      expect(store.deleteOpsCount(), 3, reason: '游戏 + 区服 + 账号各一条墓碑');
      expect(() => store.confirm(aid, '2026-12-26'), throwsStateError, reason: '已删除账号不能再写确认');
      store.addGame('鸣潮');
      expect(store.games().single.servers.single.accounts.single.name, '主账号');
      expect(store.games().single.id, isNot(gid));
    });

    test('删除区服会一并移除其账号；删除账号不影响同区服其他账号', () {
      final gid = store.addGame('蔚蓝档案');
      final g = store.games().single;
      final sid = g.servers.single.id;
      final a1 = g.servers.single.accounts.single.id;
      store.addAccount(sid, '小号');
      final a2 = store.games().single.servers.single.accounts.last.id;
      store.deleteAccount(a2);
      expect(store.games().single.servers.single.accounts.map((a) => a.id), [a1]);
      store.addServer(gid, '日服');
      store.deleteServer(store.games().single.servers.last.id);
      expect(store.games().single.servers.length, 1);
    });

    test('启动事实：只追加、按窗口查、同 eventId 幂等；不代表账号领奖', () {
      final gid = store.addGame('FGO');
      final g = store.games().single;
      final sid = g.servers.single.id;
      expect(store.addAccount(sid, '美服号'), isNotEmpty);
      LaunchFact fact(String id, DateTime at, {String game = ''}) => LaunchFact(
            eventId: id,
            gameId: game.isEmpty ? gid : game,
            sourceDeviceId: 'win-device',
            startedAt: at,
            collectedAt: at.add(const Duration(minutes: 1)),
            source: 'test',
          );
      // 本地时间 2026-12-27 03:00 → 在 04:00 重置下属于 12-26 窗口 [12-26 04:00, 12-27 04:00)。
      store.addLaunchFact(fact('e1', DateTime(2026, 12, 27, 3, 0)));
      store.addLaunchFact(fact('e1', DateTime(2026, 12, 27, 3, 0))); // 重复投递
      expect(store.hasLaunchInWindow(gid, DateTime(2026, 12, 26), 240), isTrue);
      expect(store.hasLaunchInWindow(gid, DateTime(2026, 12, 27), 240), isFalse);
      expect(store.hasLaunchInWindow(gid, DateTime(2026, 12, 26), 0), isFalse, reason: '00:00 重置下 03:00 属于 12-27 窗口');
      expect(store.hasLaunchInWindow(gid, DateTime(2026, 12, 27), 0), isTrue);
      // 恰好落在窗口右端点 → 属于下一天。
      store.addLaunchFact(fact('e2', DateTime(2026, 12, 27, 4, 0)));
      expect(store.hasLaunchInWindow(gid, DateTime(2026, 12, 27), 240), isTrue);
      // 启动事实从未写确认或补记。
      expect(store.db.select('SELECT COUNT(*) AS n FROM confirm_ops').single['n'], 0);
      expect(store.db.select('SELECT COUNT(*) AS n FROM makeup_ops').single['n'], 0);
      expect(store.db.select('SELECT COUNT(*) AS n FROM launch_facts').single['n'], 2);
    });

    test('设备 ID 文件首次随机生成、之后保持不变', () {
      final d = tmp.path;
      final a = loadOrCreateDeviceId(d);
      final b = loadOrCreateDeviceId(d);
      expect(a, b);
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      final other = Directory.systemTemp.createTempSync('daily_gacha_id_');
      addTearDown(() => other.deleteSync(recursive: true));
      expect(loadOrCreateDeviceId(other.path), isNot(a));
    });

    test('字段改名与本机时钟：见过更高的远端字段操作后，本机再改一定覆盖它', () {
      // 模拟未来的同步：库里先收到一条时钟为 50 的远端改名。
      store.db.execute(
          "INSERT INTO field_set_ops(op_id,entity_kind,entity_id,field,value,clock,device_id) VALUES('remote-op','game','foreign-g','name','远端名',50,'other-device')");
      store.db.execute(
          "INSERT INTO games(id,name,created_at) VALUES('foreign-g','旧名','2026-01-01T00:00:00Z')");
      expect(store.games().single.name, '远端名');
      store.renameGame('foreign-g', '本机新名');
      expect(store.games().single.name, '本机新名');
      expect(store.currentVector('game', 'foreign-g', 'name')!.clock, greaterThan(50));
    });
  });
}
