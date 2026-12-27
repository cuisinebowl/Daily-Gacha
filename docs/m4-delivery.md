# M4 交付：每日提醒 · 托盘常驻 · 开机自启

> 交付时间：2026-12-27 下午（Asia/Shanghai）
> 范围：第一版基线里「通知（默认关闭，用户开启并设时间后每天汇总，可重复提醒）」的落地，加 Windows 托盘常驻 / 开机自启与 Android 系统闹钟。
> 对应基线：`docs/decisions-daily-gacha.md`（本次追加「## 实现记录 M4」）
> 存档：见文末「7 存档与回滚」。

## 1. 这一版解决什么

用户原话（m05634）：

> M3验收完毕，开始实现M4。注意非必要不要改动已有的功能

按第一版需求基线的通知条款与既定里程碑：

- **每日提醒（Windows / Android 两端），默认关闭**。用户亲手在「设置 → 每日提醒」打开并设好时间后，每天按当时还没确认的账号发一条汇总通知；不打开就不会弹任何提醒。
- **Windows**：应用内计时 + 托盘气泡；关闭窗口可隐藏到托盘继续计时（仅当「每日提醒」或「记录本机游戏启动」至少一项开启时）；托盘图标左键打开、右键「打开每日二游 / 退出每日二游」；可选的登录后 `--tray` 静默开机自启；单实例（重复启动只会把已有窗口唤回来）。
- **Android**：Dart 把提醒设置、今天的待确认文案交给原生，用 AlarmManager 排下一个槽位，到点由系统广播发本地通知；应用进程被划掉后仍按最近一次排程提醒；重启/应用升级后由 BootReceiver 恢复排程；Android 13+ 在开启开关时请求通知权限。
- **可选重复**：不重复（默认）或每 15 / 30 / 60 分钟，只在当天内重复。提醒内容只读「今日未确认」，绝不自动改任何确认状态。
- **没加的东西**：不引任何 Flutter 插件（仍无符号链接特权）；不联网、不做云推送；不做勿扰时段；Windows 完全退出后不提醒、也不采集启动记录；没有 Windows 服务；M3 同步协议与 M2-x 的既有功能不改。

## 2. 用户能看到、点到什么

### 2.1 设置页「每日提醒」卡（`settings_page.dart`，位于设备/启动跟踪设置之前）

- **开关**（`Key('reminder-enabled-switch')`）：默认关闭（`settings.notify_enabled` 无该键即关）。说明文案（`Key('reminder-explain')`）随状态变化：
  - 关闭：`已关闭（默认）。打开后每天在你设的时间发一条汇总通知；不打开就不会打扰你。`
  - Windows 已开启：`已开启。应用打开或藏在托盘时计时，到点从托盘弹通知；完全退出应用后不会再提醒。`
  - Android 已开启：`已开启。到点由系统闹钟发通知；待确认名单只保存在这台设备上。`
  - 不支持的平台：`当前平台暂不支持系统通知。`（开关禁用）。
- **提醒时间**（`Key('reminder-time-button')`，默认 21:00）：点开 `_ReminderTimeDialog`，小时 / 分钟两个下拉（`reminder-hour-dropdown`、`reminder-minute-dropdown`）后确认。`settings.notify_minute` 存 0–1439 的分钟数。
- **重复**：`reminder-repeat-0 / 15 / 30 / 60` 四个选项——不重复 / 每 15 分钟 / 每 30 分钟 / 每 1 小时；存 `settings.notify_repeat_min`。
- **下次提醒预览**（`Key('reminder-next-text')`）：开启时显示 `今天 21:00` / `明天 21:00` 之类（按 `nextReminderSlot` 与当前是否还有未确认账号计算）。
- **试发一条通知**（`Key('reminder-test-button')`）：需先打开开关；成功/失败说明写入 `Key('reminder-notice')`。测试通知标题加「【测试】」前缀；如果今天全部确认完了，用不点名账号的兜底文案。
- **Android 通知权限行**（仅 Android）：显示 `系统通知权限：已允许 / 未允许（到点可能不提醒）/ 检查中…`，旁边「允许通知」按钮会发起系统弹窗请求；拒绝时会有红色提示 `系统通知权限还没打开：请允许每日二游发送通知，否则到点提醒可能不会出现。`
- **Windows 托盘说明**：开启「每日提醒」或「记录本机游戏启动」时，点窗口关闭按钮会隐藏到托盘继续运行；两项都关时关闭窗口就退出。
- **开机自启**（仅 Windows，`Key('autostart-switch')`，默认关）：`登录 Windows 后在托盘静默启动（只写当前用户的开机启动项，可在本页随时关闭）。`
- 「关于」版本行改为 **M4**，并补一条「已具备（M4，默认关闭）…提醒只读清单，不会替你确认」；「尚未具备」补上 Windows 完全退出后的提醒与启动记录采集、勿扰时段、Android 真机通知到达率/省电策略未验证。

### 2.2 提醒文案与触发规则

- 今天还有未确认账号时：
  - 标题：`每日二游 · 还有 N 个账号没确认`
  - 正文：按首页游戏顺序每款一行 `游戏名：账号1、账号2`；总长超过 200 字符（`reminderBodyMaxChars`）截断并以 `…` 结尾。
- 没有未确认账号时：Windows 到点静默跳过；Android 的下一个槽位（通常是明天）用兜底文案：标题 `每日二游 · 今日奖励别忘了确认`，正文 `打开每日二游，看看今天的清单还有哪些账号没确认。`（不暴露任何账号名）。
- 「今日未确认」按各游戏自己的日界与刷新时间由 `AppController.reminderPending()` 只读计算；所有状态（含 M3 同步进来的记录）都以当前读模型为准。
- **槽位**：从设定时间 `minute` 起、每隔 `repeatMinutes` 一个槽位；重复只到当天 23:59 前的最后一个槽位，不跨天。`latestReminderSlot(now, minute, repeat)` 给出此刻已到点的最近槽位；`reminderSlotKey(slot)` = `yyyy-MM-dd HH:mm` 用作 `settings.notify_last_slot` 去重键。
- **Windows 应用内计时**：`Timer.periodic` 每 10 秒（仅在提醒开启时）执行 `_checkDueReminder()`。若最近槽位已到点且不是 `notify_last_slot`：先把槽位写进去重；如果 `now - slot > 2 分钟`（应用那时没运行/被挂起）则**不补发**、只记为已处理；否则若今天还有未确认账号就调 `showNotification`（托盘气泡）发一条；发送返回 false 时写红色提示 `到了提醒时间，但系统没有接受通知（Windows 需要托盘图标就绪）。`
- **Android 原生排程**：Dart 每次状态变化（`notifyListeners`）后把 `buildReminderSchedule()` 的 `ReminderSchedule.toMap()` 合并到微任务推给 `daily_gacha/platform` 的 `syncReminderSchedule`；`signature` 相同就跳过（减少跨平台调用）。用户显式改开关/时间/重复时强制推。应用启动与每次秒级 ticker（`startTicker`）也会触发；即使提醒是关闭的，也会推一份 `enabled=false` 给原生以取消旧闹钟。原生 `ReminderScheduler` 用 SharedPreferences（`dg_reminder`）保存：enabled、minute、repeat_minutes、today_key、today_pending、today_title/body、all_title/body。通知渠道 `daily_reminder`（名称「每日提醒」，IMPORTANCE_HIGH），通知 id `20260401`，点击通知打开应用。到点 `ReminderReceiver → ReminderScheduler.onAlarm`：若 `today_pending && today_key == 今天` 用今天的精准文案，否则用兜底文案；发通知后 `scheduleNext` 排下一位；到点排程用 `setExactAndAllowWhileIdle`，没有精确闹钟权限（Android 12+ `canScheduleExactAlarms()==false`）时退回 `setAndAllowWhileIdle`（系统可能推迟几分钟，仍会提醒），捕获 `SecurityException` 再降级。
- **Android 重启/升级**：`BootReceiver` 监听 `BOOT_COMPLETED`、`MY_PACKAGE_REPLACED`、`QUICKBOOT_POWERON`，调用 `ReminderScheduler.scheduleNext` 恢复下一个槽位（系统重启会清掉 AlarmManager 闹钟）。如果跨天且应用长期没打开，保存的 `today_key` 已过期 → 用兜底文案（不点名具体账号）。
- **Android 权限**：Manifest 新增 `POST_NOTIFICATIONS`、`RECEIVE_BOOT_COMPLETED`；`ReminderReceiver` 不导出；`BootReceiver` 导出只收上述系统广播。开启提醒开关时若平台支持通知权限请求则先检查再 `requestNotificationPermission()`（Android 13+ 系统弹窗，requestCode 19764）；被拒绝会有提示但不强制回滚开关。`MainActivity` 还提供 `notificationPermissionGranted`、`requestNotificationPermission`、`openNotificationSettings`、`showNotification`、`syncReminderSchedule`。

### 2.3 Windows 托盘、关闭窗口与开机自启

- **托盘图标**（`flutter_window.cpp`，Win32 `Shell_NotifyIconW`）：应用启动即有；tooltip `每日二游 Daily Gacha`。左键单击/双击或点击气泡 → 显示并前置主窗口；右键菜单两项：`打开每日二游`（显示窗口）/ `退出每日二游`（真正退出，先移除托盘图标）。
- **关闭窗口 → 隐藏到托盘**：Dart 侧 `desktopCloseToTrayActive = platform.isWindows && (reminderEnabled || trackingEnabled)`；该值变化时通过 MethodChannel `daily_gacha/desktop` 的 `setCloseToTray` 告诉 runner。`close_to_tray_ == true` 时 `WM_CLOSE` 只 `ShowWindow(SW_HIDE)`；否则照常退出。从托盘菜单退出会把 `quitting_` 置 true 再发 `WM_CLOSE`，因此即使开着常驻也能真正退出。
- **托盘气泡**：`showNotification(title, body)` → runner `ShowBalloon`（`Shell_NotifyIconW(NIM_MODIFY)` + `NIF_INFO`，`uTimeout=10000`，`NIIF_INFO`）；未加托盘图标时返回 false，不崩溃。正文超长已在 Dart 侧截到 200 字符。
- **单实例**（`main.cpp`）：`CreateMutexW(L"Local\\DailyGacha.SingleInstance.v1")`，已存在时 `FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"daily_gacha")` 找到已有窗口，`PostMessageW(kShowExistingInstanceMessage = WM_APP + 102)` 让它从托盘/最小化恢复显示，然后自己以 0 退出。正常关掉所有窗口但程序仍在托盘时，再次双击 exe 就是唤回而不是开第二个。
- **`--tray` 静默启动**（开机自启用）：`main.cpp` 在创建窗口前解析命令行里的 `--tray`，传给 `FlutterWindow(project, start_hidden)`；`OnCreate` 的首帧回调在 `start_hidden_` 为 true 时不调用 `Show()` → 窗口不可见但有托盘图标；点图标/再次启动 exe 即显示。普通启动仍显示窗口。
- **开机自启**（`windows_services.dart` `setAutoStart`）：用系统 `reg add HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v DailyGacha /t REG_SZ /d "\"<当前 exe 路径>\" --tray" /f` 写当前用户启动项；关闭时 `reg delete ... /f`（值本来不存在退出码 1 也视为已关闭）。Dart 用 `settings.autostart_enabled` 记住用户选择；应用启动后若该值为 `1`，会再以当前 exe 路径重写一次（防 exe 挪位置后失效），重写失败不崩。写入失败给红字提示，不假装成功。

## 3. 数据模型与迁移

- **数据库结构零改动**：`user_version` 仍 4、`schema_version` 仍 4，无新表、无新列、无新同步表。所有新状态都在既有的 `settings` 键值表里（**仅本机、不参与 M3 同步**）：
  - `notify_enabled`：`'1'` / `'0'`，无该键 = 关闭（默认）。
  - `notify_minute`：0–1439 的分钟数，缺省/非法时按 21:00（1260）。
  - `notify_repeat_min`：`0 / 15 / 30 / 60`，缺省/非法按 0。
  - `notify_last_slot`：Windows 已处理过的提醒槽位键（`yyyy-MM-dd HH:mm`），防同一槽位重复弹；也是「错过不补发」的标记。
  - `autostart_enabled`：Windows 开机自启的用户选择（`'1'` / `'0'`，默认关）。实际生效看 HKCU Run 的 `DailyGacha` 值。
- Android 原生侧另有 SharedPreferences `dg_reminder`（提醒设置 + 当天文案快照）；Windows 侧只有内存中的托盘/计时器状态。
- 提醒设置是各设备本地设置，**不会**通过 M3 同步到另一台设备；两台设备要分别开启与设时间。

## 4. 实现位置

| 位置 | 改动 |
|---|---|
| `app/lib/core/reminder.dart`（新，209 行） | 纯逻辑：`defaultReminderMinute=21*60`、`reminderRepeatOptions=[0,15,30,60]`、`reminderBodyMaxChars=200`、`normalizeReminderMinute/Repeat`、`formatReminderMinute/Repeat/When`、`ReminderPending` / `ReminderContent`、`todayReminderContent`（按游戏分组、截断）、`fallbackReminderContent`、`latestReminderSlot`、`nextReminderSlot`、`reminderSlotKey`、`ReminderSchedule`（`toMap` / `signature`）。 |
| `app/lib/platform/reminder_platform.dart`（新，41 行） | 新的 `ReminderPlatform` 接口（**不往 `PlatformServices` 加方法**，M2/M3 的测试假实现不用改）：`supportsNotifications`、`usesInAppReminderTimer`、`supportsAutoStart`、`supportsNotificationPermission`、`notificationPermissionGranted()`、`requestNotificationPermission()`、`openNotificationSettings()`、`showNotification(...)`、`syncReminderSchedule(ReminderSchedule)`、`setCloseToTray(bool)`、`setAutoStart(bool)`。 |
| `app/lib/platform/windows_services.dart` | `WindowsPlatformServices implements PlatformServices, ReminderPlatform`；`MethodChannel('daily_gacha/desktop')` 的 `showNotification` / `setCloseToTray`；`setAutoStart` 用 `reg` 写/删 HKCU Run；通知权限恒为 true、不请求；`syncReminderSchedule` 空操作；`usesInAppReminderTimer=true`。 |
| `app/lib/platform/android_services.dart` | `AndroidPlatformServices implements PlatformServices, ReminderPlatform`；通过既有 MethodChannel 调 `notificationPermissionGranted` / `requestNotificationPermission` / `openNotificationSettings` / `showNotification` / `syncReminderSchedule`；`usesInAppReminderTimer=false`、`supportsAutoStart=false`。 |
| `app/lib/app_controller.dart` | M4 提醒段（约 300 行）：`reminderPlatform/reminderSupported`；`reminderEnabled/reminderMinute/reminderRepeatMinutes/notificationPermissionGranted/autostartEnabled/autostartSupported/desktopCloseToTrayActive`；`reminderPending()`、`buildReminderSchedule()`、`nextReminderPreview()`；`_ensureReminderTimer` + `_checkDueReminder`（10 秒轮询、2 分钟错过不补发、`notify_last_slot` 去重）；`_scheduleReminderSyncIfNeeded` + `_pushReminderSchedule`（微任务 + 排程签名去重，`notifyListeners` 与 `startTicker` 触发）；`setReminderEnabled`（Android 先检查再请求权限；`_applyDesktopShellOptions` 同步 close-to-tray；强制推排程）、`setReminderMinute`、`setReminderRepeatMinutes`、`refreshNotificationPermission`、`requestReminderPermission`、`openReminderNotificationSettings`、`sendTestNotification`、`_applyDesktopShellOptions`、`setAutoStartEnabled`；`reminderNotice` 状态字段。 |
| `app/lib/ui/settings_page.dart` | 新增「每日提醒」卡（开关、说明、时间按钮、试发、重复选项、下次提醒、权限行、桌面托盘说明）与「开机自启」开关（仅 Windows 支持时显示）；新增 `_ReminderTimeDialog`（小时/分钟下拉）；About 版本行改 M4 并补通知/尚未具备说明；引入 `reminder.dart` / `dart:async`。 |
| `app/lib/core/calendar.dart` | 删除重复的 `defaultReminderMinute` 定义（统一放进 `core/reminder.dart`）。 |
| `app/windows/runner/flutter_window.h` / `.cpp` | 构造函数加 `start_hidden`；`OnCreate` 建 `daily_gacha/desktop` channel、`AddTrayIcon()`、首帧回调仅在非隐藏时 `Show()`；`ShowBalloon`、`ShowMainWindow`、`HideMainWindow`、`ShowTrayMenu`（打开/退出）；`WM_CLOSE` 在 `close_to_tray_ && !quitting_` 时隐藏；托盘回调左键/双击/气泡点击显示、右键菜单；`kShowExistingInstanceMessage` 显示窗口；`OnDestroy` 移除托盘图标。 |
| `app/windows/runner/main.cpp` | 单实例互斥量 + 通知已有窗口显示；在 `std::move` 之前解析 `--tray`（首轮冒烟发现的顺序 bug，见 5.4）；`window.SetQuitOnClose(true)`。 |
| `app/windows/runner/app_messages.h`（新） | `kShowExistingInstanceMessage = WM_APP + 102`。 |
| `app/windows/runner/CMakeLists.txt` | runner 源/链接更新（新增 `app_messages.h`；`shell32` 等）。 |
| `app/android/.../ReminderScheduler.kt`（新，299 行） | 保存排程到 SharedPreferences（`dg_reminder`）；`syncSchedule`（写设置、取消失效旧闹钟并重排）；`cancel`；`nextSlotMillis`（与 Dart `nextReminderSlot` 同规则，跨天用兜底文案）；`scheduleNext`（`setExactAndAllowWhileIdle`，无精确闹钟权限/异常时降级为 `setAndAllowWhileIdle`）；`onAlarm`（发通知并排下一个槽位）；`canPostNotifications` / `ensureChannel`（渠道 `daily_reminder`）/ `postNotification`（通知 id 20260401、BigTextStyle、点击打开 MainActivity）/ `openNotificationSettings`。 |
| `app/android/.../ReminderReceiver.kt`（新，21 行） | `BroadcastReceiver.onReceive` → `ReminderScheduler.onAlarm`。 |
| `app/android/.../BootReceiver.kt`（新，25 行） | 监听开机/应用升级广播 → `ReminderScheduler.scheduleNext`。 |
| `app/android/.../MainActivity.kt` | `daily_gacha/platform` channel 新增 `notificationPermissionGranted` / `requestNotificationPermission` / `openNotificationSettings` / `showNotification` / `syncReminderSchedule`；`requestNotificationPermission(result)` 用 `requestPermissions(POST_NOTIFICATIONS)`（requestCode 19764）并 `onRequestPermissionsResult` 回传；`showNotification` 调 `ReminderScheduler.postNotification`。 |
| `app/android/app/src/main/AndroidManifest.xml` | 新增 `POST_NOTIFICATIONS`、`RECEIVE_BOOT_COMPLETED` 权限；注册 `ReminderReceiver`（exported=false）与 `BootReceiver`（exported=true，BOOT_COMPLETED / MY_PACKAGE_REPLACED / QUICKBOOT_POWERON）。 |
| `app/test/reminder_test.dart`（新，124 行，10 个测试） | 四个 group：`提醒设置与格式`（默认值与非法值规整 1 个）、`提醒文案`（按首页顺序分组/无未确认时 pendingCount 0 正文空/兜底文案不暴露账号/超长截断 4 个）、`提醒槽位`（latest 到点前无、到点或之后取最近槽位/重复只在当天内/nextReminderSlot 今天未完成与全部完成/reminderSlotKey 4 个）、`ReminderSchedule`（toMap 字段齐全 1 个）。 |
| `app/test/m4_widget_test.dart`（新，321 行，5 个测试） | ① Windows 设置 → 每日提醒：默认关闭，打开后可设时间/重复、试发、开机自启，关闭后恢复（widget）；② Windows 应用内计时：到点按今天未确认账号发一条、同一槽位不重发、全部完成时静默（`test` + `FakeAsync`/假平台）；③ Android 设置：打开开关先请求通知权限、未允许有提示、允许后更新、时间/重复变更推给原生排程、确认后今日清单不计入（widget）；④ Android 启动时推一份排程（即使默认关闭也推 `enabled=false` 让原生取消旧闹钟）（`test`）；⑤ 不支持系统通知的平台：设置页说明原因、开关不可用（widget）。 |

## 5. 验证记录（2026-12-27，实现提交 `395d030`）

### 5.1 静态检查与测试

- `flutter analyze --no-pub` → `No issues found! (ran in 3.8s)`。
- `flutter test --no-pub` → `00:09 +80: All tests passed!`
  - 原有 65 个测试保持通过（core 19、widget 5、m2_data 13、m2_1 5、m2_2 4、m2_widget 3、m2_windows_live 1、m3_sync 9、m3_widget 2、m3_1_widget 4；`m3_widget` 与 `m3_1_widget` 用真实回环 HTTP）。
  - 新增 `reminder_test.dart` 10 个 + `m4_widget_test.dart` 5 个（3 个 `testWidgets` + 2 个 `test` 直接驱动 `AppController`/假平台）。
- 边界：自动化测试里的「计时到点」用假平台 + 注入时钟（`AppController(now: ...)`）驱动；没有真的等到系统时间到点再让 Windows 弹气泡。

### 5.2 构建

- 环境：Windows；`PUB_CACHE=E:\engineering\.tools\pub-cache`；`JAVA_HOME=E:\engineering\.tools\jdk\jdk-17.0.21.1+2`；`ANDROID_HOME`、`ANDROID_SDK_ROOT`=`E:\engineering\.tools\android-sdk`；cwd `app/`。
- `flutter build windows --release --no-pub` → exit 0，20.3 s（日志 `.tools/m4_build_win.txt`）；修复 `--tray` 后重建 exit 0，约 11.1 s（日志 `.tools/m4_build_win2.txt`）。
- `flutter build apk --release --no-pub` → exit 0，60.6 s，`app-release.apk` 54.3 MB（日志 `.tools/m4_build_apk.txt`）。该 APK 的 Dart 代码在 `--tray` 修复前后未变，APK 未重打。

### 5.3 产物核对（`.tools/m4_artifact_check.py` → `.tools/m4_artifact_report.txt`）

| 产物 | 大小（字节） | SHA-256 | 说明 |
|---|---:|---|---|
| Windows `data/app.so` | 6,734,808 | `ac93a731e53c2277711126d0550983a8a25327e2b7b54a50564f818e295bf7a9` | 必备 M4 文案缺 0；旧文案 0 命中 |
| Windows `daily_gacha.exe` | 131,584 | `7f4a66f97a7b3f46744be9a2063b5bc46a5a3bc9f382965f5a72334cb83fc850` | 修复 `--tray` 后重建；UTF-16 必备文案缺 0（含单实例互斥名、托盘提示、`--tray` 等；`--tray` 字面量被编译器内联，改为查单实例互斥量名） |
| `app-release.apk` | 56,936,253 | `ce04b9733dee3138513cb88d7c6eb8a69a429f011544975162773cf512f3bfe2` | 70 个条目，含 `classes.dex` 与 Flutter assets；dex 必备 M4 文案缺 0、旧文案 0 命中 |
| `lib/arm64-v8a/libapp.so` | 6,030,296 | — | 缺 0；旧文案 0 命中 |
| `lib/armeabi-v7a/libapp.so` | 6,652,488 | — | 缺 0；旧文案 0 命中 |
| `lib/x86_64/libapp.so` | 6,226,904 | — | 缺 0；旧文案 0 命中 |

- 检查方式：Dart AOT 的 `app.so` / `libapp.so` 按 UTF-8 与 UTF-16LE 两种编码查中文必备文案；APK 内 `classes.dex` 按 UTF-8 查 Java/Kotlin 侧文案。
- `mapping.txt`（4,000,687 字节）检查：`ReminderReceiver` → `com.dailygacha.daily_gacha.ReminderReceiver`、`BootReceiver` → `com.dailygacha.daily_gacha.BootReceiver` 未被混淆改名；`ReminderScheduler` 被压缩为短名（obfuscated_name 有值）——说明 R8 实际处理了新增类，而 Manifest 引用的两个 Receiver 保留原名可被系统实例化。
- aapt2（build-tools 36.0.0）dump permissions：`PACKAGE_USAGE_STATS`、`INTERNET`、`POST_NOTIFICATIONS`、`RECEIVE_BOOT_COMPLETED`、`DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`；xmltree 确认 `ReminderReceiver` / `BootReceiver` / `MainActivity` 存在、`usesCleartextTraffic=true`；package `com.dailygacha.daily_gacha`，versionName 1.0.0。
- 说明：`.tools/m4_artifact_check.py` 早期版本曾把「每 15 分钟」当作整段字面量去查（源码实际是 `'每 $minutes 分钟'` 插值），改为查格式化片段；`--tray` 也因 MSVC 字符串内联改为查单实例互斥量名（`Local\DailyGacha.SingleInstance.v1`）来确认 runner 新代码已编入。最终报告缺失均为 `[]`。

### 5.4 Windows Release 副本冒烟（真实库只读备份，不触碰真实数据）

准备：`.tools/m4_smoke_prep.py` 用 SQLite 在线备份把真实库只读复制到 `.tools/smoke-m4/DailyGacha/daily_gacha.db`，复制 `device_id.txt`、`icons/`，并把 Release 目录复制到 `.tools/smoke-m4/app`。

- 备份前真实库：159,744 字节，SHA-256 `5c89de87e7da074fc55150c313d466e7d3e342109488fb3eb6e12f32cad83505`，integrity ok，`user_version=4`；games 10、servers 11、accounts 12、confirm_ops 40、makeup_ops 10、game_links 5、launch_facts 9、sync_peers 0；settings 只有 `sync_enabled='1'`、`tracking_enabled='1'`（没有 `notify_*` / `autostart_*`，即提醒默认关闭）。
- 冒烟脚本只改**副本**库（`.tools/m4_smoke_config.py`）：reminder 模式设 `notify_enabled='1'`、`notify_minute` 取当前分钟、`notify_repeat_min='0'`、删除 `notify_last_slot`；plain 模式设 `notify_enabled='0'`；两种模式都把 `tracking_enabled`、`sync_enabled` 置 0。启动时 `APPDATA=E:\engineering\.tools\smoke-m4` 指向副本，不写真实 `%APPDATA%`；也不写注册表开机项。
- 驱动 `.tools/m4_smoke_driver.ps1`（Add-Type 调 user32 `FindWindowW` / `IsWindowVisible` / `IsWindow` / `PostMessageW`）：

| 场景 | 配置 | 结果 |
|---|---|---|
| A 提醒开启 + 正常启动 | reminder；窗口可见 | pid 34672 启动后窗口可见（hwnd 1905850）；12 s 后副本 `settings.notify_last_slot='2026-12-27 13:16'`、`notify_minute='796'`（说明到点检测真的执行并写入去重槽位）；`WM_CLOSE` 后进程仍活着、窗口 `visible=False`、`IsWindow=True`（隐藏到托盘）；再启动第二个实例：pid 22520 以 0 退出、原进程窗口恢复可见；强制结束冒烟进程后副本库 integrity ok、user_version 4、各表计数不变。 |
| B 全关 + 正常启动 | plain；窗口可见 | `WM_CLOSE` 后 pid 10008 退出码 0（无托盘常驻，正常退出）。 |
| C `--tray` 静默启动 | reminder；命令行带 `--tray` | 9 秒后窗口 `visible=False`（hwnd 3347436），进程活着；期间到点检测照常执行（`notify_last_slot` 被写成 `2026-12-27 13:16`）；第二个实例 pid 34596 以 0 退出，原进程窗口变为可见；强杀后副本库 integrity ok、计数不变。 |

- **首轮冒烟发现并修复的 bug**：第一轮 C 场景 `--tray` 启动 9 秒后窗口仍可见。读 `win32_window.cpp` 排除 `CreateWindow` 带 `WS_VISIBLE` 后，在 `main.cpp` 找到根因：`project.set_dart_entrypoint_arguments(std::move(command_line_arguments));` 写在 `--tray` 循环之前，`std::move` 后 vector 为空，`start_hidden` 永远为 false → 开机自启会在登录时弹窗。把 `--tray` 检测循环移到 `std::move` 之前并加注释，重建 Windows 后重跑 A/B/C 全过（上表为修复后第二轮，`.tools/m4_smoke_report.txt`）。
- 冒烟前后真实库 SHA-256 都是 `5c89de87…d83505`（未改动）；真实 `HKCU\...\Run` 没有写入 `DailyGacha`（未在副本开 `autostart_enabled`，也没有在真实机点开机自启）。

### 5.5 未做的验证（如实）

- Windows CUA 仍无访问授权：没有截图目检 M4 设置界面、托盘图标、气泡外观；界面结论来自 widget 测试与产物字符串核对。
- **没有在真实 Windows 桌面确认托盘气泡弹出**：验证到的是——到点检测执行并写 `notify_last_slot`、`WM_CLOSE` 隐藏/唤回/托盘退出路径的 Win32 消息行为、以及 `showNotification` 的代码调用；`Shell_NotifyIconW(NIM_MODIFY)` 的返回值失败时只在界面红字提示，未落库，无法从副本库直接断言气泡已显示。Windows 专注助手/通知设置是否会压制气泡未验证。
- **没有在 Android 真机/模拟器上验证**：AlarmManager 是否到点触发、通知栏显示、Android 13+ 权限弹窗、MIUI/HyperOS 等厂商省电策略、重启后 BootReceiver 恢复，均只做了编译+APK 产物（类/权限/Receiver 存在性、R8 mapping）检查；`usesCleartextTraffic` 等沿用 M3。
- **开机自启的真实注册表写入未端到端测试**：`reg add/delete` 逻辑与 UI/假平台测试在；冒烟副本没有开启自启（避免改写真实系统启动项），真实 HKCU Run 检查为无 `DailyGacha` 值。
- 没有真机跨天/跨零点运行测试；「2 分钟错过不补发」与「Android 跨天用兜底文案」规则由纯逻辑单测覆盖，未等真实一天验证。

## 6. 边界与已知限制（如实）

- **Windows 提醒只在应用进程活着时有效**（窗口开着或藏在托盘）。从托盘菜单「退出」/任务管理器结束后不再提醒，也不再采集启动记录；没有 Windows 后台服务或计划任务。
- **Windows 的「通知」是托盘气泡**（`Shell_NotifyIconW` + `NIF_INFO`，显示 10 秒），不是 Windows 10/11 的 Toast/Action Center 卡片；专注助手/系统通知关闭/勿扰可能不显示或静默进入通知中心。气泡被系统压缩时正文可能被截短（Dart 侧已限 200 字符）。
- **错过不补发**：Windows 计时器轮询间隔 10 秒，若到点后超过 2 分钟进程才在跑（或睡眠/卡顿错过），该槽位直接标记已处理、不补弹通知；进程完全退出的时段不会提醒。
- **重复只在当天内**：到 23:59 前最后一个槽位为止，不跨到次日；没有「每 N 小时跨天」「勿扰时段」自定义；重复选项固定 0/15/30/60 分钟；提醒时间 0:00–23:59，默认 21:00，只按本机本地自然日与各游戏自己的日界算「今天」。
- **提醒只是提示**：内容来自当时读模型里尚未确认的账号；不会自动确认、不会写操作日志、不会修改任何确认/补记。全部完成时 Windows 到点静默；Android 的下一个槽位（一般明天）用不点名账号的兜底文案。
- **Android 通知可能推迟或不弹**：无精确闹钟权限时用非精确 `setAndAllowWhileIdle`，系统可推迟几分钟；Android 13+ 未允许通知权限、厂商省电/自启限制会拦截；进程被划掉后仍按最后一次 Dart 推来的排程触发（排程快照可能不是当天最新的，跨天或长期没打开应用用兜底文案，不点名具体账号）；设备重启/应用升级后由 BootReceiver 重排。**这些未在真机验证。**
- **提醒设置、开机自启选择只在本机**（`settings` 表，不进 M3 同步）；Windows 与 Android 要各自设置。Android 不支持开机自启（也不显示开关）；Windows 无通知权限申请项。
- **开机自启只写当前用户**（HKCU）的 `Run\DailyGacha` = `"<当前 exe 路径>" --tray`；exe 挪动后应用启动时会按新路径重写一次，但若从未再启动旧路径会失效；Windows 设置里的「启动应用」开关或安全软件可能拦截；取消勾选会删除该值（不存在也算关闭）。**开启过自启后回滚到旧版本（M3-1 及更早）时，旧版本不认识 `--tray` 也不写回启动项**：请先在 M4 设置里关闭开机自启，或手动删 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 下的 `DailyGacha`。
- **单实例**用命名互斥量 `Local\DailyGacha.SingleInstance.v1` + 按窗口类 `FLUTTER_RUNNER_WIN32_WINDOW`/标题 `daily_gacha` 查找已有窗口；若未来改了窗口标题需要同步改这里（当前固定）。第二个实例即使在 `--tray` 下也会唤回已有窗口后退出。
- 应用打包 versionName 仍为 1.0.0（只有「关于」写 M4 与 git tag）；旧窗口需关闭重开/用新 APK 覆盖安装才加载 M4（Android 覆盖安装后 BootReceiver 的 MY_PACKAGE_REPLACED 会重排已保存排程）。
- M3 的边界全部照旧：同步不加密、无云端、只在局域网；跨网络不可达。

## 7. 存档与回滚

- **实现提交**：`395d0300d1eb4967bf92df89888013923da4fb85`（`395d030`），`feat(app): M4 每日提醒、托盘常驻与开机自启`；19 个文件，+2098 / −16；父提交 `3a29eb4`（M3-1 文档归档）。
- **标签**：`v1.9-m4-reminders` 指向 `395d030`；上一标签 `v1.8-m3-1-nav-status` 指向 `3ddb5e4` 不变。
- **DSH 手动快照**：`20261227-131921-7a6e`，原因「M4 交付存档：每日提醒、托盘常驻与开机自启（实现提交 395d030）」，tags `daily-gacha`、`v1.9-m4-reminders`，6 个文件。
- **文档提交**：`docs: M4 交付说明与决策记录（每日提醒 · 托盘常驻 · 开机自启）`（见 `git log -- docs/m4-delivery.md` 最新一条）；其后一条 `docs: record M4 archive commit and snapshot` 只补记本段。
- **APK**：`C:\Users\ASUS\Desktop\DailyGacha-M4-release.apk`（56,936,253 字节，SHA-256 `ce04b9733dee3138513cb88d7c6eb8a69a429f011544975162773cf512f3bfe2`，与构建产物一致）；桌面保留 `DailyGacha-M3-1-release.apk`、`DailyGacha-M3-release.apk`、`DailyGacha-M2-4-release.apk`。
- **Windows 可执行文件**：`app\build\windows\x64\runner\Release\daily_gacha.exe`（整个 Release 目录可拷走运行；当前构建含 `--tray` 修复）。
- **回滚**：代码 `git checkout v1.8-m3-1-nav-status -- app/` 可回到 M3-1（会丢掉 M4）。数据库仍 v4，无需迁移；旧版本会忽略多出来的 `notify_*` / `autostart_*` 设置键。**若开过开机自启，先关掉或手动删 HKCU Run 的 `DailyGacha` 值**，否则登录时仍会带 `--tray` 启动（旧版不识别该参数）。DSH 手动快照只保存配置/插件状态，不含应用代码与数据库。
- 回滚旧版不会回退已产生的同步/确认数据；如需保留当前记录，先备份 `%APPDATA%\DailyGacha`。

## 8. 下一里程碑

- **M4** 已交付（本文件）。
- **M5（未开始）**：双端正式打包与发布（如签名、版本号、发布说明）。
- **可选（未承诺）**：TURN/加密私有组网、后台执行跨网同步、Windows 服务级后台、勿扰时段、冲突详情可视化、Android 真机通知到达率/省电适配实测。

---

文档提交：见 `git log -- docs/m4-delivery.md` 最新一条；归档补记见倒数第二条。