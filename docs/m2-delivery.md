# M2 交付：自动识别本机游戏 + 启动记录

> 交付时间：2026-12-27（Asia/Shanghai）
> 范围：M2（自动发现游戏、一键纳入、游戏级启动记录、手动选择程序/目录兜底）
> 存档：提交 `e28f664`，标签 `v1.2-m2-discovery`；DSH 手动快照 `20261227-005230-7805`（见文末「存档与回滚」）
> 判定依据：`docs/decisions-daily-gacha.md` 的 M2 定义、Q7 与 v1.1 修订

## 1. 这一版解决什么

M1/v1.1 能让用户自己手动添加游戏并在离线时确认「今天玩了没有、奖励领完没有」。M2 把「添加」这一步变轻：

- 不用记安装路径：应用能从本机的安装记录里**认出常见二游**，列成候选；用户点一下「纳入清单」就建好游戏（默认区服/主账号/04:00，并可换图标）。
- 不用自己汇报「我今天打开过」：开启跟踪后，应用在本机看到已纳入游戏启动过，就在今天的账号状态旁给一条**提示**「今天有启动 · 尚未确认」。它只是提示，**不会替用户确认**，也不会改动已有的「玩完 / 未玩 / 奖励没领完」。
- 词典没收录、也没有安装记录的游戏仍可走到底：手动选择程序或目录、或直接手动输入游戏名。

没有改变的：离线优先、账号级确认与撤回、补记昨日、每款游戏各自的刷新时间、同步边界（M3 才做）。

## 2. 用户能看到/点到什么

| 位置 | 行为 |
|---|---|
| 今日清单（宽屏为侧栏下方的今日区，窄屏/手机为清单区） | 新增「发现本机游戏」入口；空清单的引导页改为「发现本机游戏」+「手动添加游戏」两个按钮。 |
| 「发现本机游戏」对话框 | 打开即扫描。每个候选显示图标、建议名称、来源（注册表 / 快捷方式 / Steam / 已安装应用 / 手动选择）、程序路径，以及「已识别」小标；右侧按钮「纳入清单」或「已在清单」。扫描中、失败可重试、无结果都有提示；可「重新扫描」。 |
| 同一对话框（Windows） | 「没找到？手动选择程序或目录」：「选择程序…」「选择目录…」弹出系统对话框，识别后把候选加到列表，同样点「纳入清单」才加入。识别不出名字时用文件描述或目录名，并在候选上标出来。左下角「手动输入游戏名」回到原来的手动添加对话框。 |
| 同一对话框底部 + 设置页 | 开关「记录本机游戏启动」。**默认关闭**；关闭时只扫描、不记录。Android 上未授权「使用情况访问」时显示提示和「去授权」按钮。 |
| 今日账号卡片 | 当该游戏今天（按它自己的刷新时间切日）有启动事实且该账号还没确认时，状态胶囊显示「今天有启动 · 尚未确认」，下方小字「本机今天见过该游戏启动 · 仅作提示」。一旦用户确认（玩完/未玩/奖励没领完），以用户点的为准。 |
| 设置页 | 新增卡片「自动识别与启动记录」：跟踪开关、平台说明、采集出错时的最近错误、「发现本机游戏」「手动输入游戏名」。关于对话框更新为「当前版本 · M2 自动识别与启动记录」。 |
| 游戏头像/列表 | 发现时取到的图标复制到本机数据目录（`icons/games/<hash>.png`），显示在游戏切换条、选中卡片和紧凑列表中；没有图标时退回运动图标。 |

启动记录只是**游戏级**的：同一个游戏在多个区服/账号时，提示只说明「这台设备今天见过该游戏启动」，是否玩过、哪个账号玩过、奖励领没领仍由用户点。

## 3. 数据模型与迁移（SQLite `user_version` 2 → 3）

新增唯一一张表（设备本地）：

```sql
CREATE TABLE IF NOT EXISTS game_links (
  id            TEXT PRIMARY KEY,          -- 'l' + 12 位
  game_id       TEXT NOT NULL REFERENCES games(id),
  platform      TEXT NOT NULL,             -- windows / android
  kind          TEXT NOT NULL,             -- exe / package / dir / manual
  link_key      TEXT NOT NULL,             -- Windows: 规范化 exe 全路径；Android: 包名
  label         TEXT NOT NULL,             -- 候选显示名
  dictionary_id TEXT,                      -- 命中词典的哪一款（未命中为 NULL）
  icon_ref      TEXT,                      -- 图标文件相对路径（可空）
  linked_at     TEXT NOT NULL,
  UNIQUE(platform, link_key)
);
CREATE INDEX IF NOT EXISTS idx_links_game ON game_links(game_id);
```

- 迁移写在 `LocalStore._migrate`：`v < 3` 时建表，`meta.schema_version = '3'`、`PRAGMA user_version = 3`。新库直接是 3；v2 旧库（M1/M1.1）只多这一张表。
- `game_links` 是**本机事实**，不进同步（M3 同步只走游戏/区服/账号/确认记录）。原因是它描述的是「这台设备上的哪个程序属于哪一款」，路径和包名换设备就不成立。
- 删除游戏（软删）时 M2 不删链接行；`linkGame` 再次纳入同名/同来源时会清理旧链接。采集只读取「所属游戏未删除」的链接，所以被删游戏不会再产生启动事实，也不会显示提示。
- 启动事实沿用 M1 的 `launch_facts` 表（`event_id` 为主键，`game_id`、`source_device_id`、`started_at`、`collected_at`、`source`），不新增列：
  - Windows 事件 ID：`win:<deviceId>:<pid>:<进程创建时间毫秒>`（创建时间取不到时该段为空串，`startedAt` 退回采集时刻），`source = 'windows-process'`。
  - Android 事件 ID：`android:<deviceId>:<包名>:<事件时间戳毫秒>`，`source = 'android-usage'`。
  - 同一进程/同一事件重复采集由主键去重，不会多记；`started_at` 用进程创建时间或系统事件时间（UTC 存）；跨设备以后按事件 ID 求并集即可（M3）。
- 设置键（`settings` 表，缺失读作空串）：`tracking_enabled`（`'1'` 开）；`android_usage_cursor_ms`（Android 上次查到的时间毫秒，未设置时从本地当天 0 点起）。
- 纳入候选时：`linkGame` 先查该来源是否已绑定到未删除的游戏（是则幂等返回）；否则查有没有同名未删除游戏（有就挂到它下面，不再建重复项）；否则调用 `addGame` 新建（自带一个事务：默认区服「默认区服」/主账号「主账号」、刷新 04:00，写 `game.name`、`game.reset_minute` 字段日志），随后在一个事务里写 `game_links` 行，并在命中词典时追加 `game.dictionary_id` 字段日志、游戏还没有图标时写入 `game.icon_ref` 字段日志（游戏已有图标不覆盖）。候选显示「已在清单」看的是链接是否指向未删除游戏。**启动时的首次扫描不会自动纳入任何候选。**
- 真实旧库如何升级：下次正常启动 v1.2 时自动迁移；本次交付验证用的是真库的**副本**，原库未动（见 §5）。

## 4. 平台实现

### Windows（已真机运行）

- 自动发现来源：开始菜单/桌面快捷方式、注册表卸载登记项、Steam 库（`libraryfolders.vdf` + `appmanifest_*.acf`）。**不遍历整块磁盘**：目录名不可靠、全盘枚举慢，而且「原神」这类游戏的安装根常是启动器目录。每个候选最终要落到一个真实存在的主程序 `.exe` 才算数。
- 系统查询用 Windows 自带的 PowerShell 5.1（注册表卸载项与快捷方式/图标/文件描述/系统文件对话框），`Process.run` 调用；结果用 UTF-8/Base64 传递，避免中文代码页问题。`dart:ffi` 直接调 `kernel32.dll`：`CreateToolhelp32Snapshot` + `Process32FirstW/NextW` + `OpenProcess(QUERY_LIMITED_INFORMATION)` + `QueryFullProcessImageNameW` + `GetProcessTimes`，只读，不修改任何进程。新增依赖仅 `ffi: ^2.2.0`（已在缓存内，无新 Flutter 插件）。
- 内置词典 12 款（`lib/discovery/game_dictionary.dart`）：原神、崩坏：星穹铁道、绝区零、崩坏3、鸣潮、蓝色星原：旅谣、明日方舟：终末地、尘白禁区、战双帕弥什、胜利女神：妮姬、重返未来：1999、赛马娘。名称/目录只在「整体命中或带常见后缀（Game/Launcher/快捷方式等）」时命中；像 `Client-Win64-Shipping.exe` 这种通用 UE 进程名必须路径里含对应游戏目录才算。鸣潮优先绑 `Client-Win64-Shipping.exe`（次级候选 `Wuthering Waves.exe` 一起保存为备选路径），原神/蓝色星原直接按各自 exe 识别。
- 图标：取快捷方式/注册表 `DisplayIcon` 的图标或 exe 关联图标（Shell 提取，PowerShell 转 PNG，96px），写入数据目录并在界面显示。
- 手动识别：`inspectManualPath(path)`；选程序先看 exe 名、再看路径、再读文件版本信息（ProductName/FileDescription），再退回文件名；选目录先看目录名是否命中词典，否则找主 exe。
- 跟踪：`tracking_enabled = '1'` 时，应用在前台期间约每 5 秒取一次进程快照，只与**已纳入且未删除**的游戏绑定路径比对；游戏启动后首次采到就写一条事实（使用进程创建时间），之后不重复。应用退出即停止。应用每次启动/开启跟踪都会立刻采一次，所以「先开游戏、后开应用」也能看到它在运行。

### Android（Kotlin 编译通过，未在真机/模拟器运行）

- `MainActivity.kt` 保留 `daily_gacha/storage`（filesDir），新增 `daily_gacha/platform`：`scanInstalledApps`（PackageManager 查询 MAIN/LAUNCHER，返回桌面有启动入口的应用及其 96px PNG 图标 base64，附带系统 `CATEGORY_GAME` 判定 `isGame`，排除自己；Dart 侧再只保留 `isGame` 或名称命中二游词典的应用）、`hasUsageAccess`（AppOps `OPSTR_GET_USAGE_STATS` 检查，本人 uid/包名；异常按未授权处理）、`openUsageAccessSettings`（跳系统「使用情况访问」设置，失败退回系统设置）、`usageEvents(sinceMillis, untilMillis)`（`UsageStatsManager.queryEvents`，读取 `MOVE_TO_FOREGROUND` 及 API 29+ 的 `ACTIVITY_RESUMED`，同一包连续的多个前台事件合并为一条，排除本应用；Dart 侧只按已绑定包名过滤并落库）。原生返回空/异常时 Dart 侧不把该次扫描当成有事件。
- Manifest：`<queries>` 声明 MAIN/LAUNCHER 与 PROCESS_TEXT；声明 `android.permission.PACKAGE_USAGE_STATS`（`tools:ignore="ProtectedPermissions"`）。**不申请 `QUERY_ALL_PACKAGES`**——用 `<queries>` 即可看到桌面有入口的应用。`PACKAGE_USAGE_STATS` 只能由用户在系统设置里手动授予，应用只负责引导与检查状态，不能代授。
- Dart 侧 `AndroidPlatformServices`：发现的候选名称取词典（按包名命中则用词典中文名），否则用应用显示名；`recognized` 标是否命中词典。`UsageStats` 事件归入已绑定的包；未存过游标时从本地当天 0 点起补采，之后每次采集推进游标（没有绑定任何 Android 游戏时也推进，避免以后第一次绑定灌入大量旧事件）；回到前台立即补采一次（`onAppResumed`），前台期间另有约每 20 秒的兜底轮询。
- Android 端「是否真能列出游戏、拿到图标、读到前台事件、授权跳转是否到达」**未经验证**：本机没有 Android 设备或模拟器，本次只做到 Kotlin 编译进 debug APK。若真机上发现厂商定制导致偏差，属于已知待验证项，不算已验证功能。

### 应用层（两端共用）

- `AppController` 新增：`scanDiscovery` / `adoptCandidate` / `inspectManualPath` / `pickProgram` / `pickDirectory` / `iconFileFor`、`trackingEnabled` / `setTrackingEnabled` / `collectLaunchesNow` / `onAppResumed` / `refreshUsageAccess` 以及扫描/跟踪状态字段。平台能力经 `PlatformServices` 注入：**测试与 M1 遗留构造默认 `NoopPlatformServices`，不会碰真实系统**；`main.dart` 才创建真实的 Windows/Android 实现。
- 开启跟踪时：Windows 立即采集并起 5 秒定时器；Android 先检查权限，没授权就跳设置页，授权后自动开始采集。关闭即停定时器。采集错误保存在 `launchError`，显示在发现对话框/设置页，不会悄悄吞掉。
- 采集只写 `launch_facts`（`addLaunchFact` 现在返回「是否真的插入了新行」），不写 `confirm_ops` 或任何确认状态；`viewFor` 里的 `launchesToday` 只影响提示文案。

## 5. 验证记录

| 检查 | 命令/方式 | 结果 |
|---|---|---|
| 静态分析 | `flutter analyze --no-pub` | `No issues found!` |
| 全量测试 | `flutter test --no-pub` | `00:06 +41: All tests passed!` |
| 其中（新增）数据/识别 13 个 | `flutter test --no-pub test/m2_data_test.dart` | 13 通过（词典 6 + 链接/迁移/设置 7；含手工构造 v2 旧库迁移） |
| 其中（新增）界面流程 3 个 | `flutter test --no-pub test/m2_widget_test.dart` | 3 通过（用假平台注入：扫描→纳入→已在清单→图标；跟踪开关/权限状态/采集后的「今天有启动 · 尚未确认」与确认后不误改；手动选程序的错误/取消/成功路径） |
| 其中（新增）Windows 真机采集 1 个 | `flutter test --no-pub test/m2_windows_live_test.dart` | 通过：真实 kernel32 快照认出系统 `ping.exe` 为被绑定程序，写 1 条启动事实、再采不重复、不产生确认操作 |
| Windows 真机自动发现（临时探针，跑完已从测试集移除） | 直接调用 `WindowsPlatformServices.scanInstalled()` / `inspectManualPath()` / `snapshotProcesses()` | 本机扫描约 1.4 秒，找到 3 个候选且全部带 PNG 图标：原神（注册表 → `D:\miHoYo Launcher\games\Genshin Impact Game\YuanShen.exe`）、鸣潮（注册表 → `E:\Wuthering Waves\Wuthering Waves Game\Client\Binaries\Win64\Client-Win64-Shipping.exe`）、蓝色星原：旅谣（注册表 → `E:\AzurPromilia\AzurPromilia_Game\AzurPromilia.exe`），来源均为「注册表」。手动选目录：`E:\AzurPromilia` → 蓝色星原 10ms；`E:\Wuthering Waves` → 鸣潮 47ms；`notepad.exe` → 「记事本」`recognized=false` 665ms。进程快照约 20–33ms，列出 395 个进程（系统受限进程 exePath 为 null，跳过）。 |
| Windows Release 构建 | `flutter build windows --release --no-pub` | 成功，25.9s；`app.so` 6,030,296 字节，SHA-256 `1796b03acabdafaa388f451aa6a656954403a7a65b0f2a2f41c8a8b14802c926` |
| Android debug 构建 | `flutter build apk --debug --no-pub`（JDK 17 + SDK 缓存、国内镜像） | 成功，13.3s；`app-debug.apk` 188,917,723 字节，SHA-256 `8200fa568fbc1e3420e110656100e4341b5a83ce2e9486feda0c779f1ee83cfc`；dex 含新增 MethodChannel 方法名，合并清单含 `PACKAGE_USAGE_STATS`、launcher query、`每日二游`；APK 内 Dart 文案 11/11 为 M2 文案且不含旧文案。 |
| 真实 Release 启动 + 真库副本迁移 | 把真实 `%APPDATA%\DailyGacha\daily_gacha.db` 与 `device_id` 复制到临时 APPDATA，启动 Release exe，9 秒后确认进程存活且响应，再正常关闭 | 启动后临时库 `user_version=3`、`meta.schema_version='3'`、`integrity_check=ok`，新增 `game_links`，旧表逐行相同、仅 `meta.schema_version` 由 2 改 3；窗口正常关闭，WAL 归零。**本次没有向真实数据库写入，也没有启动任何真实游戏**（真实库仍为 v2，首次正常启动 v1.2 时会自动迁移）。 |
| 产物文案核验（`.tools/m2_artifact_check.py`） | 扫 `app.so`、`kernel_blob.bin`、dex、清单 | 见上两行；Windows `app.so` 里 11 条 M2 文案命中 10 条，缺的「去系统页面授权」是 Android 专属文案。 |

没有做的验证：Android 真机/模拟器运行；用真实游戏（原神/鸣潮/蓝色星原）做启动采集（用系统 `ping.exe` 作为被测程序验证了同一条链路，避免启动大型游戏）；真实界面截图（自动化桌面未获应用访问授权，UI 由 widget 测试与产物文案覆盖）；托盘/后台/通知（M4）与多设备同步（M3）不在 M2。

## 6. 边界与已知限制

- **跟踪是机会式的**：Windows 仅应用打开时每约 5 秒看一次，游戏启动后不到 5 秒就退出且未开应用的情况不会记录；Android 仅应用打开或回到前台时补采，系统杀掉后台后到再次打开前不会实时出现提示。M2 的定位是「今天见过启动」的本地提示，不是完备日志。
- Windows 自动发现只覆盖 快捷方式 + 注册表 + Steam；绿色解压版、无这些记录的启动器请用「选择程序/目录」或手动添加。词典只有 12 款，其余游戏识别到名字也可手动纳入，不会因为不在词典就完全不能加。
- 启动提示是**游戏级**的；多账号/多区服不会区分是哪个账号启动的（M4 的通知与确认流程再处理）。
- 图标只在本机；`icon_ref` 字段日志进操作日志是 M1 的数据模型决定，跨设备图标同步留到 M3/M5。
- Android 端在真机上的行为待验证；若系统「使用情况访问」被清除授权，应用会显示未授权并停止采集（不会退化成猜测）。

## 7. 存档与回滚

- 代码：M2 实现提交 **`e28f664`**（`feat(app): M2 自动识别本机游戏 + 启动记录`），标签 **`v1.2-m2-discovery`**；上一版为 `v1.1-per-game-reset`（`85d7a9e`，M1.1）。
- 交付快照：在实现提交打好标签之后创建 DSH 手动快照 **`20261227-005230-7805`**（6 个文件；tags `daily-gacha`、`v1.2`、`m2`），随后以单独的 docs 提交记录该哈希与快照 id。
- 真实数据备份：`%APPDATA%\DailyGacha\daily_gacha.db.before-m2.bak`（升级前 v2 库原样副本，106,496 字节；M1.1 的旧备份仍在）。
- 回滚到 M1.1：停掉应用；用 `git checkout v1.1-per-game-reset` 取旧代码并重新构建（v1.1 不认识 `game_links` 表，v3 库会被它按 v2 打开并可继续用，但新产生的启动记录不会被 v1.1 读取；若坚持完整回滚数据，把 `daily_gacha.db.before-m2.bak` 复制回 `daily_gacha.db` 并删掉同目录 `-wal`/`-shm`）。
- 回滚到 M2 交付态：`git checkout v1.2-m2-discovery` 重建；数据目录不动。
- 源码/构建/测试均为本地完成，没有上架、没有分发、没有向任何外部服务发网络请求；所有扫描与采集只在本机内存与本地 SQLite 中，启动事实仅写本机库。

## 8. 下一里程碑

- **M3 同步**：手动确认的加密/纯文本交换包、配对设备、按 M1 的「按玩家意图 + 操作日志」规则合并；`game_links`、启动事实的本机/跨设备边界按 `docs/decisions-daily-gacha.md` M2 实现记录执行（启动事实是设备来源事实，可随包带走但只有显示价值；链接表不带走）。
- **M4**：托盘/自启/后台与系统通知（Windows 托盘 + Android 通知/定时），让「有启动 · 尚未确认」能离开应用界面提醒用户。
- **M5**：Android 正式签名打包、两端图标与安装体验、真机回归清单。

（归档记录：实现提交 `e28f664` 与快照 `20261227-005230-7805` 已生成，本节内容由随后的 docs 提交补记进仓库。）
