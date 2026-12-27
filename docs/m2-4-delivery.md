# M2-4 修订交付：今日页只留一个补记入口，发现对话框只负责发现与纳入

> 交付时间：2026-12-27 上午（Asia/Shanghai）
> 范围：用户真机试用 M2-3 后提出的 2 点修改（原话要点见 `docs/decisions-daily-gacha.md`「需求修订 M2-4」）
> 命名说明：延续修订编号 M2-1 / M2-2 / M2-3，本批为 **M2-4**；原计划里的「M3 多设备同步」尚未开始，不占用 M3 编号。
> 对应基线：`docs/decisions-daily-gacha.md`（含「需求修订 M2-4」）
> 存档：见文末「存档与回滚」

## 1. 这一版解决什么

用户试用 M2-3 后提了两点（原话要点）：

1. 「这个发现本机游戏里的选游戏功能怎么还在？」
2. 「第二张图你不觉得很重复吗？为什么又有昨日已补记又有两个跳转日历界面的补记功能，把昨日已补记（或者昨日已撤回补记）这个提醒删了，两个补记按钮只留一个，主界面干净一点，具体补记去日历页面管理就可以了。」

M2-3 把今日页的补记统一成了「点一下跳日历」，但账号卡底部仍然保留着「昨天已完成 / 昨日已补记 + 撤回补记 / 昨日已撤回补记」这行旧提示，使卡片上同时出现两条与补记有关的操作；「发现本机游戏」里也还留着 Windows 的「没找到？手动选择程序或目录」一整个区块（「选择程序…」「选择目录…」）。这一版把两处都清掉：**今日页账号卡底部只剩一个跳转日历的补记入口；「发现本机游戏」只负责发现和纳入清单。**

本批**只改界面与入口**：补记规则、日历涂色规则、数据模型、`LocalStore` / `AppController` / 平台层都没有改。手动指定程序或目录识别游戏的能力还在，只是入口统一收在主页面的「添加游戏」里。

## 2. 用户能看到、点到什么

### 2.1 今日页账号卡：只剩「每日奖励已领完（/ 撤回）」和一个补记链接

- 账号卡操作区只保留主操作：未完成时是 **「每日奖励已领完」**，已完成时是 **「撤回」**。原来的 **「没领完 / 补记」** 按钮及其说明弹窗（`_HowToDialog`）一并删除。
- 未完成且今天之前确认过、后来又撤回时，仍会显示一行说明：**「今天之前确认过，现已撤回；重新确认即可。」**
- 卡片底部只保留一条绿色可点文字：**「哪天领完忘了记？点击跳转日历界面补记」**。点一下切到「日历」页（默认本月并选中今天），由用户自己选要补记的哪天；补记与撤回补记都在日历页里完成。
- **昨日提醒全部从今日页移除**：不再出现「昨天已完成」「昨日已补记」「撤回补记」「昨日已撤回补记」。昨天或更早的完成、补记、撤回记录仍完整保存在库里，去日历页看颜色和当天明细；日历页的「补记已领完」「撤回补记」「撤回确认」按钮都没有改。
- 卡片上的状态胶囊（「尚未确认」/「今日已领完」/「已补记」）与游戏名旁的「今天启动过」提示均不变。

### 2.2 「发现本机游戏」：只剩发现候选 + 纳入清单

- 删掉了 Windows 的整个手动选择区块：标题「没找到？手动选择程序或目录」、说明文字、**「选择程序…」「选择目录…」** 两个按钮、识别中的转圈与失败提示（`_pick`、`_manual`、`_picking`、`_pickError`）。
- 对话框现在只列扫描结果：每条候选仍是图标 + 名称 + 来源（「注册表」「Steam」「扫描」等）+ 识别标记；未纳入的显示 **「纳入清单」**，已纳入的显示 **「已在清单」**；底部操作区只有 **「完成」**。顶部「记录本机游戏启动（默认关闭）」开关不变。
- 顶部指引卡片不变：Windows「要手动添加游戏？请回到主页面，点右上角的『添加游戏』：可以手动输入名称，也可以指定程序或目录来识别。」Android「…点右上角的『+』（添加游戏）：可以输入游戏名称，或从本机全部已安装应用里选择。」
- **以前手动定位过、已纳入清单的绑定仍会出现在发现列表中**（来源标「手动定位」，显示「已在清单」）。这是本机绑定记录（`game_links.label` / `icon_ref`）按 M2-2 需求留档的结果，不是被删掉的手动选择入口；列空时的提示也相应精简为「没有找到本机已安装的游戏。只要应用在系统里被标记为游戏，下次扫描会再列出来。」/「没有识别到本机已安装的常见二游。」。
- 手动添加游戏只有一条路：主页面右上角 **「添加游戏」**。Windows 的「用本机程序精准识别（可选）」（粘贴路径、「浏览程序…」「浏览目录…」「识别这个路径」）以及 Android 的「选择本机已安装的应用…」都在这个弹窗里，本次未改。

### 2.3 版本文案

设置页「关于」中的版本行改为 **「当前版本 · M2-4 自动识别与启动记录（修订：日历、游戏级启动提示、手动定位留档、自定义名称与图标、入口精简）」**，并把「给昨天补记」等旧描述改为「补记、撤回补记都在日历页里操作，今日页只保留一个跳转链接；昨天及更早的完成记录也去日历页查看。」

## 3. 数据模型与迁移

- **不变**：`user_version = 3`，`schema_version = 3`，表结构、`LocalStore`、`AppController`、平台层（Windows/Android 原生、发现、启动记录、图标存储）全部未改。
- 本批只在 Flutter 界面层删除、重排了若干 Widget，并同步修改两个 widget 测试的断言与流程；不需要迁移，也不影响已有数据。

## 4. 实现位置

| 文件 | 变化 |
| --- | --- |
| `app/lib/ui/home_page.dart` | `_AccountCard` 删除「没领完 / 补记」`TextButton`；整块删除 `_Footline`、`_HowToDialog`、`_OptionRow`；账号卡底部保留唯一绿色 `InkWell` 链接「哪天领完忘了记？点击跳转日历界面补记」→ `_HomePageState._showCalendar()`；保留撤回后的说明文字。与补记相关的 `_showCalendar` / 日历页未改。 |
| `app/lib/ui/discovery_dialog.dart` | 删除 `_manual`、`_picking`、`_pickError`、`_pick` 及 Windows 手动选择程序/目录的整段 UI；候选只来自 `lastScan.candidates`（不再合并 `_manual`）；空列表提示与类注释同步更新；保留重启扫描、启动跟踪开关、候选列表「纳入清单」/「已在清单」、顶部指引、「完成」按钮。 |
| `app/lib/ui/settings_page.dart` | 仅「关于」里的版本行与旧功能描述文字更新（M2-4）。 |
| `app/test/widget_test.dart` | 「今日页只保留一个跳转日历的补记入口」用例重写：断言没有「没领完 / 补记」「昨日已补记」「撤回补记」「昨天已完成」「昨日已撤回补记」；唯一链接存在 → 进日历点 25 日 → 补记已领完 → 原 `confirm_ops` 仍为空（补记只追加 `makeup_ops`）→ 回今日页无昨日提醒 → 再进日历撤回补记 → 回今日页仍干净。 |
| `app/test/m2_widget_test.dart` | 发现对话框用例重写：断言没有「选择程序…」「选择目录…」「没找到？手动选择程序或目录」「手动输入游戏名」；只留「完成」；点击「完成」后从主页面右上角「添加游戏」添加「绝区零」。 |

删除的类/方法：`_Footline`、`_HowToDialog`、`_OptionRow`、`_AccountCard` 的旧 `TextButton`；`_DiscoveryDialogState._pick`、`_manual`、`_picking`、`_pickError`。未删除任何 Store / 控制器 / 平台层方法。

## 5. 验证记录

- **静态检查**：`flutter analyze --no-pub` → `No issues found! (ran in 1.6s)`（退出码 0）。
- **测试**：`flutter test --no-pub` → `00:04 +50: All tests passed!`（core_test 19、widget_test 5、m2_data_test 13、m2_1_test 5、m2_2_test 4、m2_widget_test 3、m2_windows_live_test 1）。改测试时遇到 `find.textContaining('补记')` 误匹配操作后留在页面顶部的状态提示「已为「主账号」补记 …」，已改为按具体标签精确断言（该提示是一次性操作反馈，不是重复入口）。
- **构建**（`PUB_CACHE` 指向 `.tools\pub-cache`，JDK 17，ANDROID_HOME 指向 `.tools\android-sdk`）：
  - `flutter build windows --release --no-pub` → 成功，25.8s，`app/build/windows/x64/runner/Release/daily_gacha.exe`。
  - `flutter build apk --release --no-pub` → 成功，31.5s，`app/build/app/outputs/flutter-apk/app-release.apk`（52.5MB）。
  - 日志：`.tools\m2_4_build_win.txt`、`.tools\m2_4_build_apk.txt`。
- **产物核对**（`.tools\m2_4_artifact_check.py`，报告 `.tools\m2_4_artifact_report.txt`）：
  - Windows `data/app.so`：6,144,984 字节，SHA-256 `372a792c75f785aa21c3b4a518e4cd4ec816a0ae6a95c689bbc41305d959f038`；`daily_gacha.exe` 90,624 字节，SHA-256 `ac3183a25132895dafdde3e2e513e751a1db5e323db599a6f162e939be436561`。
  - APK：55,066,929 字节，SHA-256 `f4af5e96cb3e76c195cef32ea844eb8ef5d9b4b883d51bcbe40c0ef293b5f57b`；三个 ABI 的 `libapp.so` 大小 arm64-v8a 5,440,472 / armeabi-v7a 5,980,744 / x86_64 5,637,080 字节。
  - 字符串核对：Windows `app.so` 与 APK 三个 ABI 的 `libapp.so` 里，本平台应有的新文案（`M2-4 自动识别与启动记录`、`今日页只保留一个补记入口`、`哪天领完忘了记？点击跳转日历界面补记`、`今天启动过`、`每日奖励已领完`、`撤回补记`、对应平台的主页面添加指引）**缺失 0 项**；旧文案（`给昨天补记`、`确认补记`、`昨天没来得及确认？补记`、`去日历界面补记`、`今天还没确认？`、`没领完 / 补记`、`昨日已补记`、`昨日已撤回补记`、`昨天已完成`、`手动输入游戏名`、`没找到？手动选择程序或目录`、`选择程序…`、`选择目录…`、`从截图识别游戏`）**均为 0 处命中**。另一平台的专属指引在本平台产物中不出现（检查脚本已按平台区分 must-have）。
  - `aapt2 dump permissions`：`android.permission.PACKAGE_USAGE_STATS` 仍在；`aapt2 dump badging`：`package: name='com.dailygacha.daily_gacha'`、`application-label:'每日二游'`、`launchable-activity: com.dailygacha.daily_gacha.MainActivity`。
- **Windows Release 冒烟**（未动真实库）：
  - 把 `app/build/windows/x64/runner/Release` 整体复制到 `.tools\smoke-m2-4\app`，以 `APPDATA=E:\engineering\.tools\smoke-m2-4` 启动副本（数据目录 `.tools\smoke-m2-4\DailyGacha`）。
  - 造副本时用 Python `sqlite3` 在线备份 API 对真实库做只读一致性快照（真实库只读打开、不写）：games 5、servers 6、accounts 7、confirm_ops 36、game_links 5、launch_facts 4；`PRAGMA integrity_check = ok`、`user_version = 3`。
  - 进程 pid 35012 启动后存活、`Responding = True`、主窗口标题 `daily_gacha`；调用 `CloseMainWindow` 后 8 秒内退出，退出码 0。
  - 退出后副本库 `integrity_check = ok`、`user_version = 3`，各表计数与冒烟前一致（settings 1 条）；无异常日志。真实 `%APPDATA%\DailyGacha\` 未被本批脚本写入。
- **未做/不能做**：Windows 新界面没有截图目检（CUA 仍无访问授权）；Android 端没有真机或模拟器，本轮只验证了编译、产物与测试（假平台），未实际安装运行。用户当时还开着一个旧构建的 `daily_gacha` 窗口（pid 15508），要看到 M2-4 界面需要关闭后重新启动；重开即使用这次新构建的 `app.so`。

## 6. 边界与已知限制

- **今日页不再解释「没玩 / 玩了但没领完 / 昨天忘了记」三种情形**：解释弹窗随「没领完 / 补记」按钮一并按用户要求删除。用户不确认时今日卡只显示「尚未确认」，是否有遗漏在日历页看红色格子；要补记先点唯一链接进日历再选日期。
- **「昨天已完成」也一并从今日页移除**：这是「主界面干净一点、昨日提醒删了」的同一处理；如果希望保留这类只读提示，可在后续版本单独加回（不影响数据与日历）。
- **今日页的撤回提示仍保留**：仅在「今天之前确认过、现已撤回」时出现一行文字，它说明的是当天状态，不是补记入口。
- **发现本机游戏仍会显示已纳入的历史手动定位绑定**（来源「手动定位」、状态「已在清单」）；这是本机绑定的留档展示，不会带回「选择程序… / 选择目录…」按钮，也不能从发现对话框发起新的程序选择。
- **补记与撤回补记的入口在日历页**，今日页只有跳转链接；日历页的补记规则（只追加 `makeup_ops`、可撤回、涂色现算）未改变。
- 原计划的 M3 多设备同步、M4 通知 / 托盘 / 后台 / 自启、M5 双端正式打包均未开始；Android 真机验证仍缺设备。

## 7. 存档与回滚

- M2-4 修订实现提交 **`9515747`**（`feat(app): M2-4 修订 — 今日页只留一个补记入口，发现对话框只负责发现与纳入`，2026-12-27，5 文件 +66/−239）；标签 **`v1.6-m2-4-cleanup`**（指向 `9515747`）。
- DSH 手动快照 **`20261227-113708-b89b`**（6 个文件，标签 `daily-gacha`、`v1.6-m2-4-cleanup`，2026-12-27 11:37 创建；说明为 M2-4 实现提交 `9515747` 的存档；本文件与决策记录由紧随其后的 docs 提交纳入版本库）。
- 交付文档与决策记录提交：`9c34e26`（`docs: M2-4 交付说明与决策记录（今日页只留一个补记入口、发现对话框只负责发现与纳入）`，2026-12-27）；本行由紧随其后的 `docs: record M2-4 archive commit and snapshot` 提交补记。
- 上一个可回退版本：`v1.5-m2-3-calendar-link`（`c7d1ad4`）；更早 `v1.4-m2-2-custom`（`3fbde30`）、`v1.3-m2-1-calendar`（`bd19cb4`）。本批**没有改数据库 schema**，回退到 M2-3 / M2-2 / M2-1 仍能打开同一个库且无需迁移；回退到 M2-3 会恢复「昨日已补记 / 撤回补记 / 昨天已完成」提示、`_HowToDialog` 说明弹窗，以及发现对话框的 Windows 手动选择程序/目录区块。
- 真实数据在 `%APPDATA%\DailyGacha\`；本次冒烟用的是复制到临时目录的副本（在线备份），没有动真库，也没有新增备份（旧备份 `daily_gacha.db.before-m2.bak` 等仍在原处）。
- 安装包：桌面 `DailyGacha-M2-4-release.apk`（55,066,929 字节，SHA-256 `F4AF5E96CB3E76C195CEF32EA844EB8EF5D9B4B883D51BCBE40C0EF293B5F57B`；与 `app/build/app/outputs/flutter-apk/app-release.apk` 相同）。桌面同时保留 `DailyGacha-M2-3-release.apk`、`DailyGacha-M2-2-release.apk`、`DailyGacha-M2-1-release.apk` 供回退对比。Windows 可执行文件在 `app/build/windows/x64/runner/Release/`（`daily_gacha.exe` + `data/app.so`，哈希见第 5 节）。

## 8. 下一里程碑

1. 原计划的 **M3 多设备同步**（变更集 + 字段级 LWW + 确认/补记 OR-Set + 删除墓碑 + 手动文件交换优先）。
2. **M4 通知 / 托盘 / 后台 / 自启**。
3. **M5 双端正式打包与发布**（Android 签名、分 ABI 包；Windows 安装包）。
4. 继续按真机反馈补词典并验证云游戏归并；视需要在设置页显示当前已绑定包名 / 图标等诊断。
