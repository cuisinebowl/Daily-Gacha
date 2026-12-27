import 'dart:convert';
import 'dart:io';

import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/main.dart';
import 'package:daily_gacha/platform/platform_models.dart';
import 'package:daily_gacha/platform/platform_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 1×1 的合法 PNG：让图标复制与界面显示走真实路径。
const String kTinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

/// 假的平台能力：不碰真实进程、注册表或 Android 通道。
class _FakePlatform implements PlatformServices {
  @override
  final bool isWindows;
  @override
  final bool isAndroid;

  _FakePlatform({this.isWindows = false, this.isAndroid = false});

  DiscoveryScan scanResult = const DiscoveryScan();
  int scanCalls = 0;

  DiscoveryCandidate? manual;
  final List<String> inspectCalls = [];
  String? pickedProgram;
  String? pickedDirectory;

  List<ProcessInfo> processes = const [];
  int snapshotCalls = 0;

  bool granted = false;
  bool openedSettings = false;
  List<AndroidLaunchEvent> events = const [];
  int usageCalls = 0;
  List<InstalledApp> installedApps = const [];
  String? pickedImage;

  @override
  bool get supportsDiscovery => isWindows || isAndroid;

  @override
  bool get supportsLaunchMonitoring => isWindows || isAndroid;

  @override
  Future<DiscoveryScan> scanInstalled() async {
    scanCalls++;
    return scanResult;
  }

  @override
  Future<DiscoveryCandidate?> inspectManualPath(String path) async {
    inspectCalls.add(path);
    return manual;
  }

  @override
  Future<String?> pickProgram() async => pickedProgram;

  @override
  Future<String?> pickDirectory() async => pickedDirectory;

  @override
  Future<List<ProcessInfo>> snapshotProcesses() async {
    snapshotCalls++;
    return processes;
  }

  @override
  Future<bool> hasUsageAccess() async => granted;

  @override
  Future<void> openUsageAccessSettings() async {
    openedSettings = true;
  }

  @override
  Future<List<AndroidLaunchEvent>> usageLaunches({required DateTime since, required DateTime until, List<String>? packages}) async {
    usageCalls++;
    final s = since.toUtc().millisecondsSinceEpoch;
    final e = until.toUtc().millisecondsSinceEpoch;
    return events
        .where((ev) => ev.timestampMillis >= s && ev.timestampMillis < e && (packages == null || packages.contains(ev.packageName)))
        .toList();
  }

  @override
  Future<List<InstalledApp>> listInstalledApps() async => installedApps;

  @override
  Future<String?> pickImage() async => pickedImage;
}

void main() {
  testWidgets('Windows 发现：候选先列出 → 纳入清单 → 开启跟踪 → 启动只提示不确认', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_m2_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final iconFile = File('${tmp.path}/icon.png')..writeAsBytesSync(base64Decode(kTinyPngBase64));

    const genshinKey = r'd:\mihoyo launcher\games\genshin impact game\yuanshen.exe';
    const wuwaKey = r'e:\wuthering waves\wuthering waves game\client\binaries\win64\client-win64-shipping.exe';
    final fake = _FakePlatform(isWindows: true)
      ..scanResult = DiscoveryScan(sourcesChecked: 18, candidates: [
        DiscoveryCandidate(
          id: 'windows:exe:$genshinKey',
          platform: 'windows',
          kind: 'exe',
          key: genshinKey,
          name: '原神',
          source: '注册表卸载项',
          detail: r'D:\miHoYo Launcher',
          dictionaryId: 'genshin',
          recognized: true,
          iconPng: iconFile.path,
        ),
        const DiscoveryCandidate(
          id: 'windows:exe:$wuwaKey',
          platform: 'windows',
          kind: 'exe',
          key: wuwaKey,
          name: '鸣潮',
          source: '安装目录扫描',
          detail: r'E:\Wuthering Waves',
          dictionaryId: 'wuwa',
          recognized: true,
        ),
      ]);

    final store = LocalStore.open(':memory:', deviceId: 'win-test-device');
    addTearDown(store.close);
    final fixedNow = DateTime(2026, 12, 26, 21, 0);
    final c = AppController(store: store, now: () => fixedNow, platform: fake, dataDir: tmp.path);
    addTearDown(c.dispose);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    expect(find.text('今天要玩的，还没列上来'), findsOneWidget);

    // 从空状态进入「发现本机游戏」。
    await tester.tap(find.text('发现本机游戏').first);
    await tester.pumpAndSettle();
    expect(fake.scanCalls, 1);
    expect(c.games, isEmpty, reason: '候选只列出来，不能自动进清单');

    expect(find.text('纳入清单'), findsNWidgets(2));
    expect(find.text('已在清单'), findsNothing);
    await tester.ensureVisible(find.text('纳入清单').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('纳入清单').first);
    await tester.pumpAndSettle();

    final game = c.games.single;
    expect(game.name, '原神');
    expect(game.servers.single.name, '默认区服');
    expect(game.servers.single.accounts.single.name, '主账号');
    expect(game.resetMinute, 240);
    expect(store.linkFor('windows', genshinKey)?.gameId, game.id);
    expect(store.linkFor('windows', wuwaKey), isNull, reason: '另一款候选仍等用户点纳入');
    // 图标被复制进应用数据目录，首页之后从那里显示。
    final iconPath = c.iconFileFor(game.id);
    expect(iconPath, isNotNull);
    expect(File(iconPath!).existsSync(), isTrue);
    expect(find.text('已在清单'), findsOneWidget);
    expect(find.text('纳入清单'), findsOneWidget);

    // 开启「记录本机游戏启动」：假快照里已纳入的原神正在运行。
    final createdUtc = DateTime.utc(2026, 12, 26, 12, 30);
    fake.processes = [
      ProcessInfo(
        pid: 4321,
        name: 'YuanShen.exe',
        exePath: r'D:\miHoYo Launcher\games\Genshin Impact Game\YuanShen.exe',
        createdAt: createdUtc,
      ),
      const ProcessInfo(pid: 4, name: 'System', exePath: null),
    ];
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(c.trackingEnabled, isFalse, reason: '默认关闭，由用户自己打开');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(c.trackingEnabled, isTrue);
    await c.collectLaunchesNow();
    expect(fake.snapshotCalls, greaterThanOrEqualTo(1));
    expect(store.launchCountForGame(game.id), 1);

    // 同一个进程（pid + 创建时间）反复轮询不会重复记。
    expect(await c.collectLaunchesNow(), 0);
    expect(store.launchCountForGame(game.id), 1);

    // 关闭对话框回到今日清单：提示出现了，但没有任何账号被自动确认。
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    final account = game.servers.single.accounts.single;
    expect(c.viewFor(game, account).done, isFalse, reason: '启动事实不会自动标成已领完');
    // 启动提示挂在游戏名旁（左侧游戏卡 + 当前游戏卡各一处），不掺进每个账号的状态里。
    expect(find.text('今天启动过'), findsWidgets);
    expect(find.text('今天有启动 · 尚未确认'), findsNothing);
    final hintWidgets = tester.widgetList<Text>(find.text('今天启动过')).toList();
    expect(hintWidgets.length, lessThanOrEqualTo(2), reason: '两个账号也只按游戏显示，不按账号重复');
    expect(find.text('尚未确认'), findsWidgets, reason: '账号状态仍只表达「还没确认」');

    // 用户亲手确认仍然可以完成今日状态。
    await tester.ensureVisible(find.widgetWithText(FilledButton, '每日奖励已领完'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '每日奖励已领完'));
    await tester.pumpAndSettle();
    expect(find.text('今日已领完'), findsOneWidget);
    expect(find.text('今天启动过'), findsWidgets, reason: '确认领完后，游戏级的启动提示仍在，它只陈述启动过');
    expect(c.viewFor(game, account).done, isTrue);
    expect(store.launchCountForGame(game.id), 1, reason: '确认不会改动启动事实');
  });

  test('Android：未授权不采集；授权后补采今天事件、去重，关闭后停止', () async {
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_m2_android_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final fake = _FakePlatform(isAndroid: true);
    final store = LocalStore.open(':memory:', deviceId: 'android-test-device');
    addTearDown(store.close);
    var now = DateTime(2026, 12, 26, 20, 50);
    final c = AppController(store: store, now: () => now, platform: fake, dataDir: tmp.path);
    addTearDown(c.dispose);

    const pkg = 'com.miHoYo.Yuanshen';
    const cand = DiscoveryCandidate(
      id: 'android:package:$pkg',
      platform: 'android',
      kind: 'package',
      key: pkg,
      name: '原神',
      source: '已安装应用',
      detail: '$pkg · 原神',
      dictionaryId: 'genshin',
      recognized: true,
      iconPng: 'b64:$kTinyPngBase64',
    );
    final r = await c.adoptCandidate(cand);
    expect(r.created, isTrue);
    expect(c.games.single.name, '原神');
    expect(c.candidateGameId(cand), r.gameId);
    expect(store.linkFor('android', pkg)?.gameId, r.gameId);
    expect(c.iconFileFor(r.gameId), isNotNull, reason: 'b64 图标也能落到数据目录');

    int ms(DateTime local) => local.toUtc().millisecondsSinceEpoch;
    final t1 = ms(DateTime(2026, 12, 26, 20, 30));
    final t2 = ms(DateTime(2026, 12, 26, 20, 35));
    fake.events = [
      AndroidLaunchEvent(packageName: pkg, timestampMillis: t1),
      AndroidLaunchEvent(packageName: 'com.example.other', timestampMillis: ms(DateTime(2026, 12, 26, 20, 32))),
      AndroidLaunchEvent(packageName: pkg, timestampMillis: t2),
    ];

    // 默认关闭：不读系统事件。
    expect(await c.collectLaunchesNow(), 0);
    expect(fake.usageCalls, 0);
    expect(store.launchCountForGame(r.gameId), 0);

    // 开启：没授权时先弹系统页面，不读取；usageAccessGranted 为 false。
    await c.setTrackingEnabled(true);
    await c.collectLaunchesNow();
    expect(c.trackingEnabled, isTrue);
    expect(fake.openedSettings, isTrue);
    expect(c.usageAccessGranted, isFalse);
    expect(fake.usageCalls, 0);
    expect(store.launchCountForGame(r.gameId), 0);

    // 用户授权后回到应用：补采今天（本地零点以来）的已纳入游戏事件，别的包不算。
    fake.granted = true;
    await c.onAppResumed();
    expect(c.usageAccessGranted, isTrue);
    expect(fake.usageCalls, 1);
    expect(store.launchCountForGame(r.gameId), 2);
    expect(c.viewFor(c.games.single, c.games.single.servers.single.accounts.single).launchesToday, isTrue);
    expect(int.tryParse(store.setting('android_usage_cursor_ms')), now.millisecondsSinceEpoch + 1,
        reason: '游标只往前走，记到这次查询覆盖到的最后一毫秒');

    // 没有任何新事件，再次回到前台不会重复记。
    await c.onAppResumed();
    expect(fake.usageCalls, 2);
    expect(store.launchCountForGame(r.gameId), 2);

    // 时间往前走，多了一次新的切前台：只补这一条。
    final t3 = ms(DateTime(2026, 12, 26, 20, 55));
    fake.events = [
      ...fake.events,
      AndroidLaunchEvent(packageName: pkg, timestampMillis: t3),
    ];
    now = DateTime(2026, 12, 26, 20, 56);
    await c.onAppResumed();
    expect(fake.usageCalls, 3);
    expect(store.launchCountForGame(r.gameId), 3);

    // 关掉之后即使回到前台也不再采集。
    await c.setTrackingEnabled(false);
    fake.events = [
      ...fake.events,
      AndroidLaunchEvent(packageName: pkg, timestampMillis: ms(DateTime(2026, 12, 26, 20, 57))),
    ];
    now = DateTime(2026, 12, 26, 20, 58);
    await c.onAppResumed();
    expect(fake.usageCalls, 3);
    expect(store.launchCountForGame(r.gameId), 3);
  });

  testWidgets('发现对话框：手动选择的程序也能纳入；添加游戏要回主页面右上角「添加游戏」', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_m2_manual_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final fake = _FakePlatform(isWindows: true)..scanResult = const DiscoveryScan(sourcesChecked: 4);
    const manualKey = r'c:\games\star trail\star.exe';
    fake.pickedProgram = r'C:\Games\Star Trail\star.exe';
    fake.manual = const DiscoveryCandidate(
      id: 'windows:exe:$manualKey',
      platform: 'windows',
      kind: 'exe',
      key: manualKey,
      name: '星海物语',
      source: '手动选择',
      detail: r'C:\Games\Star Trail\star.exe',
    );

    final store = LocalStore.open(':memory:', deviceId: 'win-manual-device');
    addTearDown(store.close);
    final c = AppController(
      store: store,
      now: () => DateTime(2026, 12, 26, 21, 0),
      platform: fake,
      dataDir: tmp.path,
    );
    addTearDown(c.dispose);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.tap(find.text('发现本机游戏').first);
    await tester.pumpAndSettle();
    expect(find.text('纳入清单'), findsNothing, reason: '自动扫描没有找到候选');

    await tester.tap(find.text('选择程序…'));
    await tester.pumpAndSettle();
    expect(fake.inspectCalls, [fake.pickedProgram]);
    expect(find.text('星海物语'), findsOneWidget);
    expect(find.text('纳入清单'), findsOneWidget);

    await tester.ensureVisible(find.text('纳入清单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('纳入清单'));
    await tester.pumpAndSettle();
    final game = c.games.single;
    expect(game.name, '星海物语');
    expect(store.linkFor('windows', manualKey)?.gameId, game.id);
    expect(store.gameIconRef(game.id), isNull);
    expect(find.text('已在清单'), findsOneWidget);

    // 发现对话框里没有添加游戏的入口，而是指引回主页面点右上角的「添加游戏」。
    expect(find.text('手动输入游戏名'), findsNothing);
    expect(find.textContaining('请回到主页面，点右上角的「添加游戏」'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    expect(find.textContaining('请回到主页面，点右上角的'), findsNothing, reason: '点「完成」后发现对话框已关闭');

    // 主页面右上角的「添加游戏」才是手动添加入口。
    await tester.tap(find.widgetWithText(FilledButton, '添加游戏'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '游戏名称'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '游戏名称'), '绝区零');
    await tester.tap(find.widgetWithText(FilledButton, '添加游戏').last);
    await tester.pumpAndSettle();
    expect(c.games.map((g) => g.name).toList(), containsAll(['星海物语', '绝区零']));
    expect(c.games.length, 2);
  });
}
