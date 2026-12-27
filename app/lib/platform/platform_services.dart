import 'dart:io';

import 'android_services.dart';
import 'platform_models.dart';
import 'windows_services.dart';

/// 平台能力的边界：控制器与界面只通过这个接口和系统打交道。
/// Windows / Android 各有一个实现；测试注入假实现；其他平台是 Noop。
abstract class PlatformServices {
  bool get isWindows;
  bool get isAndroid;

  /// 是否支持发现本机游戏候选。
  bool get supportsDiscovery;

  /// 是否支持读取游戏启动记录。
  bool get supportsLaunchMonitoring;

  /// 扫描本机上的游戏候选。致命失败直接抛异常，由控制器显示给用户。
  Future<DiscoveryScan> scanInstalled();

  /// 手动选择之后检查一个程序或目录：返回识别出的候选；认不出返回 null。
  /// Windows 才有意义（Android 返回 null）。
  Future<DiscoveryCandidate?> inspectManualPath(String path);

  /// 弹出系统「选择程序」对话框，返回选中的 exe 路径；用户取消返回 null。
  Future<String?> pickProgram();

  /// 弹出系统「选择文件夹」对话框，返回选中的目录；用户取消返回 null。
  Future<String?> pickDirectory();

  /// Windows：当前所有进程的快照（失败抛异常）。
  Future<List<ProcessInfo>> snapshotProcesses();

  /// Android：是否已经获得「使用情况访问」授权。
  Future<bool> hasUsageAccess();

  /// Android：打开系统的「使用情况访问」设置页，让用户亲手开启。
  Future<void> openUsageAccessSettings();

  /// Android：某段时间内切到前台的启动事件（按时间升序，同一应用连续界面切换已合并）。
  Future<List<AndroidLaunchEvent>> usageLaunches({
    required DateTime since,
    required DateTime until,
    List<String>? packages,
  });

  /// Android：本机所有带桌面入口的应用（含图标，是否游戏由系统标记）。
  Future<List<InstalledApp>> listInstalledApps();

  /// Android：系统图片选择器，返回复制到应用缓存里的图片路径；取消返回 null。
  Future<String?> pickImage();

  /// Android：离线 OCR 识别截图里的文字和位置；识别不了返回 null。
  Future<OcrResult?> recognizeText(String imagePath);
}

/// 不接系统的空实现：测试与不支持的平台用。
class NoopPlatformServices implements PlatformServices {
  const NoopPlatformServices();

  @override
  bool get isWindows => false;
  @override
  bool get isAndroid => false;
  @override
  bool get supportsDiscovery => false;
  @override
  bool get supportsLaunchMonitoring => false;

  @override
  Future<DiscoveryScan> scanInstalled() async => const DiscoveryScan();
  @override
  Future<DiscoveryCandidate?> inspectManualPath(String path) async => null;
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
  Future<List<InstalledApp>> listInstalledApps() async => const [];
  @override
  Future<String?> pickImage() async => null;
  @override
  Future<OcrResult?> recognizeText(String imagePath) async => null;
}

/// 应用入口用：按当前运行平台创建真实实现。测试不要调用它，直接注入假实现。
PlatformServices createPlatformServices({required String dataDir}) {
  if (Platform.isWindows) return WindowsPlatformServices(dataDir: dataDir);
  if (Platform.isAndroid) return const AndroidPlatformServices();
  return const NoopPlatformServices();
}
