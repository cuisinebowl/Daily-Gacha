# M2-2 修订交付：选程序修复、手动定位留档、自定义游戏名与图标、移除截图识别

> 交付时间：2026-12-27 上午（Asia/Shanghai）
> 范围：用户在真机上试用 M2-1 后提出的 5 点修改（原话要点见 `docs/decisions-daily-gacha.md`「需求修订 M2-2」）
> 命名说明：按用户要求，修订批次用 **M2-1 / M2-2** 编号，不再用「M3」称呼修订；原计划里的「M3 多设备同步」尚未开始。上一批交付文档与记录已从 M3 称呼更正为 M2-1（见 `docs/m2-1-delivery.md`）。
> 对应基线：`docs/decisions-daily-gacha.md`（含「需求修订 M2-2」）
> 存档：见文末「存档与回滚」

## 1. 这一版解决什么

| 用户的点 | 这一版的做法 |
| --- | --- |
| 「浏览程序…」选不到 `.exe`，跟浏览目录一样只能选文件夹，要能选到 `.exe` | 找到根因：Windows 选择对话框的 PowerShell 脚本里 `$program` 从未被赋值，程序/目录两条路都进了选文件夹分支。现在把模式（`program` / `directory` / `image`）显式注入脚本：`program` 走 OpenFileDialog，过滤 `*.exe`，标题「选择游戏主程序（.exe）」；`directory` 仍走「浏览文件夹」；`image` 走「选择游戏图标图片」。 |
| 手动定位添加过的游戏要保存到「发现本机游戏」里 | `linkGame` 把所选路径（`label`）与图标引用（`icon_ref`）一并写进 `game_links`；「发现本机游戏」每次扫描后由 `_withSavedLinks` 把扫描没覆盖到的本机绑定补回候选列表，Windows 标「手动定位」、Android 标「已选应用」，已纳入的显示「已在清单」。 |
| 今日清单里的游戏要能自定义游戏名和游戏图标 | 选中游戏卡上的按钮改为「编辑游戏」：顶部可以改游戏名称并「保存名称」，「更换图标…」从本机选图片作为新图标，「恢复自动图标」回到绑定时的图标（没有就显示默认占位）。改名写 `game.name` 字段操作，改图标写 `game.icon_ref` 字段操作，都不动确认历史。 |
| 手机上的截图识别删掉，保留添加应用就够了 | 删除截图对话框、OCR 匹配、图标裁剪、ML Kit 中文 OCR 依赖与相关测试；保留「添加游戏 → 选择本机已安装的应用…」（全部有桌面入口的应用，可搜索，带图标，选后回填名称/图标并绑定包名）和 Android 发现、云游戏名称归并。 |
| 版本别叫 M3，用 M2-1、M2-2 这种 | 上一批提交信息、标签、交付文档、快照备注改称 M2-1（标签 `v1.3-m2-1-calendar`）；本批叫 M2-2（标签 `v1.4-m2-2-custom`）；设置页「关于这一版」的版本行改为 M2-2。原计划 M3 多设备同步的编号与范围不变。 |

## 2. 用户能看到、点到什么

### 2.1 Windows：浏览程序… 现在真的只选 `.exe`

- 「添加游戏」和「发现本机游戏」里的「浏览程序…」现在都弹出标题为「选择游戏主程序（.exe）」的系统打开文件对话框，只列出 `*.exe`；选中后把该 exe 的完整路径填进路径框并立即走 M2-1 的路径识别（读名称、图标，保存时绑定启动记录）。
- 「浏览目录…」仍是「浏览文件夹」（选目录）。「编辑游戏 → 更换图标…」走图片文件对话框「选择游戏图标图片」（`png / jpg / jpeg / webp / bmp / gif`，也保留「所有文件」项）。
- 三个对话框取消时返回空，不报错、不改表单。
- 实测方式与边界：在 `flutter test` 里调用真实 `WindowsPlatformServices`，由外部脚本用 `EnumWindows` 枚举系统顶层窗口确认弹出了 `#32770` 对话框并读取标题，再发 `WM_CLOSE` 取消。三个标题分别是「选择游戏主程序（.exe）」「浏览文件夹」「选择游戏图标图片」，取消后返回值均为 `<null>`（耗时约 1.0–1.3 秒）。**没有**自动点选某个文件走完「选中 → 回填 → 识别」的真实对话框链路；这条链路由假平台实现的 widget 测试覆盖（假 `pickedProgram` → `inspectManualPath` 收到 exe 路径 → 名称回填表单）。

### 2.2 「发现本机游戏」里能看到手动定位添加过的游戏

- 通过「添加游戏 → 选程序/填路径」或「发现本机游戏 → 选择程序… / 选择目录…」纳入的游戏，会在 `game_links` 留下绑定：key 是规范化后的 exe 路径，`label` 是显示路径，`icon_ref` 是图标在应用目录里的相对路径。
- 之后每次打开「发现本机游戏」：本机扫描结果先列出；扫描没覆盖到、但属于未删除游戏的本机绑定，会补在列表里——Windows 候选的来源小标是「手动定位」、Android 是「已选应用」，路径/包名显示在名称下方；已纳入的游戏显示绿色勾「已在清单」，不会重复出现「纳入清单」。
- 通过 Android「选择本机已安装的应用…」选的游戏同样会留在发现列表里。
- 如果同一个程序/包名本来就会被扫描或字典发现，不会重复成两条（优先保留扫描候选）。

### 2.3 今日清单：编辑游戏名与图标

- 宽屏选中游戏卡上的按钮文案从「编辑区服 / 账号」改为「编辑游戏」；窄屏游戏卡上的「管理」也进入同一个弹窗。
- 弹窗顶部（编辑已有游戏时）：当前图标（56px `GameAvatar`）+ 游戏名称输入框 + 「保存名称」；下面一行是「更换图标…」与「恢复自动图标」；下面是原有的每日刷新时间与区服/账号管理，底部按钮不变。
- **保存名称**：去空格后为空 → 「游戏名称不能为空」；与原名相同 → 「名称没有变化」；成功 → 「已把游戏名称改为「新名字」」并同步刷新左侧列表、标题、日历头像等处；失败 → 「改名失败：…」。改名只写 `game.name` 字段操作，不动任何确认、补记、区服、账号。
- **更换图标…**：打开本机图片选择对话框（取消提示「没有选到图片」）；选到后校验并保存：超过 3MB → 「图片太大了（请选 3MB 以内的 PNG / JPG）」；空文件 → 「这张图片是空的，请换一张」；不是能解码的图片 → 「读不出这张图片，换一张 PNG / JPG 试试」；成功 → 「已更换游戏图标」，新图标立刻出现在左侧游戏卡、窄屏切换条、选中游戏卡头、日历和发现列表。保存的字节就是所选图片的原始字节（≤3MB），文件名以 `.png` 结尾存放在应用数据目录的 `icons/games/<hash>.png`，Flutter 的图片解码按内容识别格式。
- **恢复自动图标**：从该游戏的 `game_links` 里找第一条带 `icon_ref` 的记录，把那个图标引用写回 `game.icon_ref`；没有绑定图标就写空值，显示默认的绿色占位图标。提示「已恢复自动识别的图标（没有可用的绑定图标时显示默认图标）」。
- 上述操作点下去立即生效（没有单独的保存按钮）。

### 2.4 Android：截图识别已移除，添加应用保留

- 「添加游戏」不再有「从截图识别游戏（名称 + 图标）」按钮，也没有截图预览、裁剪框、OCR 候选列表等界面；`screenshot_dialog.dart`、`screenshot_match.dart`、`icon_crop.dart` 已删除。
- 保留「选择本机已安装的应用…」：列出本机全部有桌面入口的应用（除本应用；不要求系统标成游戏），可搜索、可只看系统标记为游戏的应用，带图标；选中后回填名称/图标，按钮显示「已选应用：xx（点此重选）」；保存后建立游戏并绑定包名。
- Android 发现（「发现本机游戏」）仍只列系统标为游戏或名称命中二游词典的已安装应用；词典 31 条与开头的「云· / 云」前缀归并仍在（云游戏与本地同款归到同一款）。
- 被移除的还包括：ML Kit 中文文字识别 Gradle 依赖、MainActivity 的 `recognizeText` 方法与 OCR 相关导入、Dart 侧的 `recognizeText` / `OcrResult` / `OcrTextLine` 与词典的宽松匹配辅助函数。`pickImage` 保留下来供「更换图标…」使用。
- 包体积：APK 从 M2-1 的 87,229,799 字节降到 55,083,437 字节（约 52.5MB）。

### 2.5 版本称呼与关于对话框

- 设置页「关于这一版」版本行：「当前版本 · M2-2 自动识别与启动记录（含 M2-1：日历、游戏级启动提示；M2-2：路径识别、手动定位留档、自定义名称与图标）」。
- 「已经能用 / 尚未具备」的清单同步改为 M2-2 的实际状态（不再提截图识别；多设备同步仍写「尚未具备」）。
- 发现本机游戏对话框、启动跟踪卡片里的说明不再有截图识别的说法。

## 3. 数据模型与迁移

- **没有新表、没有改表结构、没有升 schema**：仍是 `user_version = 3`、`schema_version = 3`。`games` / `servers` / `accounts` / `game_links` / 各种操作日志 / `launch_facts` / `settings` 原样使用。
- `game_links` 表在 M2 建表时就有 `label`、`icon_ref` 列，本批开始实际写入：Windows 手动定位/路径识别存所选路径，Android 存包名；`icon_ref` 存应用目录下的图标相对路径。绑定是**本机事实**，不进同步。
- 自定义名称/图标复用既有追加式字段操作：`_setField` 新增 `field == 'icon_ref' && kind == 'game'` 分支，写字段操作的同时更新 `games.icon_ref` 列；顺带把 `games.name` 已有的同步分支也保持。`_setField` 走 Lamport 时钟 LWW，同名冲突由既有合并规则处理。
- 新增/调整的 LocalStore 方法：`setGameIcon(gameId, iconRef)`（无条件写，用于换图标与恢复自动图标）；`iconFilePath(iconRef)` 支持相对路径与绝对路径（自定义图标是相对路径）；`setGameIconIfEmpty` 保留。`linkGame` 在同一事务里检查旧绑定（已删除游戏的旧绑定会清掉再绑）、复用同名未删除游戏或新建游戏、写 `game_links`，并在游戏还没有图标时记一条 `icon_ref` 字段操作。
- 没有新的操作类型；`field_set_ops` 里会多出 `game.icon_ref`（非空=自定义或识别图标，空=恢复默认）与 `game.name`（改名）记录。

## 4. 实现位置

### 4.1 共享（Dart）

- `lib/platform/windows_services.dart`：`_pickPath(String mode)` 统一处理 `program` / `directory` / `image`，模式用 `"$mode = '$mode'\n"` 拼在 PowerShell 脚本开头；`pickProgram()` / `pickDirectory()` / `pickImage()` 分别传入；`_runPsScript('pick', script)` 读取 `PICKED:` 行；`usageLaunches` 保留 `packages` 白名单参数。删除 OCR/图片处理相关方法。
- `lib/platform/platform_services.dart`：`PlatformServices` 去掉 `recognizeText`，保留 `pickImage`（改作文档里的「选本地图片」）、`listInstalledApps`；`NoopPlatformServices` 同步。
- `lib/platform/android_services.dart`、`lib/platform/platform_models.dart`：去掉 OCR 模型与调用；`pickImage` 仍通过 MethodChannel `pickImage` 取缓存文件路径；`listInstalledApps` 返回带 `iconPng`（`b64:`）的应用列表。
- `lib/app_controller.dart`：
  - `_withSavedLinks(DiscoveryScan)`：收集扫描候选已覆盖的游戏 id 与 `platform|key`（含 `extraKeys`），把 `store.gameLinks()` 中未被覆盖的绑定补成 `DiscoveryCandidate`（id `platform:kind:key`，source 按平台为「手动定位」/「已选应用」，`detail` 取 `link.label`，recognized 看 `dictionaryId` 是否非空）。
  - `pickImage()`（吞异常返回 null）；`setGameIconFromFile(gameId, path)`：校验存在/非空/≤3MB → `ui.instantiateImageCodec(bytes, targetWidth: 256)` 解码校验 → `storeIconBytes('custom:$gameId:$micros', bytes)` → `store.setGameIcon` → 返回 null（成功）或可读错误；`restoreAutoGameIcon(gameId)` 找 `store.gameLinks()` 第一条非空 `iconRef` 写回；`iconFileFor(gameId)` 按 `gameIconRef` 取绝对路径。
  - 删除 `recognizeScreenshot` / `pickScreenshot`；`adoptInstalledApp` 仍保留。
- `lib/ui/home_page.dart`：`_GameSetupDialog` 改为 `_GameSetupDialog`（Stateful）能编辑已有游戏——`_editName` 控制器（初始化填当前名称）、`_editIconBusy`、`_editMsg`/`_editError`；`_saveEditName`、`_changeGameIcon`、`_restoreAutoIcon`；编辑模式的标题为「编辑「游戏名」」，新建模式仍显示「添加游戏」；新建只在 Android 显示「选择本机已安装的应用…」，Windows 显示路径识别区（粘贴路径 / 浏览程序… / 浏览目录… / 识别这个路径）；`_SelectedGameCard` 按钮文案「编辑游戏」。
- `lib/ui/game_bits.dart`：`GameAvatar` 用 `controller.iconFileFor(game.id)` 取图（不存在或加载失败回退默认占位），`LaunchHint` 是游戏名旁的「今天启动过」小胶囊。
- `lib/ui/settings_page.dart`：版本行与「已经能用 / 尚未具备」文案更新为 M2-2，去掉截图识别描述。
- `lib/ui/discovery_dialog.dart`：文案去掉截图识别；Windows 手动选择程序/目录入口保留。
- 删除文件：`lib/ui/screenshot_dialog.dart`、`lib/discovery/screenshot_match.dart`、`lib/data/icon_crop.dart`。

### 4.2 Android 原生

- `android/app/src/main/kotlin/com/dailygacha/daily_gacha/MainActivity.kt`：删除 ML Kit 相关导入与 `recognizeText` 分支、删除 BitmapFactory 等；保留/保留修改后的 `scanInstalledApps`（发现用，Dart 侧过滤）、`listInstalledApps`、`hasUsageAccess`、`openUsageAccessSettings`、`usageEvents`（白名单 + 先换上一个包名再跳过本应用）、`pickImage`（`ACTION_GET_CONTENT` + `CATEGORY_OPENABLE` + `image/*`，`startActivityForResult` 取 Uri，复制到 `cacheDir/picked_images/shot_<millis>.img`，供「更换图标…」用）。
- `android/app/build.gradle.kts`：移除 `com.google.mlkit:text-recognition-chinese:16.0.1` 依赖。
- 权限与 queries 未变：`PACKAGE_USAGE_STATS`、`<queries>` 的 MAIN/LAUNCHER 等。

### 4.3 测试

- `app/test/m3_test.dart` → 更名 `app/test/m2_1_test.dart`，删除与截图识别/图标裁剪有关的 4 个测试，保留 5 个。
- 新增 `app/test/m2_2_test.dart`（4 个）：
  1. controller 级「发现本机游戏会带回手动定位的程序，以及从全部应用里选过的应用」；
  2. widget「编辑游戏：可以改自定义名字和图标，也能恢复自动图标」；
  3. widget「添加游戏：浏览程序…走选 .exe 的通道并把识别结果填进表单」；
  4. widget「发现本机游戏列表会显示手动定位添加过的游戏（已在清单）」。
- `app/test/m2_widget_test.dart` 的 `_FakePlatform` 去掉 `ocrResult` / `recognizeText` 等成员；`app/test/widget_test.dart` 把点按「编辑区服 / 账号」改为「编辑游戏」，断言弹窗标题「编辑「原神」」和名称输入框内容。

## 5. 验证记录

环境：Windows 10，Flutter 3.50.x（`E:\engineering\.tools\flutter`），Dart 侧全部 `--no-pub`，JDK 17（`E:\engineering\.tools\jdk\jdk-17.0.21.1+2`），Android SDK（`E:\engineering\.tools\android-sdk`）。

| 检查 | 结果 |
| --- | --- |
| `flutter analyze --no-pub` | `No issues found! (ran in 2.6s)` |
| `flutter test --no-pub` | **50 个测试全过**（`00:06 +50: All tests passed!`）：core_test 19、widget_test 5、m2_data_test 13、m2_1_test 5、m2_2_test 4、m2_widget_test 3、m2_windows_live_test 1 |
| `flutter build windows --release --no-pub` | 成功（27.1s）；`data/app.so` 6,144,984 字节，SHA-256 `C0E7DDB3C82236C5251A2DD263CAB5243FE6AB7A81407B44F167CDDE89ED96E3`；`daily_gacha.exe` 90,624 字节，SHA-256 `AC3183A25132895DAFDDE3E2E513E751A1DB5E323DB599A6F162E939BE436561`（exe 壳未变） |
| `flutter build apk --release --no-pub` | 成功（40.0s），`app-release.apk (52.5MB)`，55,083,437 字节，SHA-256 `A3C5E30EAEAFF55834D895D25218138B512B0381C7FD36BCE72B577965EAC6D7`；对比 M2-1 的 87,229,799 字节 |
| APK 产物核对 | zip 条目 70 个；无 `mlkit` / `tflite` / `ocr` / `Hani` 等条目，dex 不含 `mlkit`；三 ABI 的 `libapp.so` 都在（arm64-v8a 5,440,472 / armeabi-v7a 5,997,128 / x86_64 5,637,080 字节）；三份 `libapp.so` 都含本批新文案（保存名称、更换图标、恢复自动图标、已更换游戏图标、手动定位、已选应用、今天启动过、选择本机已安装的应用、浏览程序、浏览目录），都不含旧截图识别/裁剪文案（从截图识别游戏、识别截图、使用这个结果、选择截图、裁剪图标） |
| Windows `app.so` 文案核对 | 含本批新文案（Android 专属的「选择本机已安装的应用」除外，预期），旧截图/裁剪文案均不存在 |
| 真实 Release 冒烟 | 把真实数据目录复制到临时 `APPDATA`（含 `icons/`）后启动新 exe：进程 PID 26492 存活 9 秒、窗口标题 `daily_gacha`、`RESPONDING=True`、`CloseMainWindow` 成功、退出码 0；冒烟后库 `integrity_check=ok`、`user_version=3`、`schema_version=3`，12 张表含 `game_links`，各表行数与冒烟前一致（accounts 6、confirm_ops 6、delete_ops 3、field_set_ops 27、game_links 4、games 4、launch_facts 1、makeup_ops 4、meta 3、servers 5、settings 1）；真实库 `%APPDATA%\DailyGacha\daily_gacha.db` 冒烟前后 SHA-256 均为 `D1819DC0348CB4B64CAA151EA2EF8E15112E7CC960D24E9E0E82964AEC859CCA`，**未被改动** |
| 真实系统对话框探针 | `flutter test` 内调用真实 `WindowsPlatformServices`，外部 EnumWindows：`program` → `#32770` 标题「选择游戏主程序（.exe）」，取消返回 null（1151ms）；`directory` → 标题「浏览文件夹」，取消返回 null（1019ms）；`image` → 标题「选择游戏图标图片」，取消返回 null（1287ms）。临时探针文件验证后已删除，脚本与输出在 `.tools/` 下可查 |
| 未做 | **Android 没有真机/模拟器验证**：全部应用选择、使用情况访问、更换图标的系统选择器与缓存路径、发现列表里的「已选应用」都只由编译 + Dart 假平台测试覆盖。**Windows 新界面没有人工截图目检**（CUA 无授权）；真实对话框只验证到标题与取消返回，没有在真实对话框里点选文件；未启动任何真实游戏（启动采集仍由 m2_windows_live_test 用系统进程覆盖） |

## 6. 边界与已知限制

- 原计划的 **M3 多设备同步、M4 通知/托盘/后台/自启、M5 双端正式打包与发布**都还没做；M2-2 是 M2 系列的用户修订。同步仍未开始。
- 自定义图标只保存在**本机**应用数据目录（`icons/games/…`），`game.icon_ref` 会随字段日志走 M3 的合并规则，但图片文件本身在另一台设备上不存在，跨设备图标留到 M3/M5 处理。
- 改名与换图标是覆盖式字段（LWW）；重名游戏不会被拦，只是各自独立记录。改名不影响历史确认。
- 「发现本机游戏」里的「手动定位」/「已选应用」来自本机 `game_links`；换机器或清空应用数据后不会存在。链接表不进同步。
- 词典仍是 31 条；没有在词典里的 Windows 游戏要靠「添加游戏 → 指定路径」或发现页的手动选择；Android 云游戏靠前缀归并与全部应用选择，**没有截图识别**这一兜底。
- APK 是通用三 ABI release 包（约 52.5MB），未签名发布流水线、无 ABI 拆分；Android 上仍只做了构建层验证。

## 7. 存档与回滚

- M2-1 修订：提交 `bd19cb4`（原提交信息里的「M3 修订」已更正为「M2-1 修订」，代码树未变；更名前旧提交 `0dc99b8` / `c1f20ab` 由本地备份分支 `backup-m2-1-rename` 保留），标签 `v1.3-m2-1-calendar`；DSH 手动快照 `20261227-102416-6534` 的备注和标签已同步更正为 M2-1。交付文档：`docs/m2-1-delivery.md`（原 `m3-delivery.md`）。
- M2-2 修订：实现提交 `3fbde30`（`feat(app): M2-2 修订 — 选程序修复、手动定位留档、自定义游戏名与图标、移除截图识别`，2026-12-27）；标签 `v1.4-m2-2-custom`（指向 `3fbde30`）；DSH 手动快照 `20261227-110431-85b0`（标签 `daily-gacha`、`v1.4-m2-2-custom`，2026-12-27 11:04 创建；本文件的存档编号由紧随其后的 docs 提交补记）。
- 上一个可回退版本：`v1.3-m2-1-calendar`（`bd19cb4`）；更早 `v1.2-m2-discovery`（`e28f664`）。本批**没有改数据库 schema**，回退到 M2-1 仍能打开同一个库（自定义名称与图标会按 `game.name` / `game.icon_ref` 字段被旧版读到；`game_links.label` / `icon_ref` 只是不再用于发现列表）。
- 真实数据在 `%APPDATA%\DailyGacha\`；本次冒烟用的是临时副本，没有动真库。该目录下另有 M2 前留下的备份 `daily_gacha.db.before-m2.bak`（及 `daily_gacha.db.before-per-game-reset.bak`），本批没有新增备份；当前真库 `daily_gacha.db` 的大小与 SHA-256 见第 5 节。
- 安装包：桌面 `DailyGacha-M2-2-release.apk`（55,083,437 字节，SHA-256 `A3C5E30EAEAFF55834D895D25218138B512B0381C7FD36BCE72B577965EAC6D7`；与 `app/build/app/outputs/flutter-apk/app-release.apk` 相同）。上一个 M2-1 包已改名为 `DailyGacha-M2-1-release.apk`（87,229,799 字节，SHA-256 `098E74B418BA2FE286A6B265D019A0ED2F665613CC0E02960C82D7FB06D09B46`），保留在桌面供回退对比。Windows 可执行文件在 `app/build/windows/x64/runner/Release/`（`daily_gacha.exe` + `data/app.so`）。

## 8. 下一里程碑

1. 原计划的 **M3 多设备同步**（变更集 + 字段级 LWW + 确认/补记 OR-Set + 删除墓碑 + 手动文件交换优先；本次改名、换图标的字段日志也按这套规则合并）。
2. **M4 通知 / 托盘 / 后台 / 自启**。
3. **M5 双端正式打包与发布**（Android 签名、图标、分 ABI 包；Windows 安装包）。
4. 继续按真机反馈补词典并验证云游戏归并；视需要在设置页显示当前已绑定包名/图标等诊断。
