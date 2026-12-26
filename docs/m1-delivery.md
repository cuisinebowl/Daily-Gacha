# 二游每日提醒器 · M1 里程碑交付说明

> **归档说明**：本文记录的是 M1 交付时（v1.0）的状态。交付后当晚已按用户反馈修订每日刷新时间，改为「每款游戏单独设置、入口在游戏名称旁」；现行行为、迁移与验证见 `docs/m1.1-delivery.md`，需求基线修订见 `docs/decisions-daily-gacha.md` 的「需求修订 v1.1」。下文的「全局默认 / 区服覆盖」描述不再代表现行版本。

> 交付时间：2026-12-26（与 `docs/decisions-daily-gacha.md` 配套）
> 状态：**M1（离线手动清单闭环）已实现并验证**；M2–M5（自动识别、同步传输、通知、双端打包）尚未开始。
> 存档：Git 提交 `ee2e571`，标签 `m1-offline-mvp`（其后的提交 `462fa35` 修复了 Android 构建并加入本文档）；另有 DSH 手动快照 `20261226-212613-35b9`。

## 1. 这个版本能做什么（手动输入）

- 在 Windows 桌面端（窗口宽度 ≥1020 时左侧栏，窄窗口自动变成顶部标签）维护 **游戏 → 区服 → 账号** 清单：添加游戏、添加区服、添加账号、改名、删除（软删除，历史记录保留）。
- 每天为 **每个账号** 显示一个状态卡：`今日已领完` / `尚未确认` / `今天有启动 · 尚未确认`。
- 只有用户亲手点「每日奖励已领完」才算完成；点「撤回」可立即撤销误勾（追加一条「未完成」操作，不删历史）。
- 补记：对**昨天**某个账号可以单独标记「奖励已领完（补记）」，原「未完成」记录仍然保留；也可以单独撤回补记。
- 重置时间：全局默认 `04:00`，可选 00:00 / 04:00 / 05:00 / 12:00 / 21:00；支持游戏级覆盖、区服级覆盖（区服 > 游戏 > 全局继承）。
- 跨过重置时间界面自动换日（每 30 秒重算一次）。
- 设置页：默认重置时间、下一个重置时刻预览、清单统计（游戏/区服/账号数量）。
- 所有数据保存在本机 SQLite 文件里，全程不联网，可离线使用。

## 2. 这个版本还不能做什么（诚实边界）

| 未交付 | 计划里程碑 | 当前状态 |
| --- | --- | --- |
| 自动发现本机游戏目录 / 启动器清单 / Android 已安装应用 | M2 | 未开始；添加的每款游戏均为手动输入名称 |
| Windows 进程启动记录（Win32）、Android UsageStatsManager 启动记录 | M2 | 未开始；数据层已有 `launch_facts` 表与窗口查询，但没有采集器写入 |
| 多设备同步传输（Windows ↔ Android 配对、局域网/私有组网） | M3 | 未开始；合并规则已定稿并写入数据层，**没有**网络协议实现 |
| Windows 托盘通知 / Android 系统通知、提醒时间设置 | M4 | 未开始；设置页「关于」里已如实写明 |
| Android 构建、真机验证、上架准备 | M5 | **Debug APK 已编译成功**（`app/build/app/outputs/flutter-apk/app-debug.apk`，156 MB）；**没有真机和模拟器，安装/运行/数据落盘均未验证** |
| 自动判断奖励是否领完 | 不做 | 永久由用户手动确认 |
| 在线注册服务 / 云同步 | 不做（第一版范围之外） | 不做 |

> 重要：M1 的「今天有启动」字段在界面上存在，但因为还没有采集器，M1 里它一直为否。

## 3. 数据模型（已落地在 `app/lib/data/local_store.dart`）

| 表 | 作用 | 关键约束 |
| --- | --- | --- |
| `meta` | `device_id`、`lamport` 时钟、`schema_version` | 每库一行一值 |
| `games` / `servers` / `accounts` | 清单的读模型（当前名称、当前重置时间、软删除时间） | 软删除实体从清单隐藏，历史确认保留 |
| `confirm_ops` | 每日确认的**追加式操作日志**（`completed=1` 确认、`completed=0` 撤回） | 赢家 = `MAX(clock, device_id, op_id)`；不物理删除 |
| `makeup_ops` | 补记的追加式操作日志（`makeup=1` 补记、`makeup=0` 撤回补记） | 与 `confirm_ops` 完全分开的钥匙 `(account_id, target_day)`；补记不改写原未完成记录 |
| `launch_facts` | 游戏级启动事实（`event_id, game_id, source_device_id, started_at, collected_at, source`） | 只追加、`INSERT OR IGNORE` 幂等；**只代表启动过，不代表账号玩过或已领奖励** |
| `field_set_ops` | 游戏/区服/账号字段逐字段 LWW（改名、改重置时间、建立归属关系） | 每字段独立向量 `(clock, device_id, op_id)`；写表列只是读模型 |
| `delete_ops` | 删除墓碑 | 墓碑优先，删除后字段修改不能复活实体 |
| `settings` | 全局重置时间等本机设置 | 与确认日志隔离；改设置不改写已写下的确认日期 |
| `day_overrides` | 预留（M2/M3 可能用），M1 未写入 | — |

- **每日窗口计算**（`app/lib/core/calendar.dart`）：按设备本地时间；`serviceDayAt(now, resetMinute)` 把 `now` 归到某个 04:00 起始的「服务日」，`serviceWindow(serviceDay, resetMinute)` 给出左闭右开 `[start, end)`。例如 04:00 重置下 12-27 03:59 仍属 12-26。
- **Lamport 时钟**：每次本地写入 `lamport = current + 1`；收到远端操作时 `observe(remote)` 后，本机下一次写入一定大于它。
- **账号是完成状态主体**：同一个账号在 Windows 与 Android 是同一个逻辑实体，不按设备拆分状态。

## 4. 同步合并方案（规则已定稿 + 原语已实现；传输在 M3）

> 设计原则：离线各自使用是核心；每台设备保存完整副本；能连上时双向合并，绝不做整库覆盖。网络传输、加密配对、发现与重试协议属于 M3，本版**未实现**。

规则（已写成 `app/lib/core/vectors.dart` 的纯函数并由 `test/core_test.dart` 覆盖）：

1. **确认 / 撤回 / 补记 / 实体字段修改**：每个操作带 `(clock, device_id, op_id)` 版本向量，最大者生效；`clock` 用 Lamport 时钟，`observe(remote)` 保证「见过再改」必然更新。离线并发时按「时钟大者胜 → 同钟比设备 ID 字典序 → 同设备比 opId」决出唯一赢家，所有设备选出的赢家一致，与到达顺序无关。
2. **启动记录只做并集**：同 `event_id` 只算一次；不删除、不改写。不同设备/不同时间的启动事实全部保留。
3. **删除是墓碑，优先于字段修改**：被删实体从清单隐藏，但历史确认、启动事实仍保留；对已删账号写确认会被拒绝（`StateError`）。
4. **补记使用独立钥匙**：`(account_id, target_day)`，与确认的 `(account_id, service_day)` 不共享记录。界面同时显示「原状态 + 补记」，不把补记冒充成当天确认。
5. **确认日期在点击那一刻按生效重置时间计算**并固化在操作里；此后改重置时间只影响之后的点击，不重算历史。
6. **冲突边界（需记住）**：时钟偏差大的设备同时离线操作时，时钟大的一方胜出；若设备时钟被调到 999999999，之后其他设备的操作会被它压住直到也 observe 到这个值（下次合并时会被 observe 而恢复）。启动记录没有时钟，只按 eventId 去重。
7. **未做**：真实传输层（配对、发现、传输格式、加密、断点续传）在 M3；`pickWinner` 与数据层的 `confirmWinner` 目前是同一策略的两份实现，M3 传输层落位时应收敛为一处。

## 5. 技术选型与结构（已确认方案 A）

- Flutter stable 3.50.x / Dart 3.14.4，Windows 桌面 + Android 两个 target；共用 `lib/` 下的界面、日历规则、数据层与同步原语。
- 存储：`sqlite3`（原生 asset 自带 SQLite，不走系统 DLL 也不依赖 Flutter 插件；选型时写的是 SQLite + drift，M1 实际实现换成更薄的 `sqlite3` 直写以避免 Windows 符号链接特权问题，语义等价：SQLite + 追加式操作日志）。
- Android 端只有一处最小原生通道：`MainActivity.kt` 的 `daily_gacha/storage` 返回 `filesDir`，用来定位应用私有数据目录。
- 目录：`app/lib/core`（纯函数：日历、合并向量）→ `app/lib/data`（SQLite 存储、路径/设备 ID）→ `app/lib/app_controller.dart`（把时钟与数据接到界面）→ `app/lib/ui`（首页、设置页、对话框、主题）。

## 6. 验证证据

| 项 | 命令 | 结果 |
| --- | --- | --- |
| 逻辑与存储测试（17 条） | `flutter test --no-pub test/core_test.dart` | 通过；覆盖 04:00/00:00/05:00/23:59 重置、跨月年闰年、左闭右开窗口、Lamport 与并列判定、SQLite 落盘重开、改名/同名区服合并、确认/撤回追加历史、补记独立并保留原记录、三级重置继承、软删除保留历史、删除区服级联账号、启动窗口查询与幂等、设备 ID 稳定、远端字段改名后本机覆盖 |
| 界面集成测试（4 条） | `flutter test --no-pub test/widget_test.dart` | 通过；宽屏空状态→添加→确认→撤回、412x900 窄屏添加确认、昨天补记保留原记录并可撤回、设置页改 05:00 后当前项跟随 |
| 全部测试 | `flutter test --no-pub` | **21 条全部通过**（2026-12-26 21:17） |
| 静态分析 | `flutter analyze --no-pub` | **No issues found!** |
| Windows 发布构建 | `flutter build windows --no-pub` | 成功：`app/build/windows/x64/runner/Release/daily_gacha.exe`（61.1s 首次；改目录创建后 41.1s 重编） |
| Windows 冷启动冒烟 | 启动 exe 7 秒后正常存活，关闭后数据落盘 | 通过：首次启动自动创建 `%APPDATA%\DailyGacha\daily_gacha.db`（106 KB）、`device_id.txt`（32 位 hex）；修复了「首次启动目录不存在导致启动失败」的问题 |
| Android 编译 | `flutter build apk --debug --no-pub` | 成功：`app/build/app/outputs/flutter-apk/app-debug.apk`（163,754,896 字节，21:50）；仅编译通过，未安装到任何设备 |

### Android 状态（如实记录）
- 本机有 JDK 17、Android SDK（platform 36、build-tools 36.0.0），初版因 Gradle 官方下载 SSL 证书错误失败。
- 已用 SHA-256 与官方校验一致的 Gradle 9.5.0 发行包预热 wrapper 缓存（`%USERPROFILE%\.gradle\wrapper\dists\gradle-9.5.0-all`），下载自腾讯镜像，校验值 `A3C4BA4ACA8F0075688B9C5B18939FD28E8CB4357C227DA5C1D9F38343791439`。
- `android/settings.gradle.kts` 与 `android/build.gradle.kts` 的仓库改为只写可达的国内镜像（腾讯 maven-public、阿里云 google/public）。Gradle 原本在从 Maven Central / Flutter 官方存储下载依赖时长时间挂起，去掉官方源并把 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn` 后 68.7s 构建成功。
- `MainActivity.kt` 之前被 PowerShell 写坏（混入了字面量 `\n` 和一行 Dart 语句），Kotlin 编译报语法错误 → 已用 UTF-8 正确源码重写（原生通道 `MethodChannel` 返回 `filesDir`）；`MethodChannel` 需从 `io.flutter.plugin.common` 导入。
- **没有真机，没有模拟器**：APK 编译成功只说明能编译；Android 上 SQLite 文件路径、`MethodChannel` 取 filesDir、启动、界面渲染都还没有在设备上验证，需要在真机安装后走查。

## 7. 如何运行 / 下次继续

```powershell
# 测试（使用本机工具链，不联网）
$env:PATH='E:\engineering\.tools\flutter\bin;' + $env:PATH
$env:PUB_CACHE='E:\engineering\.tools\pub-cache'
cd E:\engineering\app
flutter test --no-pub
flutter analyze --no-pub

# Windows 运行（开发）或直接打开已构建程序
flutter run -d windows --no-pub
# 或双击 E:\engineering\app\build\windows\x64\runner\Release\daily_gacha.exe
```

Android 构建需设置 `JAVA_HOME=E:\engineering\.tools\jdk\jdk-17.0.21.1+2`、`ANDROID_HOME=E:\engineering\.tools\android-sdk`、`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`，再执行 `flutter build apk --debug --no-pub`。

数据位置：Windows `%APPDATA%\DailyGacha\daily_gacha.db`；Android 应用私有 `filesDir/daily_gacha.db`。删除该目录会清空本机数据（不会影响仓库代码）。

## 8. 回滚 / 存档（用户要求每个版本可撤销）

- **代码回滚**：仓库根 `E:\engineering` 是 Git 仓库。
  - 回到 M1 交付状态：`git checkout m1-offline-mvp`（只读查看）或 `git switch -c rollback/m1 m1-offline-mvp`；
  - 回到 M0 空工程：`git checkout m0-app-skeleton`；回到需求基线：`git checkout baseline-requirements`；
  - 查看历史：`git log --oneline --decorate`。
- **DSH 配置快照**：`undo_list` 中的手动快照 `20261226-212613-35b9`（备注「M1 里程碑存档」）；用 `undo_restore` 恢复到该快照只回滚 DSH 配置，不动本仓库代码。
- **用户数据**：SQLite 操作日志只追加，撤回是追写；如要恢复某天的「未完成」状态，点撤回即可，不要手动删库。

## 9. 下一步与里程碑

| 里程碑 | 内容 | 验收要点 |
| --- | --- | --- |
| M2 自动识别与启动记录 | Windows：扫描常见安装目录/启动器清单（最小游戏字典）；Android：PackageManager 候选 + UsageStatsManager 启动事件；用户授权偏好设置；每次启动写 `launch_facts`（幂等 eventId） | 自动发现候选游戏并能一键纳入；启动后在界面显示「今天有启动 · 尚未确认」；仍绝不自动置为已领完 |
| M3 同步 | 设备配对与认证、局域网发现/手动填地址、双向增量同步、合并采用本文件规则；TURN/私有组网仅可选试验 | 两台设备离线各改同一账号后连通，按规则收敛到同一结果；冲突用例覆盖时钟相同/不同/删除/补记 |
| M4 通知 | Windows 托盘通知 + Android 系统通知；默认关闭；用户开启并设时间；每天汇总未完成账号；可选重复提醒 | 默认不打扰；开启后按设置时间收到汇总；真机验证通知权限与厂商省电策略 |
| M5 双端打包与验收 | Android release APK（自用侧载）、Windows 安装/绿色包、真机走查清单 | 真机走查通过；文档更新 |

## 10. 本次过程中修掉的问题（供复盘）

- 初版写入 `created_at` 传了 `DateTime` 对象，SQLite 绑定报错 → 统一 `toIso8601String()`。
- `field_set_ops.op_id` 唯一约束冲突 → opId 带字段名区分同一时钟的多个字段操作。
- 全局重置时间 setter 写 `meta` 而 getter 读 `settings` 表，导致设置页不生效 → 统一走 `settings` 表。
- 改名后表列仍是旧值，按列查「同名区服」会重复建区服 → 改字段后同步更新读模型列。
- 首次启动时 `%APPDATA%\DailyGacha` 目录不存在导致启动失败 → `resolveDataDirectory()` 递归创建目录（并用真实 exe 冷启动验证）。
- 测试里补记日期写死为 2025 年 → 改为相对的昨天，避免跨年失效。
