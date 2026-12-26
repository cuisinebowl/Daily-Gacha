// Windows 真机集成测试：不依赖任何已安装的游戏。
// 用系统自带的 ping.exe 充当「被启动的游戏程序」，验证真实的 Win32 进程快照 → 绑定匹配 →
// 启动事实落库 → 同一进程反复轮询不重复记。非 Windows 上自动跳过。
import 'dart:io';

import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/discovery/game_dictionary.dart';
import 'package:daily_gacha/platform/windows_services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows 真机：已纳入的程序启动后记到一次启动事实，重复轮询不重复记，也不自动确认', () async {
    if (!Platform.isWindows) return;
    final ping = r'C:\Windows\System32\ping.exe';
    if (!File(ping).existsSync()) return;
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_live_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final store = LocalStore.open(':memory:', deviceId: 'live-device');
    addTearDown(store.close);
    final services = WindowsPlatformServices(dataDir: tmp.path);
    final c = AppController(store: store, platform: services, dataDir: tmp.path);
    addTearDown(c.dispose);

    // 先把 ping.exe 绑定到一款「游戏」（真实场景里是字典识别出的游戏 exe 的规范化全路径）。
    final r = store.linkGame(
      name: '真机联调',
      platform: 'windows',
      kind: 'exe',
      key: normalizeWinPath(ping),
      label: ping,
    );
    await c.setTrackingEnabled(true);
    await c.collectLaunchesNow();
    expect(store.launchCountForGame(r.gameId), 0, reason: '还没启动时不应有启动事实');

    final child = await Process.start(ping, ['-n', '30', '127.0.0.1']);
    addTearDown(() {
      child.kill();
    });
    try {
      var added = 0;
      // 给进程创建与快照一点时间；最多等 4 秒。
      for (var i = 0; i < 20 && added == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        added = await c.collectLaunchesNow();
      }
      expect(added, 1, reason: '真实进程快照应认出正在运行的 ping.exe 并记下 1 次启动');
      expect(store.launchCountForGame(r.gameId), 1);
      expect(await c.collectLaunchesNow(), 0, reason: '同一进程（pid + 创建时间）反复轮询只算一次');
      expect(store.launchCountForGame(r.gameId), 1);

      final game = c.games.single;
      final account = game.servers.single.accounts.single;
      expect(c.viewFor(game, account).launchesToday, isTrue);
      expect(c.viewFor(game, account).done, isFalse, reason: '启动事实永远不等于已领完');
      expect(store.confirmWinner(account.id, c.dayKeyFor(game)), isNull);
    } finally {
      child.kill();
      await child.exitCode.timeout(const Duration(seconds: 5), onTimeout: () => -1);
    }
  }, skip: !Platform.isWindows);
}
