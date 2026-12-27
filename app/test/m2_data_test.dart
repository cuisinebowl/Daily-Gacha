import 'dart:io';

import 'package:daily_gacha/core/vectors.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/discovery/game_dictionary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('游戏识别词典与解析（纯函数）', () {
    test('按 exe 文件名找游戏：常见二游能被认出，不认识的不瞎猜', () {
      expect(matchDictionaryByExeName('YuanShen.exe')?.id, 'genshin');
      expect(matchDictionaryByExeName(r'D:\miHoYo Launcher\games\Genshin Impact Game\YuanShen.exe')?.id, 'genshin');
      expect(matchDictionaryByExeName('GenshinImpact.exe')?.id, 'genshin');
      expect(matchDictionaryByExeName('StarRail.exe')?.id, 'hkrpg');
      expect(matchDictionaryByExeName('ZenlessZoneZero.exe')?.id, 'nap');
      expect(matchDictionaryByExeName('Client-Win64-Shipping.exe')?.id, 'wuwa');
      expect(matchDictionaryByExeName('AzurPromilia.exe')?.id, 'azurpromilia');
      expect(matchDictionaryByExeName('YXS.exe'), isNull);
      expect(matchDictionaryByExeName(''), isNull);
    });

    test('按名称找游戏：忽略大小写和全/半角冒号，不误伤「XX工坊」这类工具', () {
      expect(matchDictionaryByName('原神')?.id, 'genshin');
      expect(matchDictionaryByName('Genshin Impact')?.id, 'genshin');
      expect(matchDictionaryByName('WUTHERING WAVES')?.id, 'wuwa');
      expect(matchDictionaryByName('崩坏：星穹铁道')?.id, 'hkrpg');
      expect(matchDictionaryByName('Honkai: Star Rail')?.id, 'hkrpg');
      expect(matchDictionaryByName('  原神  ')?.id, 'genshin');
      // 用空格/冒号/连接符不同的写法以及「游戏名 + 常见后缀」也能对上。
      expect(matchDictionaryByName('AzurPromilia')?.id, 'azurpromilia');
      expect(matchDictionaryByName('HonkaiStarRail')?.id, 'hkrpg');
      expect(matchDictionaryByName('Genshin Impact Game')?.id, 'genshin');
      expect(matchDictionaryByName('ZenlessZoneZero Game')?.id, 'nap');
      expect(matchDictionaryByName('原神 - 快捷方式')?.id, 'genshin');
      expect(matchDictionaryByName('鸣潮工坊'), isNull, reason: '只有「常见后缀」才允许包含匹配，避免把工具认成游戏');
      expect(matchDictionaryByName('星穹铁道工坊'), isNull);
      expect(matchDictionaryByName('某不存在游戏'), isNull);
      expect(matchDictionaryByName(''), isNull);
    });

    test('Windows 路径比较键：统一斜杠、去尾分隔符、转小写', () {
      expect(normalizeWinPath(r'D:\miHoYo Launcher\games\Genshin Impact Game\YuanShen.exe'), r'd:\mihoyo launcher\games\genshin impact game\yuanshen.exe');
      expect(normalizeWinPath('C:/Games/Star/admin.exe/'), r'c:\games\star\admin.exe');
      expect(normalizeWinPath('C:/Games/Star/admin.exe'), normalizeWinPath(r'C:\Games\Star\admin.exe'));
      expect(baseNameOf(r'C:\Games\Star\admin.exe'), 'admin.exe');
      expect(baseNameOf('game.exe'), 'game.exe');
      expect(parentDirOf(r'C:\Games\Star\admin.exe'), r'C:\Games\Star');
      expect(parentDirOf(r'C:\a.exe'), r'C:\');
    });

    test('认不出时的展示名：普通 exe 用文件名；launcher/game 这类通用名退到上级目录', () {
      expect(guessDisplayName(r'C:\Games\Star Trail\star.exe'), 'star');
      expect(guessDisplayName(r'C:\Games\星海物语\星海物语.exe'), '星海物语');
      expect(guessDisplayName(r'C:\Games\星海物语\game.exe'), '星海物语');
      expect(guessDisplayName(r'C:\Games\星海物语\Launcher.exe'), '星海物语');
      expect(guessDisplayName(r'C:\Games\X\Client-Win64-Shipping.exe'), 'X');
    });

    test('解析卸载项 JSON：单个对象、数组、空串与坏数据都不抛异常', () {
      final one = parseUninstallJson('{"DisplayName":"原神","InstallLocation":"D:\\\\miHoYo Launcher","DisplayIcon":"D:\\\\x\\\\hk4e_cn.ico","Publisher":"miHoYo"}');
      expect(one.single.displayName, '原神');
      expect(one.single.installLocation, r'D:\miHoYo Launcher');
      final many = parseUninstallJson('\uFEFF[{"DisplayName":"A"},{"DisplayName":"B","InstallLocation":null}]');
      expect(many.map((e) => e.displayName), ['A', 'B']);
      expect(many[1].installLocation, '');
      expect(parseUninstallJson('[{"DisplayName":"  "}]'), isEmpty);
      expect(parseUninstallJson('not json'), isEmpty);
      expect(parseUninstallJson(''), isEmpty);
    });

    test('清理 DisplayIcon 的引号和图标序号；解析 Steam 库与清单', () {
      expect(cleanIconPath(r'"D:\a b\x.exe",0'), r'D:\a b\x.exe');
      expect(cleanIconPath(r'D:\a\x.ico,1'), r'D:\a\x.ico');
      expect(cleanIconPath(r'D:\a\x.ico'), r'D:\a\x.ico');
      const vdf = '"libraryfolders" { "0" { "path" "D:\\\\SteamLibrary" } "1" { "path" "E:\\\\Steam" } }';
      expect(parseSteamLibraryPaths(vdf), [r'D:\SteamLibrary', r'E:\Steam']);
      expect(parseSteamLibraryPaths('nothing'), isEmpty);
      const acf = '"AppState" { "appid" "123" "name" "Genshin Impact" "installdir" "Genshin Impact" }';
      final m = parseSteamAppManifest(acf)!;
      expect(m.name, 'Genshin Impact');
      expect(m.installDir, 'Genshin Impact');
      expect(parseSteamAppManifest('"AppState" { "appid" "1" }'), isNull);
    });
  });

  group('本机游戏绑定（game_links）', () {
    late LocalStore store;
    const key = r'd:\games\yuanshen.exe';

    setUp(() => store = LocalStore.open(':memory:', deviceId: 'test-device-1'));
    tearDown(() => store.close());

    test('纳入候选：新建游戏与默认区服/账号，写绑定、字典与图标字段；重复纳入幂等', () {
      final r = store.linkGame(
        name: '原神',
        platform: 'windows',
        kind: 'exe',
        key: key,
        label: r'D:\Games\YuanShen.exe',
        dictionaryId: 'genshin',
        iconRef: 'icons/games/x.png',
      );
      expect(r.created, isTrue);
      final g = store.games().single;
      expect(g.name, '原神');
      expect(g.resetMinute, 240);
      expect(g.servers.single.name, '默认区服');
      expect(g.servers.single.accounts.single.name, '主账号');
      final link = store.linkFor('windows', key)!;
      expect(link.gameId, g.id);
      expect(link.dictionaryId, 'genshin');
      expect(link.iconRef, 'icons/games/x.png');
      expect(link.label, r'D:\Games\YuanShen.exe');
      expect(link.linkedAt, isNotEmpty);
      expect(store.gameIconRef(g.id), 'icons/games/x.png');
      expect(store.currentFieldValue('game', g.id, 'dictionary_id'), 'genshin');
      expect(store.gameLinks().single.gameId, g.id);

      // 同一个候选再点一次：不新建、不重复绑定。
      final again = store.linkGame(name: '原神', platform: 'windows', kind: 'exe', key: key, label: 'again');
      expect(again.created, isFalse);
      expect(again.gameId, g.id);
      expect(store.games(), hasLength(1));
      expect(store.gameLinks(), hasLength(1));
      // 已有的图标与字典不被后来的空值覆盖。
      expect(store.gameIconRef(g.id), 'icons/games/x.png');
      expect(store.currentFieldValue('game', g.id, 'dictionary_id'), 'genshin');

      // 同一游戏另一个程序（引导 exe）可以挂在同一游戏下，且幂等。
      expect(store.attachLink(gameId: g.id, platform: 'windows', kind: 'exe', key: r'd:\games\launcher.exe', label: 'launcher'), isTrue);
      expect(store.attachLink(gameId: g.id, platform: 'windows', kind: 'exe', key: r'd:\games\launcher.exe', label: 'launcher'), isTrue);
      expect(store.gameLinks(), hasLength(2));
    });

    test('清单里已有同名游戏：绑定到它，不重复新建，也不改已有区服/图标', () {
      final manualId = store.addGame('原神');
      store.renameServer(store.games().single.servers.single.id, '天空岛');

      final r = store.linkGame(
        name: ' 原神 ',
        platform: 'windows',
        kind: 'exe',
        key: key,
        label: '原神',
        iconRef: 'icons/games/x.png',
        dictionaryId: 'genshin',
      );
      expect(r.created, isFalse);
      expect(r.gameId, manualId);
      final g = store.games().single;
      expect(g.servers.single.name, '天空岛');
      expect(g.servers.single.accounts, hasLength(1));
      expect(store.linkFor('windows', key)!.gameId, manualId);
      expect(store.gameIconRef(manualId), 'icons/games/x.png');

      // 之后改名：绑定还在，同名的旧名字不会再新建。
      store.renameGame(manualId, '原神·国服');
      expect(store.games().single.name, '原神·国服');
      expect(store.linkFor('windows', key)!.gameId, manualId);
    });

    test('删除游戏：绑定不再参与采集；同一程序再次纳入会新建游戏并重新绑定，历史保留', () {
      final r = store.linkGame(name: '原神', platform: 'windows', kind: 'exe', key: key, label: 'x', dictionaryId: 'genshin');
      final gid = r.gameId;
      final accountId = store.games().single.servers.single.accounts.single.id;
      store.confirm(accountId, '2026-12-26');

      store.deleteGame(gid);
      expect(store.games(), isEmpty);
      expect(store.gameLinks(), isEmpty, reason: '被移除游戏的绑定不再被采集');
      expect(store.linkFor('windows', key), isNotNull, reason: '旧绑定行暂留，等再次纳入时替换');
      // 软删除保留历史确认。
      expect(store.confirmWinner(accountId, '2026-12-26')?.completed, isTrue);

      final r2 = store.linkGame(name: '原神', platform: 'windows', kind: 'exe', key: key, label: 'x', dictionaryId: 'genshin');
      expect(r2.created, isTrue);
      expect(r2.gameId, isNot(gid));
      expect(store.games().single.id, r2.gameId);
      expect(store.linkFor('windows', key)!.gameId, r2.gameId);
      expect(store.gameLinks().single.gameId, r2.gameId);
      expect(store.linkFor('windows', key)!.dictionaryId, 'genshin');
    });

    test('attachLink 不能挂到不存在的游戏，也不能抢占别的游戏的程序', () {
      final a = store.linkGame(name: '游戏甲', platform: 'windows', kind: 'exe', key: r'c:\a\a.exe', label: 'a');
      expect(
        () => store.attachLink(gameId: 'missing', platform: 'windows', kind: 'exe', key: r'c:\b\b.exe', label: 'b'),
        throwsStateError,
      );
      final b = store.linkGame(name: '游戏乙', platform: 'windows', kind: 'exe', key: r'c:\b\b.exe', label: 'b');
      expect(a.created && b.created, isTrue);
      expect(store.attachLink(gameId: b.gameId, platform: 'windows', kind: 'exe', key: r'c:\a\a.exe', label: 'a'), isFalse);
      expect(store.linkFor('windows', r'c:\a\a.exe')!.gameId, a.gameId);
      // Android 包名与 Windows 路径互不干扰。
      expect(store.attachLink(gameId: b.gameId, platform: 'android', kind: 'package', key: 'com.example.game', label: 'pkg'), isTrue);
      expect(store.gameLinks(), hasLength(3));
      expect(store.linkFor('android', 'com.example.game')!.gameId, b.gameId);
    });

    test('启动事实：eventId 幂等；只按游戏归属的每日窗口判断，不影响确认', () {
      final r = store.linkGame(name: '原神', platform: 'windows', kind: 'exe', key: key, label: 'x');
      final accountId = store.games().single.servers.single.accounts.single.id;
      // 2026-12-26 的 04:00 窗口 = [12-26 04:00, 12-27 04:00) 本地时间。
      final start = DateTime(2026, 12, 26, 12, 30);
      final fact = LaunchFact(
        eventId: 'win:test-device-1:4321:1',
        gameId: r.gameId,
        sourceDeviceId: 'test-device-1',
        startedAt: start.toUtc(),
        collectedAt: start.toUtc(),
        source: 'windows-process',
      );
      expect(store.addLaunchFact(fact), isTrue);
      expect(store.addLaunchFact(fact), isFalse, reason: '同一个进程反复轮询只记一次');
      expect(store.launchCountForGame(r.gameId), 1);
      final day = DateTime(2026, 12, 26);
      expect(store.hasLaunchInWindow(r.gameId, day, 240), isTrue);
      expect(store.hasLaunchInWindow(r.gameId, DateTime(2026, 12, 25), 240), isFalse);
      // 凌晨 03:59 的启动属于前一天；04:00 整属于当天。
      expect(store.hasLaunchInWindow(r.gameId, DateTime(2026, 12, 27), 240), isFalse);
      final late = DateTime(2026, 12, 27, 3, 59);
      expect(store.addLaunchFact(LaunchFact(
        eventId: 'win:test-device-1:99:1',
        gameId: r.gameId,
        sourceDeviceId: 'test-device-1',
        startedAt: late.toUtc(),
        collectedAt: late.toUtc(),
        source: 'windows-process',
      )), isTrue);
      expect(store.hasLaunchInWindow(r.gameId, day, 240), isTrue);
      expect(store.launchCountForGame(r.gameId), 2);
      // 启动事实永远不等于领完奖励。
      expect(store.confirmWinner(accountId, '2026-12-26'), isNull);
    });

    test('设置项默认没有跟踪开关（默认关闭）；可写入并读回', () {
      expect(store.setting('tracking_enabled'), isNot('1'));
      store.setSetting('tracking_enabled', '1');
      expect(store.setting('tracking_enabled'), '1');
      store.setSetting('tracking_enabled', '0');
      expect(store.setting('tracking_enabled'), '0');
    });
  });

  group('数据库迁移到 v3', () {
    test('v2 旧库打开时补建 game_links 并升到 v3，原有数据保留', () {
      final tmp = Directory.systemTemp.createTempSync('daily_gacha_m2_migrate_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      final dbPath = p.join(tmp.path, 'test.db');
      final first = LocalStore.open(dbPath, deviceId: 'legacy-device');
      final gid = first.addGame('原神');
      first.renameServer(first.games().single.servers.single.id, '天空岛');
      first.close();

      // 还原成 v2（M1.1）的样子：没有 game_links 表。
      final raw = sqlite3.open(dbPath);
      raw.execute('DROP TABLE IF EXISTS game_links');
      raw.execute("UPDATE meta SET value='2' WHERE key='schema_version'");
      raw.execute('PRAGMA user_version = 2');
      raw.close();

      final reopened = LocalStore.open(dbPath, deviceId: 'legacy-device');
      addTearDown(reopened.close);
      expect(reopened.db.select('PRAGMA user_version').single.columnAt(0), 4);
      expect(reopened.db.select("SELECT value FROM meta WHERE key='schema_version'").single['value'], '4');
      expect(reopened.db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='game_links'"), hasLength(1));
      expect(reopened.db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='sync_peers'"), hasLength(1));
      final g = reopened.games().single;
      expect(g.id, gid);
      expect(g.name, '原神');
      expect(g.servers.single.name, '天空岛');
      expect(g.resetMinute, 240);

      // 升级后的旧库可以立即使用新绑定。
      final r = reopened.linkGame(name: '原神', platform: 'windows', kind: 'exe', key: r'd:\games\yuanshen.exe', label: '原神');
      expect(r.created, isFalse);
      expect(r.gameId, gid);
      expect(reopened.linkFor('windows', r'd:\games\yuanshen.exe')!.gameId, gid);
    });
  });
}
