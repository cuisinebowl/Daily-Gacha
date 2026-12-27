# M3-1 交付：设备同步独立成页 · Windows 左下角状态卡 · 手机端去掉重复「+」

> 交付时间：2026-12-27 中午（Asia/Shanghai）
> 范围：M3 真机试用后的三点修订反馈（用户 m05265）。**修订版编号 M3-1**，不是新里程碑；M3 的同步开关、配对、合并规则与 M2-x 的功能保持不变。
> 对应基线：`docs/decisions-daily-gacha.md`（本次追加「## 需求修订 M3-1」）
> 存档：见文末「7 存档与回滚」。

## 1. 这一版解决什么

用户对 M3 的反馈原文（三点）：

> 1.设备同步单独做一个页面出来，别放在设置里。
> 2.Windows端这个离线可用提醒可以收纳起来，左下角可以显示当前是否在线以及是否有设备连接
> 3.手机端在今日界面右上角那个+按钮删掉，添加游戏已经有单独的按钮了，右上角那个重复了，注意手机上发现本机游戏里的提示也要改，别忘了

对应改动（只改导航、状态展示与文案，不碰同步协议和业务规则）：

- **设备同步独立成页**：从「设置」里的卡片 + 按钮，改成主导航里的独立一项「设备同步」。宽屏侧栏顺序：今日清单 / 日历 / 设备同步 / 设置；窄屏顶栏：今日 / 日历 / 同步 / 设置。设置页不再有同步入口。
- **Windows 左下角状态卡**：原来常驻的「离线可用 / 记录优先存在本机；设备同步默认关闭。」便签收纳成默认收起的状态卡——只显示「在线 / 离线」+ 一行连接状态（如「已连接 1 台设备」「暂无设备连接」「设备同步未开启」）。点一下才展开原来的「离线可用」说明，再点收起。
- **手机端去重与提示**：窄屏顶栏右上角的「+」删掉（今日清单页自己的「添加游戏」按钮照旧保留，是唯一入口）；手机端「发现本机游戏」里的手动添加指引改成指向页面里的按钮，不再说「右上角的『+』」。

## 2. 用户能看到、点到什么

### 2.1 主导航

- **宽屏（Windows 桌面布局）左侧导航**：今日清单（`section 0`）、日历（`2`）、**设备同步（`3`，新增）**、设置（`1`）。点「设备同步」后页面内容就是原来的 `SyncPage`（这台设备 / 让另一台设备添加这台 / 已配对设备 / 同步规则卡），只是不再套自己的 AppBar，标题与页面留白由主导航外壳提供；不再有返回箭头。
- **手机（窄屏）顶栏**：`每日二游`（可省略号）+ 今日 / 日历 / **同步** / 设置 四个文字标签。原先最右边的「+」`IconButton` 已删除，`_TopBar` 也不再接收 `onAdd`。
- 今日清单页里的「添加游戏」「发现本机游戏」不变；空清单时的「发现本机游戏」「手动添加游戏」不变。日历、设置、今日的原有操作都没改。

### 2.2 设置页

- 删除了「多设备同步」摘要卡与「打开设备同步」按钮，设置页不再引用 `SyncPage`。
- 设置页底部说明改为指向新入口：「记录优先保存在这台设备上，平时不联网、不上传。多设备同步默认关闭：只有你在「设备同步」页开启并用配对码亲手添加设备后，才会在局域网内与这些设备直接交换记录，不经过云端。」
- 「关于」里同步那一条改为「已具备（M3，默认关闭）：在主导航的『设备同步』页开启后…」；版本行改为 **「当前版本 · M3-1 设备同步独立成页（在 M3 的基础上调整：设备同步从设置页移到主导航的独立页面；Windows 左下角状态卡可收纳，默认只显示在线状态与已连接设备数；手机端去掉今日页顶栏重复的「+」按钮，发现本机游戏的提示同步修改。同步的开关、配对、合并规则与 M2-x 功能保持不变）」**。

### 2.3 Windows 左下角状态卡（`_SideRail` 底部）

默认收起时只有：状态圆点 + **在线 / 离线**（`Key('side-sync-status')`）+ 一行小字（`Key('side-sync-detail')`）+ 展开箭头。点卡片头部（`Key('side-sync-status-toggle')`）切换展开；展开后显示原来的「离线可用」标题与「记录优先存在本机；设备同步默认关闭。」原文，再点收起。

| 情形 | 状态字 | 第二行 |
|---|---|---|
| 同步开关关（默认） | 离线 | 设备同步未开启 |
| 开关已开、引擎还没监听（启动中） | 离线 | 正在开启同步… |
| 开关已开、启动失败（`syncStartError != null`） | 离线 | 同步服务启动失败 |
| 监听中，但最近 45 秒没有已配对设备和本机同步过 | 在线 | 暂无设备连接 |
| 监听中，最近 45 秒内有 N 台已配对设备同步过 | 在线 | 已连接 N 台设备 |

- **在线** = `syncEnabled && syncRunning`（同步开关已开且引擎正在监听）。
- **已连接 N 台设备** = 最近 45 秒（`syncActiveWindow`）内有过**真实同步往来**的已配对设备数，不是给手机开热点、也不是“配对过就算”。一轮成功同步（本机作为主动方走完 `_syncWithPeer`，或作为被拉取方通过认证处理完 `/api/v1/sync`、`/api/v1/push`）都算；还没发生过同步、已解除配对、同步关闭或引擎停止都不算。自动同步约 20 秒一轮，所以对方关掉应用后，最多约 45 秒（加上本机自动同步节拍，约一分钟内）会回到「暂无设备连接」。

### 2.4 手机端「发现本机游戏」的提示

- 今日页（有游戏时）入口：`要手动添加游戏？请回到主页面，点页面里的「添加游戏」：可以输入游戏名称，或从本机全部已安装应用里选择。`
- 空清单时：`要手动添加游戏？请回到主页面，点「手动添加游戏」：可以输入游戏名称，或从本机全部已安装应用里选择。`
- Windows 的提示保持原样（点右上角的「添加游戏」…指定程序或目录来识别）。两处手机文案都不再提「右上角」或「+」。

### 2.5 没改的部分

- 同步开关默认关闭、6 位一次性配对码、每约 20 秒自动同步、立即同步 / 立即同步全部、解除配对、可选的自定义端口（47821 起顺延）、局域网 HTTP 明文、无云端的边界，以及 `sync_peers` 之类数据都不变。
- 今日清单的确认 / 撤回 / 唯一补记入口跳日历、日历补记、发现本机游戏候选、添加游戏（路径/应用选择）、启动提示、自定义名称与图标都不变。数据库结构不动。

## 3. 数据模型与迁移

- **没有迁移**：`user_version` 仍为 4、`schema_version` 仍为 4，没有新表、没有新列。M3 建立的全部表结构照旧；M3 之前就是 v4 的库打开仍直接可用。
- 唯一新增的是 **进程内状态**：`SyncEngine._peerActivity`（deviceId → 最近一次真实同步往来的本机时间）。它不落库、不同步、退出即清空。
- `sync_models.dart` 新增常量 `syncActiveWindow = Duration(seconds: 45)`；`AppController.syncConnectedDeviceCount` 只是读 `_syncEngine?.activePeerIds.length ?? 0`。

## 4. 实现位置

| 位置 | 改动 |
|---|---|
| `app/lib/ui/home_page.dart` | 主导航加入 `section 3` 设备同步页（宽屏侧栏项 + 窄屏「同步」标签）；`_SideRail` 改为 StatefulWidget，新增 `_footerExpanded` 与 `_statusCard`（默认收起的在线/离线 + 连接状态卡，点击展开/收起「离线可用」原文）；`_TopBar` 去掉 `onAdd` 与右上角「+」，纯文字标签内边距收紧、四个标签同一行；`_EmptyState` / 文案注释同步说明入口位置；删掉未使用的局部 `section` 变量。 |
| `app/lib/ui/sync_page.dart` | `SyncPage` 新增 `embedded` 参数；从主导航进入时 `embedded: true`：不再自带 `Scaffold` / `AppBar` / 返回箭头，页面标题、滚动与留白由外层主导航提供；内容、按钮、key、对话框不变。 |
| `app/lib/ui/settings_page.dart` | 删除 `_syncCard`（约 50 行）与 `import 'sync_page.dart'`；设置底部说明与「关于」同步条目改指主导航「设备同步」；About 版本行改为 M3-1 文案。 |
| `app/lib/ui/discovery_dialog.dart` | `_manualAddGuide()` 的 Android 分支改为按今日页 / 空清单两种入口给新提示（不再提右上角与「+」）；Windows 分支原样。 |
| `app/lib/sync/sync_models.dart` | 新增 `syncActiveWindow`（45 秒）。 |
| `app/lib/sync/sync_engine.dart` | 新增 `_peerActivity`、`activePeerIds` getter、`_markPeerActive(deviceId)`：成功同步后记录时间，从无到有时 `onChanged()` 通知界面；在 `_syncWithPeer` 成功后与认证后的 `/api/v1/sync`、`/api/v1/push` 响应后调用；`stop()` 与 `removePeer()` 时清除。 |
| `app/lib/app_controller.dart` | 新增 `int get syncConnectedDeviceCount => _syncEngine?.activePeerIds.length ?? 0;`。 |
| `app/test/m3_1_widget_test.dart`（新，188 行） | 4 个界面测试：① Windows 左下角默认收起、只显示离线/设备同步未开启，点开才见「离线可用」原文，再点收起；② 在 Windows 宽度开启同步显示在线，与另一台真实 `SyncEngine`（回环 HTTP）配对并同步一轮后「已连接 1 台设备」，关闭后回到离线；③ 手机 390×844：顶栏没有「+」、今日页自己的「添加游戏」仍在、发现提示不提右上角、点顶栏「同步」进独立页且设置里没有同步入口；④ 手机空清单：提示指向「手动添加游戏」。 |
| `app/test/m3_widget_test.dart` | 2 个原有界面测试改为从主导航进入「设备同步」并断言设置页不再有同步入口；其余断言保持。 |
| `app/test/m3_sync_test.dart` | 原「配对 → 双向同步」测试补 8 行 `activePeerIds` 断言：刚监听为空；同步往来后双方互相算已连接；解除配对、停止后为空。 |

## 5. 验证记录（2026-12-27，实现提交 `3ddb5e4`）

### 5.1 静态检查与测试

- `flutter analyze --no-pub` → `No issues found! (ran in 2.8s)`；首轮曾报 `home_page.dart:223` 未使用局部变量 `section`，已删。
- `flutter test --no-pub` → `00:09 +65: All tests passed!`
  - 原有 61 个：同步测试仍 9 个（其中配对测试补了 `activePeerIds` 断言）、`m3_widget_test` 2 个（仅改导航路径）、其余 50 个只随数据库版本断言在 M3 时更新过、本轮未改。
  - 新增 `m3_1_widget_test.dart` 4 个。合计 breakdown：core 19、widget 5、m2_data 13、m2_1 5、m2_2 4、m2_widget 3、m2_windows_live 1、m3_sync 9、m3_widget 2、m3_1_widget 4。
  - 首轮全量曾 64 过 1 挂：`m3_1_widget_test` 第 2 个在 `testWidgets` 里起真实回环 HTTP 时收到 400。根因是 Flutter 测试绑定默认安装 `_MockHttpOverrides`（所有请求回 400）；只在该测试内配对/同步的 `runAsync` 段临时把 `HttpOverrides.global = null` 并在 `finally` 还原，产品代码未改。之后单跑该文件 4 个全过，全量 65 个全过。首轮失败日志 `.tools/m3_1_test_run1.txt`、最终日志 `.tools/m3_1_test_run2.txt`。

### 5.2 构建

- 环境：Windows；`PUB_CACHE=E:\engineering\.tools\pub-cache`；`JAVA_HOME=E:\engineering\.tools\jdk\jdk-17.0.21.1+2`；`ANDROID_HOME`、`ANDROID_SDK_ROOT`=`E:\engineering\.tools\android-sdk`；cwd `app/`。
- `flutter build windows --release --no-pub` → exit 0，39.8 s（日志 `.tools/m3_1_build_win.txt`）。
- `flutter build apk --release --no-pub` → exit 0，50.1 s，`app-release.apk` 53.9 MB（日志 `.tools/m3_1_build_apk.txt`）。

### 5.3 产物核对（`.tools/m3_1_artifact_check.py` → `.tools/m3_1_artifact_report.txt`）

| 产物 | 大小（字节） | SHA-256（前 8 位…后 4 位） | 文案检查 |
|---|---:|---|---|
| Windows `data/app.so` | 6,636,504 | `0561f2b0…fd86` | 必备缺 0；旧文案 0 命中 |
| Windows `daily_gacha.exe` | 90,624 | `ac3183a2…6561`（与 M2-4/M3 相同） | — |
| `app-release.apk` | 56,509,905 | `2959a240…eaf7` | 70 个条目，含 `classes.dex`、Flutter assets；dex 含 `dailygacha` |
| `lib/arm64-v8a/libapp.so` | 5,899,224 | — | 缺 0；旧文案 0 命中 |
| `lib/armeabi-v7a/libapp.so` | 6,505,032 | — | 缺 0；旧文案 0 命中 |
| `lib/x86_64/libapp.so` | 6,095,832 | — | 缺 0；旧文案 0 命中 |

- 必备文案抽查（UTF-16LE）：M3-1 版本行 / About 全文、设备同步、生成配对码、重新生成配对码、已配对设备、立即同步全部、解除配对、搜索附近设备、正在监听端口、同步开关打开后才能生成配对码、离线可用、记录优先存在本机；设备同步默认关闭。、设备同步未开启、暂无设备连接、台设备、正在开启同步…，以及「每日奖励已领完」「今天启动过」「撤回补记」「更换图标」等旧功能原文。
- 平台分支：Windows 构建只含 Windows 发现提示（「请回到主页面，点右上角的「添加游戏」」）；Android 三个 ABI 只含两条新的手机提示（「请回到主页面，点页面里的「添加游戏」」「请回到主页面，点「手动添加游戏」」「从本机全部已安装应用里选择」）；各自缺失 0。
- 旧文案 0 命中：「当前版本 · M3 多设备同步」「设置 → 多设备同步」「打开设备同步」「请回到主页面，点右上角的「+」（添加游戏）」「当前版本 · M2-4」「没领完 / 补记」「昨日已补记」「昨日已撤回补记」「昨天已完成」「去日历界面补记」「手动输入游戏名」「选择程序…」「选择目录…」「从截图识别游戏」等。
- aapt2（build-tools 36.0.0）：package `com.dailygacha.daily_gacha`，versionCode 1 / versionName 1.0.0，label 每日二游，launchable-activity `.MainActivity`，uses-permission `PACKAGE_USAGE_STATS`、`INTERNET`（以及 `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`）；xmltree 有 `INTERNET` 与 `usesCleartextTraffic=true`。

### 5.4 Windows Release 副本冒烟（真实库只读备份，不触碰真实数据）

- `.tools/m3_1_smoke_prep.py`：用 SQLite 在线备份把真实库只读复制到 `.tools/smoke-m3-1/DailyGacha/daily_gacha.db`，同时复制 `device_id.txt` 与 `icons/`；Release 目录复制到 `.tools/smoke-m3-1/app`。
- 备份前真实库：159,744 字节，SHA-256 `22276DF8309ED140A7A2FB0F7879C1F7B6F15A173EE37C9C7328E8CD10FBDBA0`，integrity ok，`user_version = 4`；有 `sync_peers` 等全部表；games 10、servers 11、accounts 12、confirm_ops 40、makeup_ops 10、game_links 5、launch_facts 8、sync_peers 1；`sync_enabled = '1'`（用户已开同步并配过一台 Android 手机）。
- 以 `APPDATA=E:\engineering\.tools\smoke-m3-1` 启动副本：pid 36024，窗口标题 `daily_gacha`、Responding=True、未退出；因为副本里同步开关是开的，实际监听 TCP `0.0.0.0:47821` 与 UDP `0.0.0.0:47820`（与 M3 一致）；`CloseMainWindow` 成功，退出码 0。
- 运行后副本库：仍 159,744 字节，integrity ok，`user_version = 4`；业务表计数不变（10/11/12/40/10/5/8/1）；`sync_peers` 行与真实库只读读到的一致（内容仍是上次连接失败记录，没有被冒烟改写）。
- 冒烟前后真实库 SHA-256 都是 `22276DF8…FBDBA0`（未改动）。
- 明细：`.tools/m3_1_dbcheck.py` → `.tools/m3_1_smoke_report.txt`。

### 5.5 未做的验证

- Windows CUA 仍无访问授权，没有截图目检 M3-1 界面；UI 结论来自 widget 测试（含真实回环同步）与产物字符串核对。
- 没有在 Windows↔Android 真机之间重跑配对同步；本轮没改同步协议，真机联调状态沿用 M3 交付时的边界（M3 那轮也无真机联调）。
- Android 只做 release 构建与 APK 产物检查，没有真机/模拟器运行验证本轮界面。

## 6. 边界与已知限制（如实）

- **「已连接」是 45 秒滑动窗口，不是常驻 TCP 长连接**：完成一次真实同步往来才算；超过 45 秒没有新往来就不算。自动同步约 20 秒一轮，对方退出应用后，最迟约一分钟内会回到「暂无设备连接」。没有实际设备的连接态可视化。
- **「在线」只表示同步开关开且本机引擎正在监听**，不代表外网可达或对方在线。
- **只有 Windows 宽屏左下角有状态卡**；手机没有侧栏，不显示在线/连接状态（只能进「同步」页看）。
- **Windows「离线可用」说明默认收起**，点状态卡展开；展开状态不持久化（每次启动默认收起）。
- **手机端「+」从今日页顶栏移除**，添加入口只保留今日清单页内的「添加游戏」按钮（以及空清单时的「手动添加游戏」）；发现对话框仍只负责发现与纳入。
- 旧版还在运行的应用窗口需关闭重开才会加载 M3-1；打包版本号仍为 1.0.0（About 行写 M3-1）。
- 没有后台常驻/实时推送/跨网、传输未加密等 M3 的边界全部照旧。

## 7. 存档与回滚

- **实现提交**：`3ddb5e42d1685c0913e693d7ab00df16d2b4dd25`（`3ddb5e4`），`feat(app): M3-1 修订 — 设备同步独立成页、Windows 左下角状态卡可收纳、手机端去掉重复「+」`；10 个文件，+413 / −150；父提交 `2b99dfe`（M3 文档归档）。
- **标签**：`v1.8-m3-1-nav-status` 指向 `3ddb5e4`。上一里程碑标签 `v1.7-m3-sync` 指向 `2430a03` 不变。
- **DSH 手动快照**：`20261227-124609-84a4`，原因「M3-1 交付存档：设备同步独立成页、Windows 左下角状态卡可收纳、手机端去掉重复「+」并更新发现提示」，tags `daily-gacha`、`v1.8-m3-1-nav-status`，6 个文件。
- **文档提交**：`53650a2` `docs: M3-1 交付说明与决策记录（设备同步独立成页 · 左下角状态卡 · 手机端去重「+」）`（父提交 `3ddb5e4`）；其后一条 `docs: record M3-1 archive commit and snapshot` 只补记本段。
- **APK**：`C:\Users\ASUS\Desktop\DailyGacha-M3-1-release.apk`（56,509,905 字节，SHA-256 `2959A240818A29E1C76CA4F50A3224325CAC110F9B99C78861990787C262EAF7`，与构建产物一致）；桌面保留 `DailyGacha-M3-release.apk` 与更早版本。
- **Windows 可执行文件**：`app\build\windows\x64\runner\Release\daily_gacha.exe`（整个 Release 目录可拷走运行）。
- 回滚：代码 `git checkout v1.7-m3-sync -- app/` 可回到 M3（会丢掉 M3-1 的改动）；M3 与 M3-1 数据库同为 v4，无需迁移。DSH 手动快照只保存配置/插件状态，不含应用代码与数据库。回到旧界面后同样需要重启应用窗口。
- 回滚旧版不会回退已产生的同步数据；如需保留当前记录，先备份 `%APPDATA%\DailyGacha`。

## 8. 下一里程碑

- **M3-1** 是 M3 的修订（本文件），不是新阶段。
- **M4（未开始）**：通知提醒、托盘/后台常驻、开机自启等（按原计划，范围到做时再确认）。
- **M5（未开始）**：双端正式打包与发布。
- **可选（未承诺）**：TURN/加密私有组网、后台执行、冲突详情可视化。

---

文档提交：`53650a2`；归档补记见 `git log -- docs/m3-1-delivery.md` 最新一条。
