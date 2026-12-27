import 'package:flutter/services.dart';

import '../core/reminder.dart';
import '../discovery/game_dictionary.dart';
import 'platform_models.dart';
import 'reminder_platform.dart';
import 'platform_services.dart';

/// Android 平台能力：通过 MethodChannel `daily_gacha/platform` 调 MainActivity 的原生实现。
/// - 已安装应用（PackageManager）：返回桌面可见、有启动入口的应用及其图标（PNG base64）。
/// - 使用情况访问（UsageStatsManager）：只用于判断「今天有没有启动过」，
///   需要用户在系统设置里为它开启「使用情况访问」权限。
/// - 图片选择：给游戏换自定义图标时用系统图片选择器。
class AndroidPlatformServices implements PlatformServices, ReminderPlatform {
  const AndroidPlatformServices();

  static const MethodChannel _channel = MethodChannel('daily_gacha/platform');

  @override
  bool get isWindows => false;
  @override
  bool get isAndroid => true;
  @override
  bool get supportsDiscovery => true;
  @override
  bool get supportsLaunchMonitoring => true;

  @override
  Future<DiscoveryScan> scanInstalled() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('scanInstalledApps');
      final list = raw ?? const [];
      final out = <DiscoveryCandidate>[];
      for (final item in list) {
        if (item is! Map) continue;
        final pkg = (item['packageName'] ?? '').toString();
        if (pkg.isEmpty) continue;
        final label = (item['label'] ?? '').toString().trim();
        final icon = item['iconPngBase64']?.toString();
        // 只留下游戏：系统标成「游戏」的应用，或者名字命中内置二游字典的应用。
        // 桌面上其它应用（聊天、支付等）不会被列成候选。
        final d = matchDictionaryByName(label);
        final isGame = item['isGame'] == true;
        if (d == null && !isGame) continue;
        out.add(DiscoveryCandidate(
          id: 'android:package:$pkg',
          platform: 'android',
          kind: 'package',
          key: pkg,
          name: d?.name ?? (label.isEmpty ? pkg : label),
          source: '已安装应用',
          detail: pkg,
          dictionaryId: d?.id,
          recognized: d != null,
          iconPng: (icon == null || icon.isEmpty) ? null : 'b64:$icon',
        ));
      }
      return DiscoveryScan(candidates: out, sourcesChecked: 1);
    } on PlatformException catch (e) {
      throw StateError('读取已安装应用失败：${e.message ?? e.code}');
    } on MissingPluginException {
      throw StateError('当前平台不支持自动扫描');
    }
  }

  @override
  Future<DiscoveryCandidate?> inspectManualPath(String path) async => null;

  @override
  Future<String?> pickProgram() async => null;

  @override
  Future<String?> pickDirectory() async => null;

  @override
  Future<List<ProcessInfo>> snapshotProcesses() async => const [];

  @override
  Future<bool> hasUsageAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasUsageAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openUsageAccessSettings() async {
    try {
      await _channel.invokeMethod<void>('openUsageAccessSettings');
    } catch (_) {}
  }

  @override
  Future<List<AndroidLaunchEvent>> usageLaunches({
    required DateTime since,
    required DateTime until,
    List<String>? packages,
  }) async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('usageEvents', {
        'sinceMillis': since.millisecondsSinceEpoch,
        'untilMillis': until.millisecondsSinceEpoch,
        'packages': ?packages,
      });
      final out = <AndroidLaunchEvent>[];
      for (final item in raw ?? const []) {
        if (item is! Map) continue;
        final pkg = (item['packageName'] ?? '').toString();
        final ts = item['timestampMillis'];
        if (pkg.isEmpty || ts is! int) continue;
        out.add(AndroidLaunchEvent(packageName: pkg, timestampMillis: ts));
      }
      out.sort((a, b) => a.timestampMillis.compareTo(b.timestampMillis));
      return out;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<List<InstalledApp>> listInstalledApps() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('listInstalledApps');
      final out = <InstalledApp>[];
      for (final item in raw ?? const []) {
        if (item is! Map) continue;
        final pkg = (item['packageName'] ?? '').toString();
        if (pkg.isEmpty) continue;
        final label = (item['label'] ?? '').toString().trim();
        final icon = item['iconPngBase64']?.toString();
        out.add(InstalledApp(
          packageName: pkg,
          label: label.isEmpty ? pkg : label,
          isGame: item['isGame'] == true,
          iconPng: (icon == null || icon.isEmpty) ? null : 'b64:$icon',
        ));
      }
      return out;
    } on PlatformException catch (e) {
      throw StateError('读取已安装应用失败：${e.message ?? e.code}');
    } on MissingPluginException {
      throw StateError('当前平台不支持读取已安装应用');
    }
  }

  @override
  Future<String?> pickImage() async {
    try {
      final path = await _channel.invokeMethod<String>('pickImage');
      if (path == null || path.isEmpty) return null;
      return path;
    } on PlatformException catch (e) {
      throw StateError('打开图片选择器失败：${e.message ?? e.code}');
    } on MissingPluginException {
      return null;
    }
  }

  // ------------------------------------------------------------------ 每日提醒（M4）
  //
  // Android 的到点提醒不靠 Dart 计时器：Dart 只把「今天还有哪些账号没确认」和设置
  // 通过 syncReminderSchedule 交给原生 AlarmManager；由系统的广播唤醒发通知。
  // 所以应用被划掉后仍能按最近一次排程提醒（当天状态以最近一次刷新为准）。

  @override
  bool get supportsNotifications => true;
  @override
  bool get usesInAppReminderTimer => false;
  @override
  bool get supportsAutoStart => false;
  @override
  bool get supportsNotificationPermission => true;

  @override
  Future<bool> notificationPermissionGranted() async {
    try {
      return await _channel.invokeMethod<bool>('notificationPermissionGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestNotificationPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } catch (_) {}
  }

  @override
  Future<bool> showNotification({required String title, required String body}) async {
    try {
      return await _channel.invokeMethod<bool>('showNotification', {'title': title, 'body': body}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> syncReminderSchedule(ReminderSchedule schedule) async {
    try {
      await _channel.invokeMethod<bool>('syncReminderSchedule', schedule.toMap());
    } catch (_) {
      // 原生侧没有这个方法（旧版本/测试环境）：忽略，Dart 侧仍有状态与提示。
    }
  }

  @override
  Future<bool> setCloseToTray(bool enabled) async => false;

  @override
  Future<bool> setAutoStart(bool enabled) async => false;
}
