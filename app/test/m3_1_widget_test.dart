import 'dart:io';

import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/main.dart';
import 'package:daily_gacha/platform/platform_services.dart';
import 'package:daily_gacha/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// M3-1：设备同步独立成页、Windows 左下角状态卡（可收纳 + 在线/已连接）、
/// 手机端今日页顶栏去重（没有「+」）与手机端发现提示。
class _AndroidPlatform extends NoopPlatformServices {
  const _AndroidPlatform();

  @override
  bool get isAndroid => true;
  @override
  bool get supportsDiscovery => true;
  @override
  bool get supportsLaunchMonitoring => true;
}

AppController _controller({String? game, PlatformServices platform = const NoopPlatformServices()}) {
  final store = LocalStore.open(':memory:', deviceId: 'win-ui-device');
  addTearDown(store.close);
  if (game != null) store.addGame(game);
  final c = AppController(
    store: store,
    now: () => DateTime(2026, 12, 27, 12, 0),
    platform: platform,
  );
  addTearDown(c.dispose);
  return c;
}

/// 让真实网络接口枚举 / 本机端口监听等真 IO 跑完，再回到 fake-async 刷新界面。
Future<void> _letRealAsync(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

String? _textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  testWidgets('Windows 左下角：离线可用说明默认收起，只显示离线与未开启；点一下才能展开原文，再点收起', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = _controller();
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    // 默认收起：只显示「离线」+「设备同步未开启」，没有原来的提醒正文。
    expect(_textOf(tester, 'side-sync-status'), '离线');
    expect(_textOf(tester, 'side-sync-detail'), '设备同步未开启');
    expect(find.text('离线可用'), findsNothing);
    expect(find.textContaining('记录优先存在本机；设备同步默认关闭。'), findsNothing);

    // 点状态卡展开：原来的「离线可用」说明还在，只是被收纳起来了。
    await tester.tap(find.byKey(const Key('side-sync-status-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('离线可用'), findsOneWidget);
    expect(find.textContaining('记录优先存在本机；设备同步默认关闭。'), findsOneWidget);
    expect(_textOf(tester, 'side-sync-status'), '离线');

    // 再点收起。
    await tester.tap(find.byKey(const Key('side-sync-status-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('离线可用'), findsNothing);
    expect(_textOf(tester, 'side-sync-status'), '离线');
  });

  testWidgets('Windows 左下角：开启同步显示在线；和真实设备同步一轮后显示已连接 1 台设备；关闭后回到离线', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tmp = Directory.systemTemp.createTempSync('daily_gacha_m3_1_widget_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final c = _controller();
    final dirB = Directory(p.join(tmp.path, 'b'))..createSync(recursive: true);
    final storeB = LocalStore.open(p.join(dirB.path, 'daily_gacha.db'), deviceId: 'device-phone');
    addTearDown(storeB.close);
    final eb = SyncEngine(
      store: storeB,
      dataDir: dirB.path,
      deviceName: () => '手机B',
      platformLabel: 'android',
      onChanged: () {},
      enableDiscovery: false,
    );
    addTearDown(() async {
      await eb.stop();
    });

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    expect(_textOf(tester, 'side-sync-status'), '离线');

    // 真端口：电脑开启同步 → 手机出配对码 → 电脑用配对码配对（会立刻同步一轮）。
    await tester.runAsync(() async {
      // testWidgets 默认把所有 HttpClient 请求拦成 400；这里确实要连本机回环端口，
      // 先暂时拿掉 mock，结束后还原。
      final saved = HttpOverrides.current;
      HttpOverrides.global = null;
      try {
        await c.setSyncEnabled(true);
        await eb.start();
        final invite = await eb.createInvite();
        await c.pairWithDevice(host: '127.0.0.1', port: eb.port!, code: invite.code);
      } finally {
        HttpOverrides.global = saved;
      }
    });
    await tester.pumpAndSettle();
    expect(c.syncRunning, isTrue);
    expect(c.syncConnectedDeviceCount, 1);
    expect(_textOf(tester, 'side-sync-status'), '在线');
    expect(_textOf(tester, 'side-sync-detail'), '已连接 1 台设备');

    await tester.runAsync(() async {
      await c.setSyncEnabled(false);
    });
    await tester.pumpAndSettle();
    expect(_textOf(tester, 'side-sync-status'), '离线');
    expect(_textOf(tester, 'side-sync-detail'), '设备同步未开启');
  });

  testWidgets('手机端 390×844：顶栏没有「+」；今日页自己的「添加游戏」还在；发现提示不再提右上角；顶栏「同步」进独立页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = _controller(game: '原神', platform: const _AndroidPlatform());
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    // 顶栏：今日 / 日历 / 同步 / 设置 四个入口；右上角那个 + 已删掉，布局不溢出。
    expect(find.byTooltip('添加游戏'), findsNothing);
    expect(find.byIcon(Icons.add_circle_outline_rounded), findsNothing);
    expect(find.widgetWithText(TextButton, '同步'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 今日页里自己的添加入口还在，没有误删。
    expect(find.widgetWithText(FilledButton, '添加游戏'), findsOneWidget);
    expect(find.text('发现本机游戏'), findsWidgets);

    await tester.ensureVisible(find.text('发现本机游戏').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('发现本机游戏').first);
    await _letRealAsync(tester);

    // 手机端提示指向页面里的「添加游戏」，不再提顶栏的「+」或「右上角」。
    expect(find.textContaining('请回到主页面，点页面里的「添加游戏」'), findsOneWidget);
    expect(find.textContaining('右上角'), findsNothing);
    expect(find.textContaining('「+」'), findsNothing);
    expect(find.textContaining('从本机全部已安装应用里选择'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();

    // 顶栏「同步」进入设备同步独立页（有开关，没有桌面侧栏状态卡）。
    await tester.tap(find.widgetWithText(TextButton, '同步'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync-enabled-switch')), findsOneWidget);
    expect(find.text('设备同步'), findsWidgets);
    expect(find.byKey(const Key('side-sync-status')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机空清单：发现提示指向页面里的「手动添加游戏」', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = _controller(platform: const _AndroidPlatform());
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(OutlinedButton, '手动添加游戏'), findsOneWidget);
    await tester.tap(find.text('发现本机游戏').first);
    await _letRealAsync(tester);

    expect(find.textContaining('请回到主页面，点「手动添加游戏」'), findsOneWidget);
    expect(find.textContaining('右上角'), findsNothing);
    expect(find.textContaining('「+」'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
