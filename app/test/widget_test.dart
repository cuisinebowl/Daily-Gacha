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

    await tester.tap(find.widgetWithText(OutlinedButton, '手动添加游戏'));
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
    expect(c.viewFor(c.games.single, c.games.single.servers.single.accounts.single).done, isFalse);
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
    // 手机竖屏：游戏名下面就是这款游戏自己的刷新时间按钮，点开即可修改。
    expect(find.widgetWithText(OutlinedButton, '每日 04:00 刷新'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '每日 04:00 刷新'));
    await tester.pumpAndSettle();
    expect(find.text('「星铁」的每日刷新时间'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '每日奖励已领完'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '每日奖励已领完'));
    await tester.pumpAndSettle();
    expect(find.text('今日已领完'), findsOneWidget);
  });

  testWidgets('今日页只保留一个跳日历的补记入口；补记与撤回都在日历里完成，主界面不再重复提醒', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // 先让账号在 24 日就存在，这样 25 日对它来说是一个「有遗漏」的过去日子。
    var now = DateTime(2026, 12, 24, 21, 0);
    final store = LocalStore.open(':memory:', deviceId: 'win-device', now: () => now);
    addTearDown(store.close);
    final c = AppController(store: store, now: () => now);
    addTearDown(c.dispose);
    c.addGame('原神');
    final game = c.games.single;
    final server = game.servers.single;
    final account = server.accounts.single;
    now = DateTime(2026, 12, 26, 21, 0);
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    // 主界面干净：卡片上没有「没领完 / 补记」按钮和说明弹窗，也没有「昨天已完成 / 昨日已补记 /
    // 撤回补记」这些昨日提醒；补记相关只剩底部一个跳日历的入口。
    const goCalendar = '哪天领完忘了记？点击跳转日历界面补记';
    expect(find.text(goCalendar), findsOneWidget);
    expect(find.text('没领完 / 补记'), findsNothing);
    expect(find.text('昨天已完成'), findsNothing);
    expect(find.text('昨日已补记'), findsNothing);
    expect(find.text('撤回补记'), findsNothing);
    expect(find.textContaining('补记'), findsOneWidget, reason: '主界面上与补记有关的文字只有这一个入口');
    expect(find.text('给昨天补记'), findsNothing);
    expect(find.text('去日历界面补记'), findsNothing);

    // 点一下直接到日历页，只是导航，不会替用户补记。
    await tester.tap(find.text(goCalendar));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsOneWidget);
    expect(store.makeupWinner(account.id, '2026-12-25'), isNull, reason: '跳到日历只是导航，不会替用户补记');
    expect(c.viewFor(game, account).done, isFalse);

    // 回到今日页看看：仍然只有一个补记入口。
    await tester.tap(find.text('今日清单'));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsNothing);
    expect(find.textContaining('补记'), findsOneWidget);
    await tester.tap(find.text(goCalendar));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsOneWidget);

    // 在日历里点回 25 日，由用户亲手补记。
    await tester.ensureVisible(find.byKey(const ValueKey('cal-day-2026-12-25')));
    await tester.tap(find.byKey(const ValueKey('cal-day-2026-12-25')));
    await tester.pumpAndSettle();
    expect(find.text('补记已领完'), findsOneWidget);
    await tester.ensureVisible(find.text('补记已领完'));
    await tester.tap(find.text('补记已领完'));
    await tester.pumpAndSettle();

    expect(store.makeupWinner(account.id, '2026-12-25')?.makeup, isTrue);
    expect(c.calendarSummaryFor('2026-12-25').allDone, isTrue, reason: '补记后这一天算全部完成');
    // 原来的未完成/未确认记录仍在：没有产生一条 completed 的 confirm。
    final rows = store.db.select('SELECT completed FROM confirm_ops WHERE account_id=? AND service_day=?', [account.id, '2026-12-25']);
    expect(rows, isEmpty);
    // 今天仍未确认。
    expect(c.viewFor(game, account).done, isFalse);

    // 回到今日页：不再显示「昨日已补记 / 撤回补记 / 昨日已撤回补记」这些提醒，也没有多出来的按钮。
    await tester.tap(find.text('今日清单'));
    await tester.pumpAndSettle();
    expect(find.text('昨日已补记'), findsNothing);
    expect(find.text('撤回补记'), findsNothing);
    expect(find.text('没领完 / 补记'), findsNothing);
    expect(find.text('昨天已完成'), findsNothing);
    expect(find.text('昨日已撤回补记'), findsNothing);
    expect(find.text(goCalendar), findsOneWidget);

    // 撤回补记也去日历页里管理：点链接回到日历，再点回 25 日，用日历里的「撤回补记」。
    await tester.tap(find.text(goCalendar));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('cal-day-2026-12-25')));
    await tester.tap(find.byKey(const ValueKey('cal-day-2026-12-25')));
    await tester.pumpAndSettle();
    expect(find.text('撤回补记'), findsOneWidget);
    await tester.ensureVisible(find.text('撤回补记'));
    await tester.tap(find.text('撤回补记'));
    await tester.pumpAndSettle();
    expect(store.makeupWinner(account.id, '2026-12-25')?.makeup, isFalse);
    expect(c.calendarSummaryFor('2026-12-25').hasMissed, isTrue);

    // 撤回后回到今日页：依旧没有昨日提醒，只有一个补记入口。
    await tester.tap(find.text('今日清单'));
    await tester.pumpAndSettle();
    expect(find.text('昨日已撤回补记'), findsNothing);
    expect(find.text('昨日已补记'), findsNothing);
    expect(find.text('撤回补记'), findsNothing);
    expect(find.text('没领完 / 补记'), findsNothing);
    expect(find.text(goCalendar), findsOneWidget);
  });

  testWidgets('添加游戏时就能设置这款游戏的刷新时间', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LocalStore.open(':memory:', deviceId: 'win-device');
    addTearDown(store.close);
    final c = AppController(store: store, now: () => DateTime(2026, 12, 26, 21, 0));
    addTearDown(c.dispose);
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, '手动添加游戏'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '游戏名称'), '原神');
    expect(find.widgetWithText(OutlinedButton, '每日 04:00 刷新'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '每日 04:00 刷新'));
    await tester.pumpAndSettle();
    expect(find.text('「原神」的每日刷新时间'), findsOneWidget);
    await tester.tap(find.text('05:00'));
    await tester.pumpAndSettle();
    expect(find.text('05:00（当前）'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    // 回到添加游戏表单，刷新时间已经变成新选的时间。
    expect(find.widgetWithText(OutlinedButton, '每日 05:00 刷新'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '添加游戏').last);
    await tester.pumpAndSettle();
    expect(c.games.single.resetMinute, 300);
    expect(find.widgetWithText(OutlinedButton, '每日 05:00 刷新'), findsOneWidget);
  });

  testWidgets('每款游戏各自刷新时间：名称旁修改、自定义时间、互不影响；设置页不再有全局重置', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LocalStore.open(':memory:', deviceId: 'win-device');
    addTearDown(store.close);
    final c = AppController(store: store, now: () => DateTime(2026, 12, 26, 21, 0));
    addTearDown(c.dispose);
    final gidA = c.addGame('原神');
    final gidB = c.addGame('星铁', resetMinute: 300);
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    // 每款游戏的名字后面都是它自己的时间：左侧列表 + 选中游戏卡片。
    expect(find.text('各游戏按自己的时间刷新'), findsNothing);
    expect(find.textContaining('各游戏按自己的时间刷新'), findsOneWidget);
    expect(find.text('每日 04:00 刷新'), findsNWidgets(2), reason: '原神的列表项 + 选中卡片按钮');
    expect(find.text('每日 05:00 刷新'), findsOneWidget, reason: '星铁的列表项');
    expect(find.text('下次刷新：明天 04:00'), findsOneWidget);

    // 修改原神：预设 12:00。
    await tester.tap(find.widgetWithText(OutlinedButton, '每日 04:00 刷新'));
    await tester.pumpAndSettle();
    expect(find.text('「原神」的每日刷新时间'), findsOneWidget);
    expect(find.text('下一次刷新：明天 04:00'), findsOneWidget);
    await tester.tap(find.text('12:00'));
    await tester.pumpAndSettle();
    expect(find.text('12:00（当前）'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    GameRow gameOf(String id) => c.games.firstWhere((g) => g.id == id);
    expect(gameOf(gidA).resetMinute, 720);
    expect(gameOf(gidB).resetMinute, 300, reason: '改原神不能动星铁');
    expect(find.text('每日 12:00 刷新'), findsNWidgets(2));
    expect(find.text('每日 05:00 刷新'), findsOneWidget);
    expect(find.textContaining('每日刷新时间已设为 12:00'), findsOneWidget);

    // 再改原神：自定义 06:30（不在预设里）。
    await tester.tap(find.widgetWithText(OutlinedButton, '每日 12:00 刷新'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '6:30');
    await tester.pumpAndSettle();
    expect(find.text('下一次刷新：明天 06:30'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '25:00');
    await tester.pumpAndSettle();
    expect(find.text('输入合法的 HH:mm 后，这里会预览下一次刷新。'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.text('请输入 00:00–23:59，例如 04:00'), findsOneWidget, reason: '非法时间不保存');
    await tester.enterText(find.byType(TextField), '06:30');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(gameOf(gidA).resetMinute, 390);
    expect(gameOf(gidB).resetMinute, 300);
    expect(find.text('每日 06:30 刷新'), findsNWidgets(2));

    // 编辑弹窗里也有这款游戏自己的刷新时间，改完弹窗内容跟着刷新。
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑游戏'));
    await tester.pumpAndSettle();
    expect(find.text('编辑「原神」'), findsOneWidget);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, '游戏名称')).controller!.text, '原神');
    await tester.tap(find.widgetWithText(OutlinedButton, '每日 06:30 刷新').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('21:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(gameOf(gidA).resetMinute, 1260);
    expect(find.text('编辑「原神」'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '每日 21:00 刷新'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, '关闭'));
    await tester.pumpAndSettle();
    expect(gameOf(gidB).resetMinute, 300);

    // 设置页不再有全局重置时间，只告诉用户去哪里改。
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    expect(find.text('每日重置时间'), findsNothing);
    expect(find.text('04:00（当前）'), findsNothing);
    expect(find.textContaining('每款游戏的每日刷新时间在「今日清单」里对应游戏的名称旁设置'), findsOneWidget);
    expect(find.text('本机数据'), findsOneWidget);
  });
}
