import 'package:daily_gacha/app_controller.dart';
import 'package:daily_gacha/core/reminder.dart';
import 'package:daily_gacha/data/local_store.dart';
import 'package:daily_gacha/main.dart';
import 'package:daily_gacha/platform/platform_services.dart';
import 'package:daily_gacha/platform/reminder_platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// M4：每日提醒（默认关闭）、提醒时间/重复、试发通知、Windows 托盘常驻/开机自启、
/// Android 通知权限与原生排程推送。
class _FakeReminderPlatform extends NoopPlatformServices implements ReminderPlatform {
  _FakeReminderPlatform({this.windows = true, this.granted = true, this.grantOnRequest = true});

  final bool windows;
  bool granted;
  bool grantOnRequest;
  bool showResult = true;

  final List<ReminderSchedule> schedules = <ReminderSchedule>[];
  final List<(String, String)> notifications = <(String, String)>[];
  final List<String> calls = <String>[];
  bool? closeToTray;
  bool? autoStart;

  @override
  bool get isWindows => windows;
  @override
  bool get isAndroid => !windows;

  @override
  bool get supportsNotifications => true;
  @override
  bool get usesInAppReminderTimer => windows;
  @override
  bool get supportsAutoStart => windows;
  @override
  bool get supportsNotificationPermission => !windows;

  @override
  Future<bool> notificationPermissionGranted() async => granted;

  @override
  Future<bool> requestNotificationPermission() async {
    calls.add('requestNotificationPermission');
    if (grantOnRequest) granted = true;
    return granted;
  }

  @override
  Future<void> openNotificationSettings() async {
    calls.add('openNotificationSettings');
  }

  @override
  Future<bool> showNotification({required String title, required String body}) async {
    notifications.add((title, body));
    return showResult;
  }

  @override
  Future<void> syncReminderSchedule(ReminderSchedule schedule) async {
    schedules.add(schedule);
  }

  @override
  Future<bool> setCloseToTray(bool enabled) async {
    calls.add('setCloseToTray:$enabled');
    closeToTray = enabled;
    return true;
  }

  @override
  Future<bool> setAutoStart(bool enabled) async {
    calls.add('setAutoStart:$enabled');
    autoStart = enabled;
    return true;
  }
}

AppController _controller(
  PlatformServices platform, {
  String? game = '原神',
  DateTime Function()? now,
}) {
  final store = LocalStore.open(':memory:', deviceId: 'm4-test-device');
  addTearDown(store.close);
  if (game != null) store.addGame(game);
  final c = AppController(
    store: store,
    now: now ?? () => DateTime(2026, 12, 27, 12, 0),
    platform: platform,
  );
  addTearDown(c.dispose);
  return c;
}

String? _textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data;

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.text('设置').first);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Windows 设置 → 每日提醒：默认关闭；打开后可设时间/重复、试发通知、开机自启；关闭后恢复', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final p = _FakeReminderPlatform();
    final c = _controller(p);
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();

    await _openSettings(tester);
    await tester.ensureVisible(find.byKey(const Key('reminder-enabled-switch')));
    await tester.pumpAndSettle();

    // 默认关闭：开关关闭、说明为「已关闭（默认）」，不显示下次时间；试发按钮不可点。
    expect(c.reminderSupported, isTrue);
    expect(c.reminderEnabled, isFalse);
    expect(tester.widget<Switch>(find.byKey(const Key('reminder-enabled-switch'))).value, isFalse);
    expect(find.text('每日提醒'), findsOneWidget);
    expect(find.textContaining('已关闭（默认）'), findsOneWidget);
    expect(_textOf(tester, 'reminder-next-text'), '打开开关后会显示下一次提醒时间。');
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('reminder-test-button'))).onPressed, isNull);
    expect(p.schedules, isEmpty);

    // 打开提醒：Windows 只需要把「关窗口→托盘」告知 runner；12:00 时下一次是今天 21:00。
    await _tapKey(tester, 'reminder-enabled-switch');
    expect(c.reminderEnabled, isTrue);
    expect(p.closeToTray, isTrue);
    expect(p.notifications, isEmpty);
    expect(find.textContaining('已开启。应用打开或藏在托盘时计时'), findsOneWidget);
    expect(_textOf(tester, 'reminder-next-text'), '下次提醒：今天 21:00 · 今天还有 1 个账号没确认');

    // 试发一条通知。
    await _tapKey(tester, 'reminder-test-button');
    expect(p.notifications.length, 1);
    expect(p.notifications.single.$1, '【测试】每日二游 · 还有 1 个账号没确认');
    expect(p.notifications.single.$2, '原神：主账号');
    expect(find.textContaining('测试通知已发出：请看托盘通知 / 通知栏。'), findsOneWidget);

    // 改提醒时间：选 20:05，保存后预览与按钮文案一起更新。
    await _tapKey(tester, 'reminder-time-button');
    expect(find.text('提醒时间'), findsWidgets);
    await tester.tap(find.byKey(const Key('reminder-hour-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reminder-minute-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('05').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(c.reminderMinute, 20 * 60 + 5);
    expect(find.text('提醒时间：每天 20:05'), findsOneWidget);
    expect(_textOf(tester, 'reminder-next-text'), '下次提醒：今天 20:05 · 今天还有 1 个账号没确认');

    // 重复提醒：30 分钟一档选中，值写入设置。
    await _tapKey(tester, 'reminder-repeat-30');
    expect(c.reminderRepeatMinutes, 30);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('reminder-repeat-30'))).selected, isTrue);

    // 开机自启：开关调用平台并记录到设置。
    await _tapKey(tester, 'autostart-switch');
    expect(p.autoStart, isTrue);
    expect(c.autostartEnabled, isTrue);
    expect(find.textContaining('已设为开机自启'), findsOneWidget);

    // 关掉提醒：计时停止（避免 widget 测试留下周期 Timer），并通知 runner 不再需要托盘常驻。
    await _tapKey(tester, 'reminder-enabled-switch');
    expect(c.reminderEnabled, isFalse);
    expect(p.closeToTray, isFalse);
    expect(_textOf(tester, 'reminder-next-text'), '打开开关后会显示下一次提醒时间。');
    expect(_textOf(tester, 'reminder-explain'), contains('已关闭（默认）'));
    expect(tester.takeException(), isNull);
  });

  test('Windows 应用内计时：到点按今天未确认的账号发一条；同一槽位不重发；全部完成时静默', () async {
    final p = _FakeReminderPlatform();
    final c = _controller(p, now: () => DateTime(2026, 12, 27, 21, 0, 30));
    await c.setReminderEnabled(true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(p.notifications.length, 1);
    expect(p.notifications.single.$1, '每日二游 · 还有 1 个账号没确认');
    expect(p.notifications.single.$2, '原神：主账号');

    // 同一分钟内关掉再打开：该槽位已记过，不重复打扰。
    await c.setReminderEnabled(false);
    await c.setReminderEnabled(true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(p.notifications.length, 1);

    // 今天全部确认完再开启：到点不发通知，只记下槽位。
    final p2 = _FakeReminderPlatform();
    final c2 = _controller(p2, now: () => DateTime(2026, 12, 27, 21, 0, 30));
    final g = c2.games.first;
    c2.markDone(g, g.servers.first, g.servers.first.accounts.first);
    await c2.setReminderEnabled(true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(p2.notifications, isEmpty);
    expect(c2.reminderPending(), isEmpty);
  });

  testWidgets('Android 设置：打开开关先请求通知权限；未允许有提示，允许后更新；时间/重复变更推给原生排程；确认后今日清单不再计入', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final p = _FakeReminderPlatform(windows: false, granted: false, grantOnRequest: false);
    final c = _controller(p);
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await _openSettings(tester);
    await tester.ensureVisible(find.byKey(const Key('reminder-enabled-switch')));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'reminder-enabled-switch');
    expect(c.reminderEnabled, isTrue);
    expect(p.calls, contains('requestNotificationPermission'));
    expect(c.notificationPermissionGranted, isFalse);
    expect(find.text('系统通知权限：未允许（到点可能不提醒）'), findsOneWidget);
    expect(find.textContaining('系统通知权限还没打开：请允许每日二游发送通知'), findsOneWidget);
    expect(p.schedules, isNotEmpty);
    expect(p.schedules.last.enabled, isTrue);
    expect(p.schedules.last.minute, 21 * 60);
    expect(p.schedules.last.repeatMinutes, 0);
    expect(p.schedules.last.todayKey, '2026-12-27');
    expect(p.schedules.last.todayPending, isTrue);
    expect(p.schedules.last.todayTitle, '每日二游 · 还有 1 个账号没确认');
    expect(p.schedules.last.todayBody, '原神：主账号');
    expect(p.schedules.last.allTitle, '每日二游 · 今日奖励别忘了确认');

    // 「允许通知」仍被系统拒绝 → 提示走系统设置；随后允许 → 状态变为已允许。
    await tester.ensureVisible(find.widgetWithText(TextButton, '允许通知'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '允许通知'));
    await tester.pumpAndSettle();
    expect(c.notificationPermissionGranted, isFalse);
    expect(find.textContaining('通知权限还没打开：可以在系统设置里允许每日二游发送通知。'), findsOneWidget);

    p.grantOnRequest = true;
    await tester.tap(find.widgetWithText(TextButton, '允许通知'));
    await tester.pumpAndSettle();
    expect(c.notificationPermissionGranted, isTrue);
    expect(find.text('系统通知权限：已允许'), findsOneWidget);

    // 改时间到 20:05 → 新排程推给原生，签名变化。
    final before = p.schedules.length;
    await _tapKey(tester, 'reminder-time-button');
    await tester.tap(find.byKey(const Key('reminder-hour-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reminder-minute-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('05').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(c.reminderMinute, 1205);
    expect(p.schedules.length, greaterThan(before));
    expect(p.schedules.last.minute, 1205);
    expect(_textOf(tester, 'reminder-next-text'), '下次提醒：今天 20:05 · 今天还有 1 个账号没确认');

    await _tapKey(tester, 'reminder-repeat-30');
    expect(c.reminderRepeatMinutes, 30);
    expect(p.schedules.last.repeatMinutes, 30);
    expect(p.schedules.last.minute, 1205);

    // 确认掉今天唯一未完成的账号：清单变空 → 下一条排程今天静默、预览跳到明天。
    final g = c.games.first;
    c.markDone(g, g.servers.first, g.servers.first.accounts.first);
    await tester.pumpAndSettle();
    expect(p.schedules.last.todayPending, isFalse);
    expect(p.schedules.last.todayTitle, '每日二游 · 今天全部确认完了');
    expect(p.schedules.last.allTitle, '每日二游 · 今日奖励别忘了确认');
    expect(_textOf(tester, 'reminder-next-text'), '下次提醒：明天 20:05');

    // 关掉提醒 → 最后一份排程 enabled=false，原生据此取消闹钟。
    await _tapKey(tester, 'reminder-enabled-switch');
    expect(p.schedules.last.enabled, isFalse);
    expect(find.textContaining('已关闭（默认）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Android 启动时会把一份排程推给原生（即使默认关闭，也让原生取消旧闹钟）', () async {
    final p = _FakeReminderPlatform(windows: false, granted: true);
    final c = _controller(p);
    c.startTicker();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(p.schedules, isNotEmpty);
    expect(p.schedules.last.enabled, isFalse);
    expect(p.schedules.last.minute, 21 * 60);
    expect(p.schedules.last.todayPending, isTrue);
    expect(p.schedules.last.todayBody, '原神：主账号');
  });

  testWidgets('不支持系统通知的平台：设置页说明原因，开关不可用', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = _controller(const NoopPlatformServices());
    await tester.pumpWidget(DailyGachaApp(controller: c));
    await tester.pumpAndSettle();
    await _openSettings(tester);
    await tester.ensureVisible(find.byKey(const Key('reminder-enabled-switch')));
    await tester.pumpAndSettle();
    expect(c.reminderSupported, isFalse);
    expect(find.text('当前平台暂不支持系统通知。'), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const Key('reminder-enabled-switch'))).onChanged, isNull);
    expect(find.byKey(const Key('reminder-time-button')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
