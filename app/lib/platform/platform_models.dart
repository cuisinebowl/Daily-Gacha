/// M2 自动识别与启动记录用到的跨平台数据模型：纯数据，不依赖 Flutter，也不做 I/O。
library;

/// 一个在本机发现或手动选择的候选游戏（此时还没有纳入清单）。
class DiscoveryCandidate {
  /// 稳定身份，例如 `windows:exe:<规范化小写全路径>` / `android:package:<包名>`。
  final String id;

  /// 写入 game_links.platform：`windows` 或 `android`。
  final String platform;

  /// 写入 game_links.kind：Windows 上是 `exe`，Android 上是 `package`。
  final String kind;

  /// 写入 game_links.key：Windows 上是规范化的小写 exe 全路径（反斜杠）；
  /// Android 上是包名。同一个 key 在本机只对应一款已纳入的游戏。
  final String key;

  /// 展示给用户的游戏名（字典名，或从程序信息读到的名字）。
  final String name;

  /// 来源的人话：注册表 / 启动器目录 / Steam / 手动选择 / 已安装应用。
  final String source;

  /// 展示给用户的补充信息：程序路径、包名、发布者等。
  final String detail;

  /// 命中的内置字典标识；没命中（手动选择）为 null。
  final String? dictionaryId;

  /// 是否由内置字典认出名字。
  final bool recognized;

  /// 已经提取好的 PNG 图标绝对路径（平台层负责落盘）；没有就是 null。
  /// 文件位于应用数据目录下的缓存里，控制器纳入清单时会复制到正式位置。
  final String? iconPng;

  /// 同一款游戏在同一个安装目录里还会用到的其它程序（规范化 key）。
  /// 例如鸣潮既有 `Client-Win64-Shipping.exe` 也有引导用的 `Wuthering Waves.exe`：
  /// 纳入时一起绑定，哪个在跑都能记到这款游戏上。通常为空。
  final List<String> extraKeys;

  const DiscoveryCandidate({
    required this.id,
    required this.platform,
    required this.kind,
    required this.key,
    required this.name,
    required this.source,
    required this.detail,
    this.dictionaryId,
    this.recognized = false,
    this.iconPng,
    this.extraKeys = const [],
  });

  DiscoveryCandidate withIcon(String? pngPath) => DiscoveryCandidate(
        id: id,
        platform: platform,
        kind: kind,
        key: key,
        name: name,
        source: source,
        detail: detail,
        dictionaryId: dictionaryId,
        recognized: recognized,
        iconPng: pngPath,
        extraKeys: extraKeys,
      );
}

/// 一次本机扫描的结果。
class DiscoveryScan {
  final List<DiscoveryCandidate> candidates;

  /// 实际检查过的来源数量（注册表、各目录/启动器、已安装应用等）。
  final int sourcesChecked;

  /// 非致命问题（例如某个目录没有权限读取），可以展示给用户。
  final List<String> warnings;

  const DiscoveryScan({
    this.candidates = const [],
    this.sourcesChecked = 0,
    this.warnings = const [],
  });
}

/// 一个正在运行的本机进程（Windows）。
class ProcessInfo {
  final int pid;

  /// 可执行文件名，例如 `YuanShen.exe`。
  final String name;

  /// 完整可执行文件路径；权限不足读不到时为 null。
  final String? exePath;

  /// 进程创建时间（UTC）；读不到时为 null。
  final DateTime? createdAt;

  const ProcessInfo({required this.pid, required this.name, this.exePath, this.createdAt});
}

/// Android 使用情况访问里的一条「切到前台」事件（同一应用连续切换页面已合并）。
class AndroidLaunchEvent {
  final String packageName;
  final int timestampMillis;

  const AndroidLaunchEvent({required this.packageName, required this.timestampMillis});
}

/// Android 上一个带桌面入口的应用（不一定是游戏）。
/// 有些二游不会被系统标成「游戏」，所以「添加游戏」里让用户从全部应用里选。
class InstalledApp {
  final String packageName;
  final String label;

  /// 系统是否把它归为游戏（CATEGORY_GAME）。
  final bool isGame;

  /// `b64:<base64 PNG>`，没有图标时为 null。
  final String? iconPng;

  const InstalledApp({
    required this.packageName,
    required this.label,
    this.isGame = false,
    this.iconPng,
  });
}

/// OCR 识别出的一行文字及其在截图里的位置（像素坐标，原点左上）。
class OcrTextLine {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const OcrTextLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });
}

/// 一次截图文字识别的结果（离线 ML Kit，中文 + 拉丁字母）。
class OcrResult {
  final List<OcrTextLine> lines;
  final int imageWidth;
  final int imageHeight;

  const OcrResult({required this.lines, required this.imageWidth, required this.imageHeight});

  static const OcrResult empty = OcrResult(lines: [], imageWidth: 0, imageHeight: 0);
}
