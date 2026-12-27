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
      expect(g.resetMinute, 240);
      expect(store.db.select('PRAGMA user_version').single.columnAt(0), 4);
      expect(store.db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='game_links'"), hasLength(1));
      expect(store.db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='sync_peers'"), hasLength(1));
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

    test('每款游戏各自保存刷新时间：互不影响；改时间不改写已写下的确认日期', () {
      final gidA = store.addGame('明日方舟');
      final gidB = store.addGame('原神', resetMinute: 300);
      GameRow a() => store.games().firstWhere((g) => g.id == gidA);
      GameRow b() => store.games().firstWhere((g) => g.id == gidB);
      expect(a().resetMinute, 240);
      expect(b().resetMinute, 300);
      final aid = a().servers.single.accounts.single.id;
      // 04:30 在 04:00 刷新下属于 12-27；在 05:00 刷新下仍属于 12-26。
      final now = DateTime(2026, 12, 27, 4, 30);
      expect(dayKey(serviceDayAt(now, a().resetMinute)), '2026-12-27');
      expect(dayKey(serviceDayAt(now, b().resetMinute)), '2026-12-26');
      store.confirm(aid, '2026-12-27');
      store.setGameReset(gidA, 300);
      expect(a().resetMinute, 300);
      expect(b().resetMinute, 300, reason: '改 A 的时间不能动 B');
      expect(dayKey(serviceDayAt(now, a().resetMinute)), '2026-12-26', reason: '05:00 刷新下 04:30 仍属于前一天');
      // 之前的确认仍归属 12-27，没有被改写。
      expect(store.confirmWinner(aid, '2026-12-27')!.completed, isTrue);
      expect(store.confirmWinner(aid, '2026-12-26'), isNull);
      // 同一游戏下再加一个区服，仍然只有游戏自己的这一个刷新时间（区服不再单独覆盖）。
      store.addServer(gidA, '国际服');
      expect(a().servers.length, 2);
      expect(a().resetMinute, 300);
      store.setGameReset(gidB, 1260);
      expect(a().resetMinute, 300, reason: '改 B 的时间不能动 A');
      expect(b().resetMinute, 1260);
      // 每次修改都追加字段操作，旧值仍在日志里。
      final ops = store.db.select("SELECT value FROM field_set_ops WHERE entity_kind='game' AND entity_id=? AND field='reset_minute' ORDER BY clock", [gidA]);
      expect(ops.map((r) => r['value']), ['240', '300']);
      expect(() => store.setGameReset(gidA, 1440), throwsRangeError);
      expect(() => store.setGameReset('missing', 240), throwsStateError);
    });

    test('旧库迁移：把原来生效的刷新时间固化到每款游戏上，并补字段日志；旧全局设置不再保留', () {
      final gidA = store.addGame('游戏甲');
      final gidB = store.addGame('游戏乙');
      final gidC = store.addGame('游戏丙', resetMinute: 720);
      // 还原成 v1 的旧状态：
      // A、B 没有自己的刷新时间；C 只有旧版 addGame 写下的列值、没有字段日志。
      // 旧的全局默认是 05:00。
      store.db.execute("DELETE FROM field_set_ops WHERE field='reset_minute'");
      store.db.execute('UPDATE games SET reset_minute=NULL WHERE id=?', [gidA]);
      store.db.execute('UPDATE games SET reset_minute=NULL WHERE id=?', [gidB]);
      store.db.execute("INSERT INTO settings(key,value) VALUES('global_reset_minute','300')");
      store.db.execute('PRAGMA user_version = 1');
      store.close();
      store = open();
      int resetOf(String id) => store.games().firstWhere((g) => g.id == id).resetMinute;
      expect(resetOf(gidA), 300, reason: '没有自己的时间，继承旧全局默认 05:00');
      expect(resetOf(gidB), 300);
      expect(resetOf(gidC), 720, reason: '旧库里游戏自己有的值保留，不被全局默认盖掉');
      expect(store.db.select('PRAGMA user_version').single.columnAt(0), 4);
      expect(store.db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='game_links'"), hasLength(1),
          reason: 'v1 旧库应一路迁移到 v4，本机绑定表与配对设备表随之建好');
      expect(store.db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='sync_peers'"), hasLength(1));
      expect(store.db.select("SELECT value FROM meta WHERE key='schema_version'").single['value'], '4');
      expect(store.db.select("SELECT value FROM settings WHERE key='global_reset_minute'"), isEmpty);
      final ops = store.db.select("SELECT entity_id, value, clock, device_id FROM field_set_ops WHERE field='reset_minute' ORDER BY clock");
      expect(ops.length, 3);
      expect({for (final r in ops) r['entity_id']: r['value']}, {gidA: '300', gidB: '300', gidC: '720'});
      expect(ops.map((r) => r['clock']).toSet().length, 3, reason: '迁移给每款游戏单独一个时钟');
      // 迁移后各管各的：改一款不影响其他款，重开也不回退。
      store.setGameReset(gidA, 390);
      expect(resetOf(gidA), 390);
      expect(resetOf(gidB), 300);
      expect(resetOf(gidC), 720);
      store.close();
      store = open();
      expect(resetOf(gidA), 390);
      expect(resetOf(gidB), 300);
      expect(resetOf(gidC), 720);
    });

    test('没有 reset 字段操作的旧游戏兜底 04:00；新建游戏的刷新时间会写进字段日志', () {
      final gid = store.addGame('测试游戏', resetMinute: 390, withDefaultSetup: false);
      expect(store.games().single.resetMinute, 390);
      expect(store.games().single.servers, isEmpty);
      final op = store.db.select("SELECT value, clock FROM field_set_ops WHERE entity_kind='game' AND entity_id=? AND field='reset_minute'", [gid]).single;
      expect(op['value'], '390');
      // 模拟一条没有字段操作、列也为空的旧行：读出来应是兜底 04:00，而不是 null。
      store.db.execute("INSERT INTO games(id,name,created_at) VALUES('bare-old-game','旧游戏','2026-01-01T00:00:00Z')");
      expect(store.games().firstWhere((g) => g.id == 'bare-old-game').resetMinute, 240);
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
