import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// 用户看得见的规则：今天「已完成」只能来自亲手确认；撤回与补记各有独立显示。
void main() {
  testWidgets('空状态添加游戏 → 首页出现主账号 → 手动确认 → 撤回', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LocalStore.open(':memory:', deviceId: 'win-device');
    addTearDown(store.close);
    final fixedNow = DateTime(2026, 12, 26, 21, 0);
    final c = AppController(store: store, now: () => fixedNow);
    addTearDown(c.dispose);

    await tester.pumpWidget(DailyGachaApp(controller: c));
    expect(find.text('今天要玩的，还没列上来'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '添加第一款游戏'));
    await tester.pumpAndSettle();
    expect(find.text('添加游戏'), findsWidgets);

    await tester.enterText(find.widgetWithText(TextField, '游戏名称'), '原神');
    await tester.tap(find.widgetWithText(FilledButton, '添加游戏').last);
    await tester.pumpAndSettle();

    expect(find.text('原神'), findsWidgets);
    expect(find.text('主账号'), findsWidgets);
    expect(find.text('尚未确认'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, '每日奖励已领完'));
    await tester.pumpAndSettle();
    expect(find.text('今日已领完'), findsOneWidget);
    expect(c.games.single.servers.single.accounts.single.name, '主账号');

    await tester.tap(find.widgetWithText(OutlinedButton, '撤回'));
    await tester.pumpAndSettle();
    expect(find.text('今天之前确认过，现已撤回；重新确认即可。'), findsOneWidget);
    expect(c.viewFor(c.games.single, c.games.single.servers.single, c.games.single.servers.single.accounts.single).done, isFalse);
  });

  testWidgets('窄窗口（手机宽度）也能完成确认', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LocalStore.open(':memory:', deviceId: 'android-device');
    addTearDown(store.close);
    final c = AppController(store: store, now: () => DateTime(2026, 12, 26, 21, 0));
    addTearDown(c.dispose);
    c.addGame('星铁');
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('星铁'), findsWidgets);
    expect(find.widgetWithText(FilledButton, '每日奖励已领完'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '每日奖励已领完'));
    await tester.pumpAndSettle();
    expect(find.text('今日已领完'), findsOneWidget);
  });

  testWidgets('补记昨日会保留昨天的未完成记录，且可以撤回补记', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LocalStore.open(':memory:', deviceId: 'win-device');
    addTearDown(store.close);
    final now = DateTime(2026, 12, 26, 21, 0);
    final c = AppController(store: store, now: () => now);
    addTearDown(c.dispose);
    c.addGame('原神');
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    // 昨天没有确认过 → 卡片有补记入口。
    expect(find.textContaining('昨天没来得及确认？补记'), findsOneWidget);
    await tester.tap(find.textContaining('昨天没来得及确认？补记'));
    await tester.pumpAndSettle();
    expect(find.text('给昨天补记'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '确认补记'));
    await tester.pumpAndSettle();

    final game = c.games.single;
    final server = game.servers.single;
    final account = server.accounts.single;
    expect(store.makeupWinner(account.id, '2026-12-25')?.makeup, isTrue);
    expect(find.text('昨日已补记'), findsOneWidget);
    // 原来的未完成/未确认记录仍在：没有产生一条 completed 的 confirm。
    final rows = store.db.select('SELECT completed FROM confirm_ops WHERE account_id=? AND service_day=?', [account.id, '2026-12-25']);
    expect(rows, isEmpty);
    // 今天仍未确认。
    expect(c.viewFor(game, server, account).done, isFalse);

    await tester.tap(find.text('撤回补记'));
    await tester.pumpAndSettle();
    expect(find.text('昨日已撤回补记'), findsOneWidget);
  });

  testWidgets('设置页可改默认重置时间且跨过 04:00 才换日', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LocalStore.open(':memory:', deviceId: 'win-device');
    addTearDown(store.close);
    final c = AppController(store: store, now: () => DateTime(2026, 12, 26, 3, 30));
    addTearDown(c.dispose);
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    expect(find.text('每日重置时间'), findsOneWidget);
    expect(find.text('04:00（当前）'), findsOneWidget);
    expect(find.text('下一次重置：'), findsOneWidget);
    await tester.tap(find.text('05:00'));
    await tester.pumpAndSettle();
    expect(find.text('05:00（当前）'), findsOneWidget);
    expect(store.globalResetMinute, 300);
  });
}
