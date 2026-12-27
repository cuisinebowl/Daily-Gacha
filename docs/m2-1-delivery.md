# M2-1 修订交付：游戏级「今天启动过」、日历、Android 识别补齐与截图识别、Windows 路径添加

> 交付时间：2026-12-27 上午（Asia/Shanghai）
> 范围：用户在真机试用 M2 后提出的修改（原话要点见 `docs/decisions-daily-gacha.md`「需求修订 M2-1」）
> 命名说明：本批是 M2 之后的**第一批用户修订**。用户随后明确：修订版本用「M2-1」「M2-2」这样的编号，不再用「M3」称呼，免得和原计划里的「M3 多设备同步」混淆；同步尚未开始。
> 对应基线：`docs/decisions-daily-gacha.md`（含「需求修订 M2-1」）
> 后续修订：同日 M2-2 按用户要求**移除了 Android 截图识别与图标裁剪**（相关代码、ML Kit 依赖与对应测试已删），并在 Windows 上补上选 `.exe` 的选择器、手动定位留档、自定义游戏名与图标。当前状态以 `docs/m2-2-delivery.md` 为准；本文件保留 M2-1 当时的交付记录，仅把 M3 称呼更正为 M2-1 并更新存档信息。
> 存档：见文末「存档与回滚」

## 1. 这一版解决什么

用户真机试用 M2 后提了这些点，这一版逐条落地：

| 用户的点 | 这一版的做法 |
| --- | --- |
| 「今天有启动」不该写在每个账号的「尚未确认」前面，要标在游戏附近，文本改成「今天启动过」 | 启动提示改成**游戏级**的「今天启动过」小标，挂在游戏名旁（左侧游戏列表、窄屏切换条、选中游戏卡头部）；同一款游戏不管几个账号只出现一处。账号状态只再说「尚未确认 / 今日已领完 / 已补记」 |
| 加日历：有年月日，能分别查看每天「今日二游」界面；红绿区分有遗漏与全部完成；补记完成也算全完成 | 新增「日历」页：自然月、可切换年月、回到今天；绿 = 计入的账号全部完成（亲手确认或补记），红 = 有遗漏，不涂色 = 未来 / 没有计入账号 / 无记录。点某天可看当天每款游戏区服账号的状态，并对**任意过去未完成日**「补记已领完」、「撤回补记」或撤回原确认；补记后当天变绿、撤回恢复红 |
| Android 游戏识别很不全，只认出原神；云游戏怎么办；可加截图识别游戏名和图标；添加游戏要能选本机已安装应用 | 词典 12 → 31 条；名称匹配容忍「云· / 云」前缀，云游戏和本地同款归到同一款；「添加游戏」新增「选择本机已安装的应用…」（**全部**有桌面入口的应用，不要求系统标为游戏，可搜索，带上图标并绑定包名）；新增「从截图识别游戏（名称 + 图标）」：端侧离线 OCR → 词典宽松匹配 → 可调方形裁剪框 → 只预填表单，仍由用户点「添加游戏」保存 |
| Windows 添加游戏要能指定文件路径并精准识别 | 「添加游戏」增加「用本机程序精准识别（可选）」：粘贴 `.exe` 或安装目录完整路径、浏览程序、浏览目录、点「识别这个路径」；认出后预填名称和图标并绑定启动记录；认不出可照常手动添加，只是不绑定 |

## 2. 用户能看到、点到什么

### 2.1 今日清单

- 游戏列表（宽屏左侧 / 窄屏切换条）里，今天启动过的游戏在**游戏名旁边**显示一个带播放符号的「今天启动过」小标；当前选中游戏的大卡标题旁也有一处。不会出现在任何账号的状态胶囊里。
- 账号状态胶囊仍只有「尚未确认」/「今日已领完」/「已补记」。点「每日奖励已领完」后状态变绿，但「今天启动过」仍留在游戏名旁——它只陈述启动过，不代表领过奖励。
- 窄屏顶栏与宽屏侧栏新增「日历」入口；窄屏顶栏图标调整后仍保留今日、日历、设置三个入口。

### 2.2 日历

- 标题「日历」，说明「按每款游戏自己的刷新时间划分每一天；绿色是全部完成，红色是有遗漏。」；右上角「回到今天」。
- 月份切换：「上一年」「上个月」「下个月」「下一年」四个按钮，标题「YYYY 年 M 月」。周一起始（一 二 三 四 五 六 日）。
- 格子：绿色圆 = 全部完成；红色圆 = 有遗漏；没有圆点（透明）= 未来、还没有计入账号或没有记录。今天有圈标出，选中的日子有描边。
- 图例「全部完成 / 有遗漏 / 未开始 / 无记录」；本月统计「本月：N 天全部完成 · M 天有遗漏」。
- 点某一天，下方出现当天面板：按游戏 → 区服 → 账号列出状态。
  - **今天**：每个未完成账号可点「每日奖励已领完」；已完成可点「撤回」。和今日清单一模一样（同一套操作），今日页会同步更新。
  - **过去**：未完成可点「补记已领完」；已是补记的可点「撤回补记」；历史上亲手确认过的可点「撤回确认」。今天页的「给昨天补记」照旧，日历则支持任意过去日期。
  - **未来**：格子淡化不可点；面板若停在该日期也不给按钮。
- 「计入账号」的规则：某款游戏某个游戏日，窗口结束前已经创建的账号才计入这一天。所以今天刚加的游戏或账号，不会把过去的日子染成红色；反过来，把账号删了它也不再计入。老数据没有创建时间的账号按计入处理。
- 涂色不是存下来的状态：每次从确认/补记操作日志现算。补记不会覆盖亲手确认；撤回补记（或撤回确认）后该天颜色会跟着变回红色。

### 2.3 Android「添加游戏」对话框

原有内容（游戏名、每日刷新时间、新增区服和账号）不变，多出：

- 按钮「从截图识别游戏（名称 + 图标）」，旁边说明「上传一张游戏截图：离线读出游戏名，并从截图里裁一个方形图标。云游戏、字典里没收录的游戏都能用。」；识别中按钮显示「正在识别截图…」：
  - 点开先弹出「从截图识别游戏」对话框，说明「选一张游戏截图（桌面图标、主界面或启动画面都可以）。识别全部在本机离线完成，截图不会上传。」；点「选择截图…」调系统图片选择器（ACTION_GET_CONTENT），选完复制到应用缓存再识别（按钮变为「正在读取并识别…」，之后可「换一张截图…」）。
  - 识别后对话框里：截图预览（上面盖一个可拖动/调整的方形裁剪框）、候选名称列表（「识别到的游戏（点一个改用它的名称和图标位置）」；命中的别名越长、位置越靠上越靠前；悬停提示截图里读到的文字）、可编辑的名称输入框、图标预览；「使用这个结果」把名称和裁剪出的 PNG 带回「添加游戏」表单并显示小图标预览。可以换图或取消放弃。
  - 截图里认不出字典游戏时会提示「截图里没有认出内置字典里的二游。可以在下面手动填写游戏名，图标仍会从上方的文字位置裁一个方形。」，仍可以裁剪图标并手动填写名称，再点「使用这个结果」。
  - 这条流程用 widget 测试验证了「截图 → 名称鸣潮 + 裁剪图标 → 表单 → 保存后显示图标」。
- 按钮「选择本机已安装的应用…」，说明「有些游戏在系统里不算「游戏」。这里列出全部已安装应用，按名字搜一下就能选它。」：打开「选择本机已安装的应用」对话框，列出全部有桌面入口的应用（除本应用），每行有图标、应用名、包名和「游戏 / 应用」小标，可搜索（搜索应用名称），并有勾选框「只看系统标记为游戏的」；系统标成游戏的排前面，底部提示「共 N 个应用…」。选中后回填名称（若应用名命中二游词典则用词典标准名）和图标，按钮显示「已选应用：xx（点此重选）」。保存时建立游戏并**绑定该应用包名**（`game_links.platform = android`, `kind = launcher`），所以之后它一启动就能被使用情况访问记录到（前提是开启跟踪并授权）。
- 保存时：如果表单里已经有候选程序或已选应用，走 `addGameWithAttachments`，名称以输入框为准，会更新链接与图标；若只有名称则照旧只手动加游戏。

### 2.4 Windows「添加游戏」对话框

- 新增区块「用本机程序精准识别（可选）」：
  - 路径输入框，标签「游戏程序或安装目录的完整路径」，提示「例如 E:\Games\某游戏\game.exe」；按钮「浏览程序…」「浏览目录…」「识别这个路径」（识别中显示「识别中…」）。
  - 说明「指定 .exe 或安装目录后，会读出游戏名和图标并绑定启动记录；认不出也可以照常手动添加。」
  - 成功：名称输入框被填成识别出的名称，路径下方给出提示（如已识别为「原神」或从程序信息读到名称），并显示识别出的图标；保存后绑定该 exe（启动记录用）并复制图标到本机。
  - 失败：提示「没能从这个路径认出游戏。可以照常手动填写名称添加；只是不会绑定启动记录。」，不影响手动添加。
- 对话框仍保留原有「游戏名称 / 每日刷新时间 / 新增区服和账号 / 添加游戏」；「发现本机游戏」里 M2 的「选择程序… / 选择目录…」也仍在。

### 2.5 设置页与发现对话框的文案

- 设置页关于对话框的版本行改为「当前版本 · M2 自动识别与启动记录（修订：日历、游戏级启动提示、截图识别、路径识别）」；三条「已经能用」更新为：日历（红绿、补记撤回）、识别（Windows 路径 / 手动选择 / 发现；Android 全部已安装应用 / 截图识别）、启动提示（挂在游戏名旁的「今天启动过」）。
- 启动跟踪卡片里的说明改说「今天启动过」；Windows 的发现方式说明补上「可在『添加游戏』粘贴路径或手动选择程序 / 目录」；Android 说明提到全部已安装应用与截图识别。
- 发现对话框里的提示文字同步改成「今天启动过」。

## 3. 数据模型与迁移

- **没有新表、没有改表结构、没有升 schema**：仍是 `user_version = 3`。M2 的 `games` / `servers` / `accounts` / `game_links` / `confirm_ops` / `makeup_ops` / `delete_ops` / `field_set_ops` / `launch_facts` / `settings` 原样使用。
- 日历颜色、每日汇总全部是**派生**数据：`accountCountsForDay` 用 `accounts.created_at` 判断是否计入；`viewFor(game, account, day)` 的 `done` 本来就是 `confirmedDone || fixedByMakeup`（M1 定下的合并历史）；`calendarSummaryFor(day)` 遍历未删除的游戏/区服/账号累加 `eligible`、`done`。
- 日历操作落到既有操作日志：过去日期的补记追加 `makeup_ops`（`makeup = 1`）；撤回补记追加 `makeup = 0`；撤回亲手确认追加 `confirm_ops.completed = 0`；今天仍是原来的确认 / 撤回。今日页的「给昨天补记」与日历的补记共用同一条日志。
- 新增的 LocalStore 方法只有两个小查询：`setGameIconIfEmpty(gameId, iconRef)`（游戏还没有图标时才写 `game.icon_ref` 字段操作，避免覆盖已有图标）、`accountCreatedAt`；日期计算用的账号创建时间由 `AppController.accountBirthTimes()` 一次查出。
- 截图图标只存本机文件（`icons/games/<hash>.png`），通过 `game.icon_ref` 字段操作引用；不新增表。

## 4. 平台实现

### 4.1 共享（Dart）

- `lib/core/game_dictionary.dart`：31 条词典（id、标准名、别名、exe 名）。严格名称匹配 `matchDictionaryByName`（精确或带 Game/Launcher 等温和后缀）保持不误伤「某游戏助手」这类工具名；并容忍开头的「云· / 云」前缀。`matchDictionaryInLooseText` 供截图用（包含匹配，英文按完整单词、过短不参与，返回最长别名命中）。
- `lib/discovery/screenshot_match.dart`：OCR 文字行 → 候选（同一款多处命中只留最具体的一处：别名更长优先，其次位置更靠上）；`defaultIconCropForLine` 在命中文字上方取与行同宽的方形框并夹到图片范围内；`clampCropToImage` 等纯函数。
- `lib/data/icon_crop.dart`：`imageSizeOf` 解码读宽高；`cropImageRectToPng` 用 `Canvas.drawImageRect` 从原图裁出方形 PNG 字节（不依赖第三方图像库）。
- `lib/ui/game_bits.dart`：`GameAvatar`（游戏图标或占位）、`LaunchHint`（amber 小胶囊：play 图标 + 「今天启动过」）。
- `lib/ui/calendar_page.dart`（新增）：月历 + 当天面板 + 补记/撤回操作。
- `lib/ui/installed_apps_dialog.dart`、`lib/ui/screenshot_dialog.dart`（新增）：已安装应用选择对话框、截图识别对话框。
- `lib/app_controller.dart`：`calendarSummaryFor`、`accountCountsForDay`、`accountBirthTimes`、`markDoneOn`、`undoDoneOn`、`adoptInstalledApp`、`addGameWithAttachments`、`pickScreenshot`、`recognizeScreenshot`、`listInstalledApps`；`statusLabel` 只表达确认状态。`lib/ui/home_page.dart`：日历入口与页面切换、`_GameSetupDialog` 的路径识别 / 应用选择 / 截图入口、启动提示挂载。`lib/ui/settings_page.dart`、`lib/ui/discovery_dialog.dart`：文案与入口。

### 4.2 Android

- `android/app/src/main/kotlin/com/dailygacha/daily_gacha/MainActivity.kt`：
  - `scanInstalledApps` / `listInstalledApps`：PackageManager 查询 `ACTION_MAIN + CATEGORY_LAUNCHER` 的应用（除本应用），返回包名、显示名、是否系统标为游戏（API 26+ `ApplicationInfo.category == CATEGORY_GAME`；旧系统用 `FLAG_IS_GAME`）、96px PNG 图标字节的 Base64。新入口 `listInstalledApps` 不筛游戏；发现用的 `scanInstalledApps` 仍全量返回给 Dart 过滤。
  - `pickImage`：`Intent.ACTION_GET_CONTENT image/*` + `Intent.createChooser`，用 `startActivityForResult` + `onActivityResult` 取 Uri，把流复制到 `cacheDir/ocr_shot_<millis>.<ext>`，返回文件路径。
  - `recognizeText`：`BitmapFactory.decodeFile` → ML Kit `ChineseTextRecognizerOptions` + `TextRecognition.getClient(...).process(InputImage.fromBitmap(..., 0))`；返回图片宽高和每行文字 `text / left / top / right / bottom`。失败 `result.error("OCR_FAILED", ...)`。首次会从 APK 里的内置模型加载，不下载、不上传。
  - `usageEvents(sinceMillis, untilMillis, packages)`：`UsageStatsManager.queryEvents`，`ACTIVITY_RESUMED`（API 29+）或 `MOVE_TO_FOREGROUND`（旧版）；相邻同包合并；**先更新上一个包名，再跳过本应用**，再按可选包名白名单过滤，因此「游戏 → 本应用 → 同一游戏」会得到两条启动事实。
  - `hasUsageAccess`（AppOps `OPSTR_GET_USAGE_STATS`）、`openUsageAccessSettings`（`ACTION_USAGE_ACCESS_SETTINGS`，失败回退 `ACTION_SETTINGS`）。
- `android/app/build.gradle.kts`：新增 `implementation("com.google.mlkit:text-recognition-chinese:16.0.1")`。
- `lib/platform/android_services.dart`：`usageLaunches` 可传 `packages` 白名单；新增 `listInstalledApps`（把 `iconPngBase64` 转成 `b64:` 数据 URI 字符串）、`pickImage`（返回缓存路径）、`recognizeText`（异常转成可读 `StateError`；通道缺失返回 null）。

### 4.3 Windows

- 没有新增插件依赖。`windows_services.dart` 只多了三个空实现（应用列表 / 选图 / OCR 是 Android 能力）和 `usageLaunches` 的可选 `packages` 参数以匹配接口。
- 路径识别直接复用 M2 的 `WindowsPlatformServices.inspectManualPath`（PowerShell 读版本/图标信息 + 词典 + exe 解析），在 `_GameSetupDialog` 里调用 `AppController.inspectManualPath`，返回的 `DiscoveryCandidate` 传给 `addGameWithAttachments`：新建游戏并 `linkGame`（已存在同名游戏则复用、重新绑定 exe），M2 的启动采集器即可匹配该 exe 路径。
- 图标复制沿用 M2 的 `_storeIcon`（只接受本地文件或 `b64:`），并支持把裁剪后的 PNG 字节写进游戏图标文件。

## 5. 验证记录

环境：Windows 10，Flutter 3.50.x（`E:\engineering\.tools\flutter`），Dart 侧离线 `--no-pub`。验证只做影响结论的检查。

| 检查 | 结果 |
| --- | --- |
| `flutter analyze --no-pub` | `No issues found!`（7.8s） |
| `flutter test --no-pub` | **50 个测试全过**：core_test 19、widget_test 5、m2_data_test 13、m2_widget_test 3、m2_windows_live_test 1、m3_test 9（M2-2 后该文件更名 `m2_1_test.dart`，删去 4 个截图/裁剪测试后剩 5 个；另新增 `m2_2_test.dart` 4 个，全库仍是 50 个） |
| `flutter build windows --release --no-pub` | 成功（44.0s）；`data/app.so` 6,128,600 字节，SHA-256 `5C53B7B25F9923B28E19EA8B6AA848137DE18B4FCF8CEC8A2DA8390D4B1DB43B`；`daily_gacha.exe` 90,624 字节，SHA-256 `AC3183A25132895DAFDDE3E2E513E751A1DB5E323DB599A6F162E939BE436561`（exe 壳未变，Dart 代码在 app.so 里） |
| `flutter build apk --release --no-pub` | 第一次 Kotlin 编译失败：`registerForActivityResult` 在 FlutterActivity 上不可用；改用 `startActivityForResult` + `onActivityResult` 后成功（约 64.3s） |
| APK 产物 | `app-release.apk` 87,229,799 字节（约 83.2 MiB），SHA-256 `098E74B418BA2FE286A6B265D019A0ED2F665613CC0E02960C82D7FB06D09B46`；含 `lib/arm64-v8a`、`armeabi-v7a`、`x86_64` 的 `libapp.so`；含 `libmlkit_google_ocr_pipeline.so` 及 `assets/…` 下 `Hani_ctc_cpu.binarypb`、`tflite_langid.tflite`、中文/拉丁 OCR 的 taser 配置等模型（共 321 个 zip 条目） |
| 大字符串核对 | release 的 `app.so` 与 APK 的 `libapp.so` 中检到「今天启动过」「从截图识别游戏」「选择本机已安装的应用」「识别这个路径」等本批文案（UTF-16LE）；Windows `app.so` 缺 Android 专属的「去系统页面授权」（预期） |
| 真实 Release 冒烟 | 把真实数据目录复制到临时 `APPDATA`（不碰真库）后启动新 exe：进程存活 9 秒、窗口标题 `daily_gacha`、`user_version = 3`、`integrity_check = ok`、表含 `game_links`、`schema_version = 3`；关窗后退出码 0，WAL 归零，原有各表行数与启动前相同（本批没有新增迁移，冒烟确认未改旧数据） |
| 未做 | **没有在 Android 真机或模拟器上安装运行**；使用情况访问授权流程、全部应用列表、图片选择、ML Kit 实际识别效果和裁剪准确度、云游戏截图识别、新 APK 在手机上的启动都未真机验证。Windows 新界面没有人工截图目检（CUA 仍拿不到访问授权），由 widget 测试覆盖 |

### 5.1 m2_1_test.dart 覆盖了什么（M2-1 时 9 个；M2-2 后 5 个）

- 纯逻辑：
  - 「云游戏桌面名归到同一款游戏；严格名称匹配不误伤工具名」——云·蓝色星原 / 云鸣潮 等名称归并，工具类名称不被当成游戏。
  - 「截图 OCR 宽松匹配：一行里夹着游戏名也能认出，英文按完整单词匹配」。
  - 「OCR 文字行 → 同款只留最具体的一行；默认裁剪框在文字上方、不越界」。
  - 「按游戏日汇总；过去可补记并撤回；未来不可操作；新账号不追溯已结束的日子」——`calendarSummaryFor`、`markDoneOn`、`undoDoneOn`，并核对原确认/补记记录保留。
- widget（使用假平台实现，离线、不依赖真机）：
  - 「日历页：按月查看、绿=全部完成、红=有遗漏；点某天补记后变绿，撤回恢复」。
  - 「Android 添加游戏：从全部已安装应用里选（系统没标成游戏的也能选）并带上图标」。
  - 「Android 添加游戏：从截图离线识别 → 名称鸣潮和裁剪图标带入表单 → 保存后显示图标」。
  - 「Windows 添加游戏：输入程序路径 → 精准识别名称和图标 → 保存并绑定启动记录」。
  - 「图标裁剪：真实 PNG 解码尺寸并裁出方形 PNG」。
- `m2_widget_test.dart` 随之调整：启动提示断言改为「今天启动过」出现在游戏名旁且不按账号重复、「今天有启动 · 尚未确认」不再出现，确认领完后启动提示仍在；假平台实现新增了 `listInstalledApps / pickImage / recognizeText` 和 `usageLaunches` 的包名过滤。

M2-2 按用户要求移除截图识别后，`m2_1_test.dart` 保留 5 个测试：云游戏名称归并、日历逻辑、日历页、Android 全部应用选择、Windows 路径识别与绑定；与 OCR 宽松匹配、OCR 文字行、截图识别流程、图标裁剪有关的 4 个测试已删，`m2_widget_test.dart` 的假平台也去掉了 `recognizeText`/`pickImage`。

## 6. 边界与已知限制

- **原 M3 多设备同步、M4 通知/托盘/开机自启、M5 正式发布都还没做**；本批是在 M2 上按真机反馈加的修订。
- **Android 完全没有真机验证**：当前环境没有可用 Android 真机或模拟器。Kotlin 能编译进 release APK、APK 内含所需原生库与模型只是构建层证据；OCR 在真实截图上的识别率、默认裁剪框是否对准图标、图片选择器与 cache 路径、AppOps 授权页的厂商差异，都要等你装上手机后才能确认。你发来的手机桌面截图显示「原神、云·蓝色星原：旅谣、挺进地牢、云·鸣潮、白银之城、泰拉瑞亚、明日方舟、游戏助手、金铲铲之战」等应用——这一版词典已覆盖其中带二游性质的名字，并支持「云·」前缀；但手机上的实际列表以真机为准。
- 截图识别只做**文字行**级别的识别，不识别纯图标、不联网、不调用大模型；未命中词典时默认裁剪框只能靠文字位置猜（文字上方与文字同宽的方块），需要手动微调或手动填名。图标裁剪框的默认位置是经验规则，不保证每次都对。
- 「今天启动过」依赖用户自己打开设置里的跟踪开关：Windows 只在应用打开时约每 5 秒看一次进程；Android 还需系统「使用情况访问」授权，只在应用前台运行或回到前台时补采；应用完全退出或系统杀后台期间的启动不会记。它永远是游戏级提示，不代表任何账号玩过或领过。
- 日历颜色按**当前**的游戏、区服、账号和日志现算；删掉的账号/游戏不计入，因此历史某天的颜色可能因之后的删除而变化。新账号只从创建当天起计入。日历里的补记目前只为「已领完」设计（没有「玩了没领完」的补记）。
- Windows 路径识别复用 M2 的词典 / 目录名 / 程序描述识别；词典没有收录且程序描述无明显名称时，只会按文件名/目录名给一个待改的名称，认不出就照常手动添加，不绑定启动记录。Windows 上截图识别与全部应用选择是 Android 专属。
- APK 是包含三种 ABI 的通用 release 包（M2-1 时约 83 MiB，主要来自 ML Kit 中文模型；M2-2 移除 ML Kit 后为 52.5 MiB 左右的同 ABI 通用包，见 `docs/m2-2-delivery.md`），不是分 ABI 的精简包；Android 上只做了 release 构建，没有在手机上安装过这个新包。
- **M2-2 已删除截图识别**（`screenshot_dialog.dart`、`screenshot_match.dart`、`icon_crop.dart`、ML Kit 依赖、OCR/选图/裁剪相关原生方法与测试），本文件 1–4 节中关于截图识别与图标裁剪的描述只是 M2-1 当时交付内容的记录；「全部应用选择」保留。

## 7. 存档与回滚

- 实现提交：`bd19cb4`（`feat(app): M2-1 修订 — 游戏级启动提示、日历、Android 识别补齐与截图识别、Windows 路径添加`，2026-12-27；原提交信息里的 M3 称呼已更正，代码树与更名前一致）；标签 `v1.3-m2-1-calendar`。
- 上一个可回退版本：标签 `v1.2-m2-discovery`（实现提交 `e28f664`）。
- DSH 手动快照：`20261227-102416-6534`（标签 `daily-gacha`、`v1.3-m2-1-calendar`，2026-12-27 10:24 创建；原标签里的 M3 称呼已更正为 M2-1）。
- 回滚建议：`git checkout v1.2-m2-discovery` 重新构建即可；本批**没有改数据库 schema**，回到 v1.2 仍能打开同一个库（新记到过去日期的补记在旧版里不会显示，但数据仍在）。真正的原生恢复以 DSH 快照为准。
- 真实数据在 `%APPDATA%\DailyGacha\`；本次冒烟用的是临时副本，没有动真库。
- 安装包（M2-1 时）：桌面 `DailyGacha-M2-1-release.apk`（87,229,799 字节，SHA-256 `098E74B418BA2FE286A6B265D019A0ED2F665613CC0E02960C82D7FB06D09B46`，已由用户从 M3 改名为 M2-1 旧包；与 M2-1 构建时的 `app/build/app/outputs/flutter-apk/app-release.apk` 相同，该路径现在是 M2-2 的构建产物）；Windows 可执行文件在 `app/build/windows/x64/runner/Release/`。当前最新 Android 包见 `docs/m2-2-delivery.md`。

## 8. 下一里程碑

1. 原计划的 **M3 多设备同步**（设计已在 `docs/decisions-daily-gacha.md` 方案 A 里：变更集 + 字段级 LWW + 确认/补记 OR-Set + 删除墓碑 + 手动文件交换优先）。新的「任意过去日期补记」同样按追加式操作日志走，不另设可覆盖状态。
2. **M4 通知 / 托盘 / 后台 / 自启**（Windows 托盘与开机自启、Android 通知与后台采集约束）。
3. **M5 双端正式打包与发布**（Android 签名、图标、分 ABI 包；Windows 安装包）。
4. 继续按真机反馈补词典并验证云游戏归并；视需要在设置页显示当前已绑定包名/图标等诊断。
