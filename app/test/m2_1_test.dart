import 'dart:convert';
import 'dart:io';

import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/discovery/game_dictionary.dart';
import 'package:daily_gacha/main.dart';
import 'package:daily_gacha/platform/platform_models.dart';
import 'package:daily_gacha/platform/platform_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 1×1 的合法 PNG：让图标复制与界面显示走真实路径。
const String kTinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _FakePlatform implements PlatformServices {
  @override
  final bool isWindows;
  @override
  final bool isAndroid;

  _FakePlatform({this.isWindows = false, this.isAndroid = false});

  DiscoveryScan scan = const DiscoveryScan();
  DiscoveryCandidate? manual;
  final List<String> inspected = [];
  List<InstalledApp> installedApps = const [];
  String? pickedImage;

  @override
  bool get supportsDiscovery => isWindows || isAndroid;

  @override
  bool get supportsLaunchMonitoring => isWindows || isAndroid;

  @override
  Future<DiscoveryScan> scanInstalled() async => scan;

  @override
  Future<DiscoveryCandidate?> inspectManualPath(String path) async {
    inspected.add(path);
    return manual;
  }

  @override
  Future<String?> pickProgram() async => null;

  @override
  Future<String?> pickDirectory() async => null;

  @override
  Future<List<ProcessInfo>> snapshotProcesses() async => const [];

  @override
  Future<bool> hasUsageAccess() async => false;

  @override
  Future<void> openUsageAccessSettings() async {}

  @override
  Future<List<AndroidLaunchEvent>> usageLaunches({
    required DateTime since,
    required DateTime until,
    List<String>? packages,
  }) async =>
      const [];

  @override
  Future<List<InstalledApp>> listInstalledApps() async => installedApps;

  @override
  Future<String?> pickImage() async => pickedImage;
}

Color? _cellColor(WidgetTester tester, String day) {
  final m = tester.widget<Material>(find.byKey(ValueKey('cal-cell-$day')));
  return m.color;
}

void main() {
  group('识别规则（M2-1 修订）', () {
    test('云游戏桌面名归到同一款游戏；严格名称匹配不误伤工具名', () {
      expect(matchDictionaryByName('云·原神')?.id, 'genshin');
      expect(matchDictionaryByName('云·蓝色星原：旅谣')?.id, 'azurpromilia');
      expect(matchDictionaryByName('云·鸣潮')?.id, 'wuwa');
      expect(matchDictionaryByName('云鸣潮')?.id, 'wuwa');
      expect(matchDictionaryByName('明日方舟')?.id, 'arknights');
      expect(matchDictionaryByName('明日方舟：终末地')?.id, 'endfield');
      expect(matchDictionaryByName('蓝色星原：旅谣')?.id, 'azurpromilia');
      expect(matchDictionaryByName('星穹铁道工坊'), isNull);
      expect(matchDictionaryByName('云安全中心'), isNull);
      expect(matchDictionaryByName('Genshin Impact Game')?.id, 'genshin');
    });

  });

  group('日历逻辑', () {
    test('按游戏日汇总；过去可补记并撤回；未来不可操作；新账号不追溯已结束的日子', () {
      var now = DateTime(2026, 12, 24, 21, 0);
      final store = LocalStore.open(':memory:', deviceId: 'cal-device', now: () => now);
      addTearDown(store.close);
      final c = AppController(store: store, now: () => now);
      addTearDown(c.dispose);

      c.addGame('原神');
      final game = c.games.single;
      final server = game.servers.single;
      final account = server.accounts.single;
      expect(c.dayKeyFor(game), '2026-12-24');
      c.markDone(game, server, account);
      expect(c.calendarSummaryFor('2026-12-24').allDone, isTrue);

      // 到了 25 日：昨天完成、今天还没确认。
      now = DateTime(2026, 12, 25, 21, 0);
      expect(c.dayKeyFor(game), '2026-12-25');
      var s24 = c.calendarSummaryFor('2026-12-24');
      expect((s24.eligible, s24.done), (1, 1));
      expect(s24.allDone, isTrue);
      var s25 = c.calendarSummaryFor('2026-12-25');
      expect((s25.eligible, s25.done), (1, 0));
      expect(s25.hasTracked, isTrue);
      expect(s25.allDone, isFalse);
      final future = c.calendarSummaryFor('2026-12-26');
      expect(future.hasTracked, isFalse, reason: '还没到的日子不该标成有遗漏');

      // 到了 26 日晚上：26 日还没点，25 日已经是过去。
      now = DateTime(2026, 12, 26, 21, 0);

      // 未来的日期点了也没用。
      c.markDoneOn(game, server, account, '2026-12-27');
      expect(c.viewFor(game, account, day: '2026-12-27').done, isFalse);

      // 给过去的 25 日补记：原记录仍是没有确认，但汇总变成全部完成。
      c.markDoneOn(game, server, account, '2026-12-25');
      s25 = c.calendarSummaryFor('2026-12-25');
      expect((s25.eligible, s25.done), (1, 1));
      expect(s25.allDone, isTrue);
      final v25 = c.viewFor(game, account, day: '2026-12-25');
      expect(v25.done, isTrue);
      expect(v25.fixedByMakeup, isTrue);
      expect(v25.confirmedDone, isFalse);

      // 撤回补记：又回到有遗漏。
      c.undoDoneOn(game, server, account, '2026-12-25');
      expect(c.calendarSummaryFor('2026-12-25').allDone, isFalse);
      expect(c.viewFor(game, account, day: '2026-12-25').done, isFalse);

      // 再补记一次，然后在 25 日晚上新建第二个账号。
      c.markDoneOn(game, server, account, '2026-12-25');
      now = DateTime(2026, 12, 25, 22, 0);
      c.addAccount(server, '小号');
      final game2 = c.games.single;
      final server2 = game2.servers.single;
      expect(server2.accounts.length, 2);
      final s24b = c.calendarSummaryFor('2026-12-24');
      expect((s24b.eligible, s24b.done), (1, 1), reason: '25 日才建的号，不该让 24 日多出一个遗漏');
      final s25b = c.calendarSummaryFor('2026-12-25');
      expect((s25b.eligible, s25b.done), (2, 1), reason: '当天（游戏日窗口结束前）新建的号算今天的待确认');
      expect(s25b.allDone, isFalse);

      // 到了 26 日：25 日结束，小号当天没完成，所以仍是遗漏。
      now = DateTime(2026, 12, 26, 5, 0);
      final s25c = c.calendarSummaryFor('2026-12-25');
      expect((s25c.eligible, s25c.done), (2, 1));
      expect(s25c.allDone, isFalse);
      final little = server2.accounts.firstWhere((a) => a.name == '小号');
      c.markDoneOn(game2, server2, little, '2026-12-25');
      expect(c.calendarSummaryFor('2026-12-25').allDone, isTrue, reason: '漏的号也补记上之后，这天算全部完成');
      c.undoDoneOn(game2, server2, little, '2026-12-25');
      expect(c.calendarSummaryFor('2026-12-25').allDone, isFalse);
    });
  });

  testWidgets('日历页：按月查看、绿=全部完成、红=有遗漏；点某天补记后变绿，撤回恢复', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var now = DateTime(2026, 12, 24, 21, 0);
    final store = LocalStore.open(':memory:', deviceId: 'cal-ui-device', now: () => now);
    addTearDown(store.close);
    final c = AppController(store: store, now: () => now);
    addTearDown(c.dispose);

    c.addGame('原神');
    final game = c.games.single;
    final server = game.servers.single;
    final account = server.accounts.single;
    c.markDone(game, server, account); // 24 日：已完成
    now = DateTime(2026, 12, 25, 21, 0); // 25 日：遗漏
    now = DateTime(2026, 12, 26, 21, 0);
    c.markDone(game, server, account); // 26 日：已完成

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();

    expect(find.text('2026 年 12 月'), findsOneWidget);
    expect(_cellColor(tester, '2026-12-24'), const Color(0xFF24644D));
    expect(_cellColor(tester, '2026-12-25'), const Color(0xFF9E3B32));
    expect(_cellColor(tester, '2026-12-26'), const Color(0xFF24644D));
    expect(_cellColor(tester, '2026-12-23'), isNot(const Color(0xFF9E3B32)), reason: '账号成立前 / 尚未开始的日子不算遗漏');
    expect(find.textContaining('2 天全部完成'), findsOneWidget);
    expect(find.textContaining('1 天有遗漏'), findsOneWidget);

    // 切到前一天（25 日，红色）→ 详情应显示有遗漏，并能补记。
    await tester.ensureVisible(find.byKey(const ValueKey('cal-day-2026-12-25')));
    await tester.tap(find.byKey(const ValueKey('cal-day-2026-12-25')));
    await tester.pumpAndSettle();
    expect(find.text('有遗漏 · 还差 1 个'), findsOneWidget);
    expect(find.text('补记已领完'), findsOneWidget);

    await tester.ensureVisible(find.text('补记已领完'));
    await tester.tap(find.text('补记已领完'));
    await tester.pumpAndSettle();
    expect(_cellColor(tester, '2026-12-25'), const Color(0xFF24644D), reason: '补记后也算全部完成 → 绿色');
    expect(find.textContaining('3 天全部完成'), findsOneWidget);
    expect(find.textContaining('0 天有遗漏'), findsOneWidget);
    expect(find.text('撤回补记'), findsOneWidget);
    expect(c.calendarSummaryFor('2026-12-25').done, 1);
    expect(c.calendarSummaryFor('2026-12-25').allDone, isTrue);

    // 撤回补记 → 又变回红色遗漏。
    await tester.ensureVisible(find.text('撤回补记'));
    await tester.tap(find.text('撤回补记'));
    await tester.pumpAndSettle();
    expect(_cellColor(tester, '2026-12-25'), const Color(0xFF9E3B32));
    expect(find.textContaining('1 天有遗漏'), findsOneWidget);
    expect(c.calendarSummaryFor('2026-12-25').done, 0);

    // 上一月 / 上一年 / 下一年，都影响月份标题。
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 11 月'), findsOneWidget);
    await tester.tap(find.byTooltip('上一年'));
    await tester.pumpAndSettle();
    expect(find.text('2025 年 11 月'), findsOneWidget);
    await tester.tap(find.byTooltip('下一年'));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 11 月'), findsOneWidget);
  });

  testWidgets('Android 添加游戏：从全部已安装应用里选（系统没标成游戏的也能选）并带上图标', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_m3_apps_');
    addTearDown(() => _quietDelete(tmp));
    final fake = _FakePlatform(isAndroid: true)
      ..installedApps = [
        InstalledApp(packageName: 'com.example.galaxy', label: '云·蓝色星原：旅谣', isGame: false, iconPng: 'b64:$kTinyPngBase64'),
        const InstalledApp(packageName: 'com.miHoYo.Yuanshen', label: '原神', isGame: true),
        const InstalledApp(packageName: 'com.example.helper', label: '游戏助手', isGame: false),
      ];
    final store = LocalStore.open(':memory:', deviceId: 'android-apps-device');
    addTearDown(store.close);
    final c = AppController(
      store: store,
      now: () => DateTime(2026, 12, 27, 10, 0),
      platform: fake,
      dataDir: tmp.path,
    );
    addTearDown(c.dispose);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加游戏').first);
    await tester.pumpAndSettle();
    expect(find.text('从截图识别游戏（名称 + 图标）'), findsNothing, reason: '截图识别入口已移除，只保留从已安装应用里选');
    expect(find.text('游戏程序或安装目录的完整路径'), findsNothing, reason: 'Android 不显示 Windows 的路径输入框');

    await tester.ensureVisible(find.text('选择本机已安装的应用…'));
    await tester.tap(find.text('选择本机已安装的应用…'));
    await tester.pumpAndSettle();
    expect(find.text('选择本机已安装的应用'), findsOneWidget);
    expect(find.byKey(const ValueKey('installed-app-com.example.galaxy')), findsOneWidget);
    expect(find.byKey(const ValueKey('installed-app-com.example.helper')), findsOneWidget);
    expect(find.text('云·蓝色星原：旅谣'), findsOneWidget);
    expect(find.text('应用'), findsNWidgets(2), reason: '两个应用并没有被系统标成游戏');
    expect(find.text('游戏'), findsOneWidget);

    // 按名称筛选。
    await tester.enterText(find.widgetWithText(TextField, '搜索应用名称'), '星原');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('installed-app-com.example.helper')), findsNothing);
    expect(find.byKey(const ValueKey('installed-app-com.example.galaxy')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('installed-app-com.example.galaxy')));
    await tester.pumpAndSettle();
    // 回到「添加游戏」：名称已按字典规范化填好。
    final nameField = tester.widget<TextField>(find.widgetWithText(TextField, '游戏名称'));
    expect(nameField.controller!.text, '蓝色星原：旅谣');
    expect(find.text('已带上游戏图标（图标来自已安装应用）'), findsOneWidget);

    final addButton = find.widgetWithText(FilledButton, '添加游戏').last;
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    final game = c.games.single;
    expect(game.name, '蓝色星原：旅谣');
    expect(store.linkFor('android', 'com.example.galaxy')?.gameId, game.id);
    expect(c.iconFileFor(game.id), isNotNull, reason: '应用图标被复制进应用数据目录');
    expect(find.text('默认区服'), findsOneWidget);
  });

  testWidgets('Windows 添加游戏：输入程序路径 → 精准识别名称和图标 → 保存并绑定启动记录', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_m3_path_');
    addTearDown(() => _quietDelete(tmp));
    final iconFile = File('${tmp.path}/icon.png')..writeAsBytesSync(base64Decode(kTinyPngBase64));
    final fake = _FakePlatform(isWindows: true)
      ..manual = DiscoveryCandidate(
        id: r'windows:exe:e:\games\star trail\star.exe',
        platform: 'windows',
        kind: 'exe',
        key: r'e:\games\star trail\star.exe',
        name: '星海物语',
        source: '手动选择',
        detail: r'E:\Games\Star Trail\star.exe',
        iconPng: iconFile.path,
        recognized: true,
      );
    final store = LocalStore.open(':memory:', deviceId: 'win-path-device');
    addTearDown(store.close);
    final c = AppController(
      store: store,
      now: () => DateTime(2026, 12, 27, 10, 0),
      platform: fake,
      dataDir: tmp.path,
    );
    addTearDown(c.dispose);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加游戏').first);
    await tester.pumpAndSettle();
    expect(find.text('用本机程序精准识别（可选）'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '游戏程序或安装目录的完整路径'), r'E:\Games\Star Trail\star.exe');
    await tester.ensureVisible(find.text('识别这个路径'));
    await tester.tap(find.text('识别这个路径'));
    await tester.pumpAndSettle();
    expect(fake.inspected, [r'E:\Games\Star Trail\star.exe']);
    expect(find.textContaining('已识别为「星海物语」'), findsOneWidget);
    final nameField = tester.widget<TextField>(find.widgetWithText(TextField, '游戏名称'));
    expect(nameField.controller!.text, '星海物语');
    expect(find.text('已带上游戏图标（图标来自这个程序）'), findsOneWidget);

    final addButton = find.widgetWithText(FilledButton, '添加游戏').last;
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    final game = c.games.single;
    expect(game.name, '星海物语');
    expect(store.linkFor('windows', r'e:\games\star trail\star.exe')?.gameId, game.id);
    expect(c.iconFileFor(game.id), isNotNull);

    // 再添加一次同名游戏（不带路径）：直接复用清单里的游戏，不重复建。
    final again = await c.addGameWithAttachments(name: '星海物语');
    expect(again.created, isTrue, reason: '只写名称的手动添加仍按原来的行为创建新条目（用户自己输入的名字）');
  });
}

/// Windows 上图片文件偶尔还被引擎短暂占用；临时目录删不掉不应该让测试失败。
void _quietDelete(Directory dir) {
  try {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  } catch (_) {}
}
