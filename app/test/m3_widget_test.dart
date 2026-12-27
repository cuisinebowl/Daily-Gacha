import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/main.dart';
import 'package:daily_gacha/platform/platform_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 只测界面路径：AppController + 内存库 + Noop 平台（不碰注册表/进程）。
AppController _controller() {
  final store = LocalStore.open(':memory:', deviceId: 'win-ui-device');
  addTearDown(store.close);
  final c = AppController(
    store: store,
    now: () => DateTime(2026, 12, 27, 12, 0),
    platform: const NoopPlatformServices(),
  );
  addTearDown(c.dispose);
  return c;
}

/// 同步页里的部分操作会等真实网络接口枚举（NetworkInterface.list）完成；
/// fake-async 的 pumpAndSettle 不会等这种真 IO，这里先让真实事件循环跑一小会儿再刷界面。
Future<void> _letRealAsync(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('设备同步是主导航里的独立页面：设置里不再有入口；默认关闭；改名生效；关闭时配对码按钮不可用', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = _controller();
    expect(c.syncEnabled, isFalse, reason: '同步默认关闭');
    expect(c.syncRunning, isFalse);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    // 设置页不再有设备同步卡片和入口（M3-1 起设备同步是主导航的独立页面）。
    expect(find.text('多设备同步'), findsNothing);
    expect(find.byKey(const Key('open-sync-page')), findsNothing);
    expect(find.textContaining('「设备同步」页'), findsWidgets);

    // 从左侧主导航直接进入「设备同步」。
    await tester.tap(find.text('设备同步').first);
    await tester.pumpAndSettle();

    // 左侧导航 + 页面标题各一个「设备同步」。
    expect(find.text('设备同步'), findsNWidgets(2));
    final sw = tester.widget<Switch>(find.byKey(const Key('sync-enabled-switch')));
    expect(sw.value, isFalse);
    expect(find.textContaining('已关闭（默认）。开启后才会在局域网监听'), findsOneWidget);
    expect(find.textContaining('还没有已配对设备'), findsOneWidget);
    // 关闭状态下「生成配对码」是禁用按钮（onPressed 为 null）。
    final inviteButton = tester.widget<FilledButton>(
      find.ancestor(of: find.text('生成配对码'), matching: find.byType(FilledButton)),
    );
    expect(inviteButton.onPressed, isNull);

    // 改名：写回设置并在界面显示。
    await tester.ensureVisible(find.widgetWithText(TextButton, '改名'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '改名'));
    await tester.pumpAndSettle();
    expect(find.text('设备名称'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('sync-device-name-field')), '客厅电脑');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(c.deviceName, '客厅电脑');
    expect(find.textContaining('客厅电脑 · '), findsOneWidget);

    // 空名字保存无效：保持原名。
    await tester.tap(find.widgetWithText(TextButton, '改名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('sync-device-name-field')), '   ');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(c.deviceName, '客厅电脑');
  });

  testWidgets('开启同步后显示在线状态与监听端口；生成一次性配对码；添加设备对话框校验地址与配对码', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = _controller();
    expect(c.syncEnabled, isFalse);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设备同步').first);
    await tester.pumpAndSettle();
    // 默认关闭：左下角状态卡显示离线、同步未开启。
    expect(tester.widget<Text>(find.byKey(const Key('side-sync-status'))).data, '离线');
    expect(tester.widget<Text>(find.byKey(const Key('side-sync-detail'))).data, '设备同步未开启');

    // 真正绑定一个本地端口（等真实异步 IO 完成后再回到 fake-async 的界面断言）。
    await tester.runAsync(() async {
      await c.setSyncEnabled(true);
    });
    await tester.pumpAndSettle();
    expect(c.syncRunning, isTrue);
    expect(c.syncPort, isNotNull);
    expect(c.syncEnabled, isTrue);
    expect(tester.widget<Switch>(find.byKey(const Key('sync-enabled-switch'))).value, isTrue);
    expect(find.textContaining('正在监听端口 ${c.syncPort}'), findsOneWidget);
    // 开启并监听后：左下角显示在线；还没有设备同步往来时是「暂无设备连接」。
    expect(tester.widget<Text>(find.byKey(const Key('side-sync-status'))).data, '在线');
    expect(tester.widget<Text>(find.byKey(const Key('side-sync-detail'))).data, '暂无设备连接');

    // 生成 6 位一次性配对码，界面显示出来。
    await tester.ensureVisible(find.widgetWithText(FilledButton, '生成配对码'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '生成配对码'));
    await _letRealAsync(tester);
    final code = tester.widget<SelectableText>(find.byKey(const Key('sync-invite-code'))).data;
    expect(code, matches(RegExp(r'^\d{6}$')));
    expect(find.textContaining('5 分钟内有效（到 '), findsOneWidget);

    // 添加已配对设备：对话框里的地址、配对码校验先于网络请求。
    await tester.ensureVisible(find.byKey(const Key('sync-add-peer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync-add-peer')));
    await _letRealAsync(tester);
    expect(find.byKey(const Key('sync-search-nearby')), findsOneWidget);
    expect(find.byKey(const Key('sync-peer-address-field')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('sync-peer-address-field')), '不是地址');
    await tester.enterText(find.byKey(const Key('sync-peer-code-field')), '123');
    await tester.tap(find.byKey(const Key('sync-pair-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('地址格式不对，应像 192.168.1.23:47821'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('sync-peer-address-field')), '192.168.1.50:47821');
    await tester.tap(find.byKey(const Key('sync-pair-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('配对码是对方设备上显示的 6 位数字'), findsOneWidget);

    // 取消后回到同步页；已配对设备仍为空（没有向任何地址发出过请求）。
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.textContaining('还没有已配对设备'), findsOneWidget);
    expect(c.syncPeers, isEmpty);

    // 关闭开关：停止监听，回到初始文案。
    await tester.ensureVisible(find.byKey(const Key('sync-enabled-switch')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await c.setSyncEnabled(false);
    });
    await tester.pumpAndSettle();
    expect(c.syncRunning, isFalse);
    expect(c.syncEnabled, isFalse);
    expect(find.textContaining('已关闭（默认）'), findsWidgets);
    expect(tester.widget<Text>(find.byKey(const Key('side-sync-status'))).data, '离线');
    expect(tester.widget<Text>(find.byKey(const Key('side-sync-detail'))).data, '设备同步未开启');
  });
}
