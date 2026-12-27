import 'dart:convert';
import 'dart:io';

import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/sync/sync_engine.dart';
import 'package:daily_gacha/sync/sync_models.dart';
import 'package:daily_gacha/sync/sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// 1×1 的合法 PNG（只用到文件头校验）。
const String kTinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

/// 模拟两机之间「把 from 独有的行整批推给 to」（不经过网络，只测合并逻辑）。
void _pushAll(LocalStore from, LocalStore to) {
  final fromRepo = SyncRepository(from);
  final toRepo = SyncRepository(to);
  final mine = fromRepo.inventory();
  final theirs = toRepo.inventory();
  final ids = <String, List<String>>{};
  for (final spec in syncTableSpecs) {
    final have = theirs[spec.name]!.toSet();
    ids[spec.name] = [
      for (final id in mine[spec.name]!)
        if (!have.contains(id)) id,
    ];
  }
  toRepo.applyRows(fromRepo.rowsForTables(ids));
}

class _Rig {
  final Directory dirA;
  final Directory dirB;
  final Directory root;
  final LocalStore a;
  final LocalStore b;
  final SyncEngine ea;
  final SyncEngine eb;
  _Rig({required this.dirA, required this.dirB, required this.root, required this.a, required this.b, required this.ea, required this.eb});
}

_Rig _rig() {
  final root = Directory.systemTemp.createTempSync('daily_gacha_m3_sync_');
  final dirA = Directory(p.join(root.path, 'a'))..createSync(recursive: true);
  final dirB = Directory(p.join(root.path, 'b'))..createSync(recursive: true);
  final a = LocalStore.open(p.join(dirA.path, 'daily_gacha.db'), deviceId: 'device-a');
  final b = LocalStore.open(p.join(dirB.path, 'daily_gacha.db'), deviceId: 'device-b');
  final ea = SyncEngine(store: a, dataDir: dirA.path, deviceName: () => '电脑A', platformLabel: 'windows', onChanged: () {}, enableDiscovery: false);
  final eb = SyncEngine(store: b, dataDir: dirB.path, deviceName: () => '手机B', platformLabel: 'android', onChanged: () {}, enableDiscovery: false);
  return _Rig(dirA: dirA, dirB: dirB, root: root, a: a, b: b, ea: ea, eb: eb);
}

Future<void> _closeRig(_Rig rig) async {
  await rig.ea.stop();
  await rig.eb.stop();
  rig.a.close();
  rig.b.close();
  if (rig.root.existsSync()) rig.root.deleteSync(recursive: true);
}

void main() {
  group('M3 同步模型（纯函数）', () {
    test('地址解析与格式化：容忍粘贴 http:// 与尾斜杠，拒绝无端口/越界端口', () {
      final a = parseSyncAddress('192.168.1.23:47821');
      expect(a?.host, '192.168.1.23');
      expect(a?.port, 47821);
      final b = parseSyncAddress('  http://192.168.1.23:47821/  ');
      expect(b?.host, '192.168.1.23');
      expect(b?.port, 47821);
      final v6 = parseSyncAddress('[fe80::1]:47821');
      expect(v6?.host, 'fe80::1');
      expect(v6?.port, 47821);
      expect(formatSyncAddress('192.168.1.23', 47821), '192.168.1.23:47821');
      expect(formatSyncAddress('fe80::1', 47821), '[fe80::1]:47821');
      expect(parseSyncAddress('192.168.1.23'), isNull);
      expect(parseSyncAddress('192.168.1.23:70000'), isNull);
      expect(parseSyncAddress('192.168.1.23:0'), isNull);
      expect(parseSyncAddress(':47821'), isNull);
      expect(parseSyncAddress(''), isNull);
      expect(syncPlatformLabel('windows'), 'Windows');
      expect(syncPlatformLabel('android'), 'Android');
    });
  });

  group('M3 同步数据层（合并、冲突、墓碑、图标）', () {
    test('新库迁移到 v4：有 sync_peers 表，默认没有配对设备', () {
      final s = LocalStore.open(':memory:', deviceId: 'dev-a');
      addTearDown(s.close);
      expect(s.db.select('PRAGMA user_version').single.columnAt(0), 4);
      expect(s.db.select("SELECT value FROM meta WHERE key='schema_version'").single.columnAt(0), '4');
      expect(s.setting('sync_enabled'), isEmpty, reason: '同步默认关闭');
      expect(listSyncPeers(s), isEmpty);
      expect(findSyncPeer(s, 'nope'), isNull);
    });

    test('远端行导入：按表顺序落库，确认/补记/改名立即可见，导入幂等且 Lamport 时钟被推进', () {
      final a = LocalStore.open(':memory:', deviceId: 'dev-a', now: () => DateTime.utc(2026, 12, 26, 12));
      final b = LocalStore.open(':memory:', deviceId: 'dev-b');
      addTearDown(a.close);
      addTearDown(b.close);
      final gid = a.addGame('原神');
      final acc = a.games().single.servers.single.accounts.single;
      a.confirm(acc.id, '2026-12-26');
      a.makeUp(acc.id, '2026-12-25');
      a.renameAccount(acc.id, '主号');
      a.addServerAndAccount(gid, '国际服', '小号');
      final clockBefore = a.lamportValue;

      _pushAll(a, b);

      final bg = b.games().single;
      expect(bg.name, '原神');
      expect(bg.servers.map((s) => s.name), containsAll(['默认区服', '国际服']));
      final bacc = bg.servers.firstWhere((s) => s.name == '默认区服').accounts.single;
      expect(bacc.id, acc.id);
      expect(bacc.name, '主号', reason: '改名应取字段操作日志的赢家');
      expect(b.confirmWinner(acc.id, '2026-12-26')?.completed, isTrue);
      expect(b.makeupWinner(acc.id, '2026-12-25')?.makeup, isTrue);
      expect(b.lamportValue, greaterThanOrEqualTo(clockBefore), reason: '见过远端时钟后，本机下一次操作一定更大');

      // B 在见过 A 的操作之后再确认，时钟应高于 A 刚才所有操作。
      b.confirm(acc.id, '2026-12-27');
      expect(b.confirmWinner(acc.id, '2026-12-27')!.clock, greaterThan(clockBefore));

      // 同样的行再来一遍：一行都不会重复插入。
      final repoA = SyncRepository(a);
      final again = SyncRepository(b).applyRows(repoA.rowsForTables(repoA.inventory()));
      expect(again.totalInserted, 0);
      expect(again.received, greaterThan(0));
      expect(b.games().single.servers.fold<int>(0, (n, s) => n + s.accounts.length), 2);
    });

    test('同一天确认/撤回冲突：操作时钟大者胜出，两端反复交换后收敛到同一个赢家', () {
      final a = LocalStore.open(':memory:', deviceId: 'dev-a', now: () => DateTime.utc(2026, 12, 26, 12));
      final b = LocalStore.open(':memory:', deviceId: 'dev-b', now: () => DateTime.utc(2026, 12, 26, 12));
      addTearDown(a.close);
      addTearDown(b.close);
      final gid = a.addGame('原神');
      expect(gid, isNotEmpty);
      final acc = a.games().single.servers.single.accounts.single;
      _pushAll(a, b);

      a.confirm(acc.id, '2026-12-26');
      _pushAll(a, b);
      expect(b.confirmWinner(acc.id, '2026-12-26')?.completed, isTrue);

      // B 看到 A 的确认之后撤回：B 的时钟必定更大，撤回胜出。
      b.withdraw(acc.id, '2026-12-26');
      _pushAll(b, a);
      expect(a.confirmWinner(acc.id, '2026-12-26')?.completed, isFalse);

      // A 再确认：时钟又超过 B 的撤回，重新确认胜出。
      a.confirm(acc.id, '2026-12-26');
      _pushAll(a, b);
      final wa = a.confirmWinner(acc.id, '2026-12-26')!;
      final wb = b.confirmWinner(acc.id, '2026-12-26')!;
      expect(wa.completed, isTrue);
      expect(wb.completed, isTrue);
      expect(wa.opId, wb.opId);

      // 两个方向再各推一次，赢家不再变化。
      _pushAll(b, a);
      _pushAll(a, b);
      expect(a.confirmWinner(acc.id, '2026-12-26')!.opId, wa.opId);
      expect(b.confirmWinner(acc.id, '2026-12-26')!.opId, wa.opId);
    });

    test('同字段改名冲突：时钟相同按设备 ID 决定，两端算出同一个名字；更高时钟覆盖', () {
      final a = LocalStore.open(':memory:', deviceId: 'dev-a', now: () => DateTime.utc(2026, 12, 26, 12));
      final c = LocalStore.open(':memory:', deviceId: 'dev-c');
      final d = LocalStore.open(':memory:', deviceId: 'dev-d');
      addTearDown(a.close);
      addTearDown(c.close);
      addTearDown(d.close);
      final gid = a.addGame('原神');
      _pushAll(a, c);
      _pushAll(a, d);

      Map<String, Object?> op(String id, String value, int clock, String device) => {
            'op_id': id,
            'entity_kind': 'game',
            'entity_id': gid,
            'field': 'name',
            'value': value,
            'clock': clock,
            'device_id': device,
            'applied': 1,
          };
      final tied = <String, List<Map<String, Object?>>>{
        'field_set_ops': [op('f-tie-a', '甲', 100, 'dev-a'), op('f-tie-b', '乙', 100, 'dev-b')],
      };
      SyncRepository(c).applyRows(tied);
      SyncRepository(d).applyRows(tied);
      expect(c.games().single.name, d.games().single.name, reason: '并发改名必须收敛到同一个结果');
      expect(c.games().single.name, isNot('原神'));

      // 时钟更高的值在另一台设备出现后，推过去就能覆盖。
      SyncRepository(d).applyRows({
        'field_set_ops': [op('f-later', '丙', 101, 'dev-d')],
      });
      expect(d.games().single.name, '丙');
      _pushAll(d, c);
      expect(c.games().single.name, '丙');
    });

    test('删除优先：墓碑同步到对端，对端之后的改名与确认不会复活它', () {
      final a = LocalStore.open(':memory:', deviceId: 'dev-a', now: () => DateTime.utc(2026, 12, 26, 12));
      final b = LocalStore.open(':memory:', deviceId: 'dev-b', now: () => DateTime.utc(2026, 12, 26, 12));
      addTearDown(a.close);
      addTearDown(b.close);
      final gid = a.addGame('原神');
      final acc = a.games().single.servers.single.accounts.single;
      _pushAll(a, b);
      expect(b.games().single.servers.single.accounts.single.id, acc.id);

      // A 删除账号并把墓碑同步给 B。
      a.deleteAccount(acc.id);
      _pushAll(a, b);
      expect(b.games().single.servers.single.accounts, isEmpty, reason: 'B 应看到账号已被删除');

      // B 在本地对已删除账号改名、写入一条确认（模拟 B 离线时的后续操作），再同步给 A。
      b.renameAccount(acc.id, 'B 改名');
      b.db.execute(
        'INSERT INTO confirm_ops(op_id,account_id,service_day,completed,clock,device_id,recorded_at) VALUES(?,?,?,?,?,?,?)',
        ['c-b-late', acc.id, '2026-12-28', 1, 999, 'dev-b', '2026-12-28T01:00:00.000Z'],
      );
      _pushAll(b, a);
      expect(a.games().single.servers.single.accounts, isEmpty, reason: '字段和操作日志可以进来，但账号必须保持已删除');
      expect(b.games().single.servers.single.accounts, isEmpty);
      // 历史确认仍保留在库里（只隐藏、不销毁），但不会出现在有效账号列表里。
      expect(b.confirmWinner(acc.id, '2026-12-28')?.completed, isTrue);

      // 删除游戏：再同步，两边清单里都没有这款游戏了。
      a.deleteGame(gid);
      _pushAll(a, b);
      expect(a.games(), isEmpty);
      expect(b.games(), isEmpty);
      expect(a.deleteOpsCount(), greaterThan(0));
    });

    test('图标：只收合法图标引用、PNG 头不对拒绝、已存在的文件不覆盖', () {
      final dirA = Directory.systemTemp.createTempSync('dg_icon_a_');
      final dirB = Directory.systemTemp.createTempSync('dg_icon_b_');
      addTearDown(() {
        for (final d in [dirA, dirB]) {
          if (d.existsSync()) d.deleteSync(recursive: true);
        }
      });
      final a = LocalStore.open(':memory:', deviceId: 'dev-a');
      final b = LocalStore.open(':memory:', deviceId: 'dev-b');
      addTearDown(a.close);
      addTearDown(b.close);
      final gid = a.addGame('原神');
      const ref = 'icons/games/0123456789abcdef.png';
      final f = File(p.join(dirA.path, ref))..parent.createSync(recursive: true);
      f.writeAsBytesSync(base64Decode(kTinyPngBase64));
      a.setGameIcon(gid, ref);
      final repoA = SyncRepository(a);
      final repoB = SyncRepository(b);
      expect(repoA.missingIconRefs(dirA.path), isEmpty);
      expect(repoA.iconRefsInRows(repoA.rowsForTables(repoA.inventory())), contains(ref));
      _pushAll(a, b);
      expect(b.gameIconRef(gid), ref);
      expect(repoB.missingIconRefs(dirB.path), [ref], reason: '字段已到、图标文件还没到');

      final icons = repoA.collectIcons([ref, '../evil.png', 'icons/games/0000000000000000.png'], dirA.path);
      expect(icons.keys, [ref]);
      expect(repoB.storeIcons(icons, dirB.path), 1);
      expect(File(p.join(dirB.path, ref)).readAsBytesSync(), base64Decode(kTinyPngBase64));
      expect(repoB.missingIconRefs(dirB.path), isEmpty);

      // 坏数据：非 16 位 hex 的引用、base64 不是 PNG 的、越界路径，一律不写。
      expect(repoB.storeIcons({'icons/games/zzzz.png': base64Encode([1, 2, 3])}, dirB.path), 0);
      expect(repoB.storeIcons({'icons/games/1111111111111111.png': base64Encode(utf8.encode('not a png at all'))}, dirB.path), 0);
      expect(repoB.storeIcons({'../outside.png': base64Encode([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4])}, dirB.path), 0);
      expect(File(p.join(dirB.path, '..', 'outside.png')).existsSync(), isFalse);

      // 本地已有同名文件：不被远端覆盖。
      final local = File(p.join(dirB.path, ref));
      local.writeAsBytesSync([1, 2, 3]);
      expect(repoB.storeIcons(icons, dirB.path), 0);
      expect(local.readAsBytesSync(), [1, 2, 3]);
    });
  });

  group('M3 同步引擎（本机回环上的两台设备）', () {
    test('配对 → 双向同步（含图标）→ 错误配对码 → 令牌被篡改后同步失败', () async {
      final rig = _rig();
      addTearDown(() => _closeRig(rig));
      final a = rig.a;
      final b = rig.b;
      final ea = rig.ea;
      final eb = rig.eb;

      // A 的数据：原神 + 确认 + 自定义图标。
      final gid = a.addGame('原神');
      final acc = a.games().single.servers.single.accounts.single;
      a.confirm(acc.id, '2026-12-26');
      const ref = 'icons/games/aaaaaaaaaaaaaaaa.png';
      File(p.join(rig.dirA.path, ref))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(base64Decode(kTinyPngBase64));
      a.setGameIcon(gid, ref);
      // B 自己的数据：星铁（还没配对）。
      b.addGame('星铁');

      await ea.start();
      await eb.start();
      expect(ea.running, isTrue);
      expect(eb.running, isTrue);
      expect(ea.port, isNotNull);
      expect(eb.port, isNotNull);
      // 才开始监听、还没有任何同步往来：两台都不算有设备连接。
      expect(ea.activePeerIds, isEmpty);
      expect(eb.activePeerIds, isEmpty);

      final invite = await ea.createInvite();
      expect(invite.code, matches(RegExp(r'^\d{6}$')));
      expect(invite.addresses, isNotEmpty);
      expect(invite.expiresAt.isAfter(DateTime.now()), isTrue);

      // 错误的配对码不会配对成功，也不会留下已配对设备。
      final wrong = invite.code == '000000' ? '111111' : '000000';
      await expectLater(
        eb.pairWithDevice(host: '127.0.0.1', port: ea.port!, code: wrong),
        throwsA(isA<SyncException>().having((e) => e.message, 'message', contains('配对码不正确'))),
      );
      expect(eb.peers(), isEmpty);
      expect(ea.peers(), isEmpty);

      // 正确配对：B 用 A 的地址+配对码，双方互相登记。
      final peerOnB = await eb.pairWithDevice(host: '127.0.0.1', port: ea.port!, code: invite.code);
      expect(peerOnB.deviceId, 'device-a');
      expect(peerOnB.name, '电脑A');
      expect(peerOnB.platform, 'windows');
      final peersOnA = ea.peers();
      expect(peersOnA.single.deviceId, 'device-b');
      expect(peersOnA.single.name, '手机B');
      expect(peersOnA.single.address, '127.0.0.1:${eb.port}');
      expect(peersOnA.single.token, peerOnB.token);
      expect(ea.invite, isNull, reason: '配对码只能用一次');

      // 用同一码再配对：已失效。
      await expectLater(
        eb.pairWithDevice(host: '127.0.0.1', port: ea.port!, code: invite.code),
        throwsA(isA<SyncException>().having((e) => e.message, 'message', contains('不存在或已过期'))),
      );

      // B 主动同步一轮：B 的星铁发给 A，A 的原神+确认+图标发给 B。
      final round = await eb.syncPeer('device-a');
      expect(round.ok, isTrue, reason: round.message);
      expect(round.sent, greaterThan(0));
      expect(round.received, greaterThan(0));
      expect(a.games().map((g) => g.name), containsAll(['原神', '星铁']));
      expect(b.games().map((g) => g.name), containsAll(['原神', '星铁']));
      final bGenshin = b.games().firstWhere((g) => g.name == '原神');
      final bacc = bGenshin.servers.single.accounts.single;
      expect(bacc.id, acc.id);
      expect(b.confirmWinner(acc.id, '2026-12-26')?.completed, isTrue);
      expect(b.gameIconRef(gid), ref);
      expect(File(p.join(rig.dirB.path, ref)).existsSync(), isTrue, reason: '图标文件应随引用一起到达');
      expect(SyncRepository(b).missingIconRefs(rig.dirB.path), isEmpty);
      final onB = findSyncPeer(b, 'device-a')!;
      expect(onB.lastResult, isNotNull);
      expect(onB.lastResult!.startsWith('失败'), isFalse);
      expect(onB.lastSyncedAt, isNotNull);
      // A 作为被拉取方不记 lastResult；它会在自己的下一轮同步（配对后自动轮询）里记录。
      final onA = findSyncPeer(a, 'device-b')!;
      expect(onA.address, '127.0.0.1:${eb.port}');
      // 刚刚发生过真实同步往来：B 记着 A，A 也记着 B（界面显示「已连接」）。
      expect(eb.activePeerIds, contains('device-a'));
      expect(ea.activePeerIds, contains('device-b'));

      // 再同步一轮：没有新行，双方都说「已是最新」。
      final again = await eb.syncPeer('device-a');
      expect(again.ok, isTrue);
      expect(again.message, '已是最新');
      expect(again.sent, 0);
      expect(again.received, 0);

      // 把 B 保存的 A 的令牌改坏 → 被 A 拒绝，返回可读错误，不崩溃。
      final goodToken = peerOnB.token;
      b.db.execute('UPDATE sync_peers SET token=? WHERE device_id=?', ['0' * 64, 'device-a']);
      final denied = await eb.syncPeer('device-a');
      expect(denied.ok, isFalse);
      expect(denied.message, contains('配对已失效或共享密钥不匹配'));
      expect(eb.peers().single.lastResult, startsWith('失败：'));

      // 恢复令牌 → 又能同步。
      b.db.execute('UPDATE sync_peers SET token=? WHERE device_id=?', [goodToken, 'device-a']);
      final recovered = await eb.syncPeer('device-a');
      expect(recovered.ok, isTrue, reason: recovered.message);

      // 解除配对只影响本机：A 那边还留着 B，但 A 认为的 B 地址也可清除。
      ea.removePeer('device-b');
      expect(ea.peers(), isEmpty);
      expect(ea.activePeerIds, isEmpty, reason: '解除配对后不再算已连接');
      expect(eb.peers().single.deviceId, 'device-a');

      // 停止后不再监听。
      await ea.stop();
      expect(ea.running, isFalse);
      expect(ea.invite, isNull);
      expect(ea.activePeerIds, isEmpty);
    });

    test('并发改名经真实一轮同步收敛：时钟相同按设备 ID 决定，两端一致', () async {
      final rig = _rig();
      addTearDown(() => _closeRig(rig));
      final a = rig.a;
      final b = rig.b;
      final ea = rig.ea;
      final eb = rig.eb;
      final gid = a.addGame('原神');
      await ea.start();
      await eb.start();
      final inv = await ea.createInvite();
      final peerOnB = await eb.pairWithDevice(host: '127.0.0.1', port: ea.port!, code: inv.code);
      await eb.syncPeer(peerOnB.deviceId);
      expect(b.games().single.name, '原神');

      // 刚同步完两端时钟相同。B、A 随后各自改名，会拿到同一个 clock；
      // 按约定先比 clock，再比 device_id（device-b > device-a），所以 B 的名字应胜出。
      b.renameGame(gid, '原神·私服');
      a.renameGame(gid, '原神·官服');
      final round = await eb.syncPeer(peerOnB.deviceId);
      expect(round.ok, isTrue, reason: round.message);
      expect(a.games().single.name, '原神·私服');
      expect(b.games().single.name, '原神·私服');

      // 反过来：A 的第二个同名账号改名为「小号」，B 也改同一个账号成「替身」。
      final s = a.games().single.servers.single;
      final a2 = a.addAccount(s.id, '小号');
      await eb.syncPeer(peerOnB.deviceId);
      expect(b.db.select('SELECT name FROM accounts WHERE id=?', [a2]).single['name'], '小号');

      // 双方各自改名（不互相知道），再互换 → 两端收敛到同一个结果。
      a.renameAccount(a2, 'A 的改法');
      b.renameAccount(a2, 'B 的改法');
      await eb.syncPeer(peerOnB.deviceId);
      await ea.syncPeer('device-b');
      final na = a.db.select('SELECT name FROM accounts WHERE id=?', [a2]).single['name'];
      final nb = b.db.select('SELECT name FROM accounts WHERE id=?', [a2]).single['name'];
      expect(na, nb, reason: '同一账号并发改名后两端必须一致');
      expect(['A 的改法', 'B 的改法'], contains(na));
    });

  });
}
