import 'package:flutter/services.dart';

import '../discovery/game_dictionary.dart';
import 'platform_models.dart';
import 'platform_services.dart';

/// Android 平台能力：通过 MethodChannel `daily_gacha/platform` 调 MainActivity 的原生实现。
/// - 已安装应用（PackageManager）：返回桌面可见、有启动入口的应用及其图标（PNG base64）。
/// - 使用情况访问（UsageStatsManager）：只用于判断「今天有没有启动过」，
///   需要用户在系统设置里为它开启「使用情况访问」权限。
/// - 截图识别：系统图片选择器 + 端侧 ML Kit 文字识别（不联网、不上传图片）。
class AndroidPlatformServices implements PlatformServices {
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

  @override
  Future<OcrResult?> recognizeText(String imagePath) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('recognizeText', {'path': imagePath});
      if (raw is! Map) return null;
      final w = raw['imageWidth'];
      final h = raw['imageHeight'];
      final lines = <OcrTextLine>[];
      final rawLines = raw['lines'];
      if (rawLines is List) {
        for (final item in rawLines) {
          if (item is! Map) continue;
          final text = (item['text'] ?? '').toString().trim();
          if (text.isEmpty) continue;
          double d(Object? v) => v is num ? v.toDouble() : 0;
          lines.add(OcrTextLine(
            text: text,
            left: d(item['left']),
            top: d(item['top']),
            right: d(item['right']),
            bottom: d(item['bottom']),
          ));
        }
      }
      return OcrResult(
        lines: lines,
        imageWidth: w is num ? w.toInt() : 0,
        imageHeight: h is num ? h.toInt() : 0,
      );
    } on PlatformException catch (e) {
      throw StateError('文字识别没成功：${e.message ?? e.code}');
    } on MissingPluginException {
      return null;
    }
  }
}
