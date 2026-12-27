import 'dart:convert';
import 'dart:io';

import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/main.dart';
import 'package:daily_gacha/platform/platform_models.dart';
import 'package:daily_gacha/platform/platform_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 1×1 的合法 PNG：让图标校验、保存和界面显示走真实路径。
const String _tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _FakePlatform implements PlatformServices {
  @override
  final bool isWindows;
  @override
  final bool isAndroid;

  _FakePlatform({this.isWindows = false, this.isAndroid = false});

  DiscoveryScan scanResult = const DiscoveryScan();
  DiscoveryCandidate? manual;
  final List<String> inspectCalls = [];
  String? pickedProgram;
  String? pickedDirectory;
  String? pickedImage;

  @override
  bool get supportsDiscovery => isWindows || isAndroid;
  @override
  bool get supportsLaunchMonitoring => isWindows || isAndroid;

  @override
  Future<DiscoveryScan> scanInstalled() async => scanResult;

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
  Future<String?> pickImage() async => pickedImage;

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
  Future<List<InstalledApp>> listInstalledApps() async => const [];
}

Directory _tempDir(String prefix) {
  final d = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

File _writePng(Directory dir, String name) =>
    File('${dir.path}/$name')..writeAsBytesSync(base64Decode(_tinyPngBase64));

void main() {
  test('发现本机游戏会带回手动定位的程序，以及从全部应用里选过的应用', () async {
    var now = DateTime(2026, 12, 27, 10, 0);
    final tmp = _tempDir('daily_gacha_m22_');

    // Windows：添加游戏时用「精准识别」绑定的程序，扫描之后仍然出现在发现列表里。
    final fake = _FakePlatform(isWindows: true)
      ..scanResult = const DiscoveryScan(
        candidates: [
          DiscoveryCandidate(
            id: 'd:exe',
            platform: 'windows',
            kind: 'exe',
            key: r'd:\mihoyo launcher\games\genshin impact game\yuanshen.exe',
            name: '原神',
            source: '注册表',
            detail: r'D:\miHoYo Launcher\games\Genshin Impact Game\YuanShen.exe',
            dictionaryId: 'genshin',
            recognized: true,
          ),
        ],
        sourcesChecked: 31,
      );
    final store = LocalStore.open(':memory:', deviceId: 'm22-win', now: () => now);
    final c = AppController(store: store, now: () => now, platform: fake, dataDir: tmp.path);
    addTearDown(c.dispose);

    final manual = DiscoveryCandidate(
      id: 'manual:exe',
      platform: 'windows',
      kind: 'exe',
      key: r'e:\games\star trail\star.exe',
      name: '星海物语',
      source: '手动选择',
      detail: r'E:\Games\Star Trail\star.exe',
      iconPng: _writePng(tmp, 'manual.png').path,
      recognized: false,
    );
    final added = await c.addGameWithAttachments(name: '星海物语', candidate: manual);
    await c.scanDiscovery();
    final scan = c.lastScan!;

    expect(scan.sourcesChecked, 31);
    expect(scan.candidates.where((x) => x.name == '原神').length, 1);
    final restored = scan.candidates.singleWhere((x) => x.name == '星海物语');
    expect(restored.platform, 'windows');
    expect(restored.kind, 'exe');
    expect(restored.key, manual.key);
    expect(restored.detail, manual.detail);
    expect(restored.source, '手动定位');
    expect(c.candidateGameId(restored), added.gameId);
    // 新纳入的星海物语还能看到刚保存的图标文件。
    expect(c.iconFileFor(added.gameId), isNotNull);

    // Android：从「全部已安装应用」里手动选进来的应用（系统没标成游戏、名字带云），
    // 下次扫描仍然留在发现列表里，而不是只能靠桌面入口再找一次。
    final tmp2 = _tempDir('daily_gacha_m22_android_');
    final fakeA = _FakePlatform(isAndroid: true)
      ..scanResult = const DiscoveryScan(candidates: [], sourcesChecked: 9);
    final storeA = LocalStore.open(':memory:', deviceId: 'm22-android', now: () => now);
    final ca = AppController(store: storeA, now: () => now, platform: fakeA, dataDir: tmp2.path);
    addTearDown(ca.dispose);

    final appAdded = await ca.adoptInstalledApp(const InstalledApp(
      packageName: 'com.example.cloudgalaxy',
      label: '云·蓝色星原：旅谣',
      isGame: false,
      iconPng: 'b64:$_tinyPngBase64',
    ));
    await ca.scanDiscovery();
    final restoredA = ca.lastScan!.candidates.singleWhere((x) => x.key == 'com.example.cloudgalaxy');
    expect(restoredA.name, '蓝色星原：旅谣');
    expect(restoredA.source, '已选应用');
    expect(restoredA.recognized, isTrue);
    expect(restoredA.detail, 'com.example.cloudgalaxy');
    expect(ca.candidateGameId(restoredA), appAdded.gameId);
  });

  testWidgets('编辑游戏：可以改自定义名字和图标，也能恢复自动图标', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = _tempDir('daily_gacha_m22_edit_');
    final iconFile = _writePng(tmp, 'my_icon.png');
    final fake = _FakePlatform(isWindows: true)..pickedImage = iconFile.path;
    final now = DateTime(2026, 12, 27, 10, 0);
    final store = LocalStore.open(':memory:', deviceId: 'm22-edit', now: () => now);
    final c = AppController(store: store, now: () => now, platform: fake, dataDir: tmp.path);
    addTearDown(c.dispose);
    final gid = c.addGame('原神');
    final storeIcons = Directory('${tmp.path}/icons');
    expect(storeIcons.existsSync(), isFalse);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('原神'), findsWidgets);

    await tester.tap(find.widgetWithText(OutlinedButton, '编辑游戏'));
    await tester.pumpAndSettle();
    expect(find.text('编辑「原神」'), findsOneWidget);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, '游戏名称')).controller!.text, '原神');

    // 改名字：保存后标题、列表和游戏本身都跟着变。
    await tester.enterText(find.widgetWithText(TextField, '游戏名称'), '提瓦特');
    await tester.tap(find.widgetWithText(OutlinedButton, '保存名称'));
    await tester.pumpAndSettle();
    expect(c.games.single.name, '提瓦特');
    expect(find.text('已把游戏名称改为「提瓦特」'), findsOneWidget);
    expect(find.text('编辑「提瓦特」'), findsOneWidget);

    // 空名字被拦下，不改任何东西。
    await tester.enterText(find.widgetWithText(TextField, '游戏名称'), '   ');
    await tester.tap(find.widgetWithText(OutlinedButton, '保存名称'));
    await tester.pumpAndSettle();
    expect(find.text('游戏名称不能为空'), findsOneWidget);
    expect(c.games.single.name, '提瓦特');

    // 换图标：选一张图，走真实的解码 + 保存路径。
    expect(c.iconFileFor(gid), isNull);
    await tester.ensureVisible(find.text('更换图标…'));
    await tester.tap(find.text('更换图标…'));
    await tester.pump();
    for (var i = 0; i < 100 && c.iconFileFor(gid) == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final custom = c.iconFileFor(gid);
    expect(custom, isNotNull);
    expect(File(custom!).readAsBytesSync(), base64Decode(_tinyPngBase64));
    expect(find.text('已更换游戏图标'), findsOneWidget);

    // 恢复自动图标：这款游戏没有绑定过带图标的来源，回到默认图标（清空引用）。
    await tester.ensureVisible(find.text('恢复自动图标'));
    await tester.tap(find.text('恢复自动图标'));
    await tester.pumpAndSettle();
    expect(c.iconFileFor(gid), isNull);
    expect(find.textContaining('已恢复自动识别的图标'), findsOneWidget);
  });

  testWidgets('添加游戏：浏览程序…走选 .exe 的通道并把识别结果填进表单', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = _tempDir('daily_gacha_m22_browse_');
    const exePath = r'E:\Games\Star Trail\Star.exe';
    final fake = _FakePlatform(isWindows: true)
      ..pickedProgram = exePath
      ..pickedDirectory = r'E:\Games\Unknown Dir'
      ..manual = const DiscoveryCandidate(
        id: 'manual:exe',
        platform: 'windows',
        kind: 'exe',
        key: r'e:\games\star trail\star.exe',
        name: '星海物语',
        detail: exePath,
        source: '手动选择',
        recognized: true,
      );
    final now = DateTime(2026, 12, 27, 10, 0);
    final store = LocalStore.open(':memory:', deviceId: 'm22-browse', now: () => now);
    final c = AppController(store: store, now: () => now, platform: fake, dataDir: tmp.path);
    addTearDown(c.dispose);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '添加游戏'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('浏览程序…'));
    await tester.tap(find.text('浏览程序…'));
    await tester.pumpAndSettle();
    expect(fake.inspectCalls, [exePath]);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, '游戏名称')).controller!.text, '星海物语');

    await tester.enterText(find.widgetWithText(TextField, '游戏名称'), '');
    await tester.ensureVisible(find.text('浏览目录…'));
    await tester.tap(find.text('浏览目录…'));
    await tester.pumpAndSettle();
    expect(fake.inspectCalls, [exePath, r'E:\Games\Unknown Dir']);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, '游戏名称')).controller!.text, '星海物语');
  });

  testWidgets('发现本机游戏列表会显示手动定位添加过的游戏（已在清单）', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = _tempDir('daily_gacha_m22_discover_');
    const exePath = r'E:\Games\Star Trail\Star.exe';
    final fake = _FakePlatform(isWindows: true)..scanResult = const DiscoveryScan(sourcesChecked: 12);
    final now = DateTime(2026, 12, 27, 10, 0);
    final store = LocalStore.open(':memory:', deviceId: 'm22-disc', now: () => now);
    final c = AppController(store: store, now: () => now, platform: fake, dataDir: tmp.path);
    addTearDown(c.dispose);
    final added = await c.addGameWithAttachments(
      name: '星海物语',
      candidate: const DiscoveryCandidate(
        id: 'manual:exe',
        platform: 'windows',
        kind: 'exe',
        key: r'e:\games\star trail\star.exe',
        name: '星海物语',
        detail: exePath,
        source: '手动选择',
        recognized: false,
      ),
    );

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '发现本机游戏'));
    await tester.pumpAndSettle();

    expect(find.text('星海物语'), findsWidgets);
    expect(find.text('手动定位'), findsOneWidget);
    expect(find.text(exePath), findsOneWidget);
    expect(find.text('已在清单'), findsOneWidget);
    expect(find.text('纳入清单'), findsNothing);
    expect(c.candidateGameId(c.lastScan!.candidates.single), added.gameId);
  });
}
