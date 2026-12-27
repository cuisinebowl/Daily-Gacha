# M5 交付：双端正式打包与发布（2.0.0）

> 交付时间：2026-12-27 下午（Asia/Shanghai）
> 范围：第一版里程碑里的最后一项「M5 双端正式打包与发布」——品牌图标、版本号、Android 发布签名与分架构/通用 APK、Windows 安装程序与绿色压缩包、发布说明与校验清单。
> 对应基线：`docs/decisions-daily-gacha.md`（本次追加「## 实现记录 M5」）
> 存档：见文末「9 存档与回滚」。

## 1. 这一版解决什么

用户原话（m06343）：

> M4验收完毕，开始实现M5。注意非必要不要改动已有的功能

M5 不再加业务功能，只把 M1–M4 已经验收过的能力变成可以正常分发、安装的正式版本：

- **品牌图标**：此前两端一直用 Flutter 默认图标，「关于」弹窗和文档里也还没有版本号。M5 用一套和 App 内品牌一致的图标（墨绿圆角底 + 奶油色铃铛 + 琥珀色勾徽章）替换 Windows exe / 安装程序 / Android 桌面图标，Android 额外带自适应图标。
- **正式版本号 2.0.0**：`pubspec.yaml` 从 `1.0.0+1` 升到 `2.0.0+2`；Windows 文件版本信息与 Android `versionName` / `versionCode` 同步；窗口标题从 `daily_gacha` 改为「每日二游」。
- **Android 发布签名**：此前 release APK 实际用的是调试签名。M5 生成了一把专属发布密钥（自管、自签名，不依赖商店），release 构建读取本机 `app/android/key.properties` 用发布密钥签名；没有该文件的全新检出仍回退到调试签名，`flutter run --release` 不受影响。
- **Android 分架构 + 通用 APK**：`flutter build apk --split-per-abi` 生成 arm64-v8a / armeabi-v7a / x86_64 三个小包，再加一个 universal 通用包。
- **Windows 安装程序与绿色包**：新增 Inno Setup 脚本，生成中文向导的 `DailyGacha-2.0.0-win-x64-setup.exe`；同时提供 `DailyGacha-2.0.0-win-x64-portable.zip` 与解压后的绿色目录。
- **没加的东西 / 没动的部分**：不改数据库（仍 v4）、不改 M3 同步协议与端口、不改 M4 提醒/托盘/自启、不改 M2-x 的确认/日历/发现/添加/启动提示/自定义名称图标；不引第三方 Flutter 插件；不做应用商店上架、自动更新、Windows 代码签名（Authenticode）、iOS / macOS / Linux。

## 2. 交付物（`E:\engineering\dist\`，共 162.7 MB）

| 文件 | 大小（字节） | SHA-256 |
|---|---:|---|
| `DailyGacha-2.0.0-win-x64-setup.exe` | 11,488,175 | `32d42c3090ca2be72967613788cdb0810d61a1dc15310948e7a62fb7c55ccc8d` |
| `DailyGacha-2.0.0-win-x64-portable.zip` | 13,131,472 | `73e38809c45700b22ea1189701e9d46261e6ac61931de5ad6b3f47fb63d23615` |
| `apk\DailyGacha-2.0.0-android-universal.apk` | 56,999,725 | `9b95a70d1f89ad4013fb649ec3e34bffcd8ffbf2e73bd9b2aa335aee924fc208` |
| `apk\DailyGacha-2.0.0-android-arm64-v8a.apk` | 19,653,934 | `a0a5a2bc3d136e2ca890936797fa9dddd9fb571c42008655aad42801d2ec6b9b` |
| `apk\DailyGacha-2.0.0-android-armeabi-v7a.apk` | 17,365,672 | `7b1424e99844e7e4ebd52c8c02703546828dfde31e43d088c44c96dcd05cf595` |
| `apk\DailyGacha-2.0.0-android-x86_64.apk` | 20,954,493 | `a2f87037edb160d49efa0bfb0929028bb02e21b5adeed5144304b17f172e73af` |

另附：

- `dist\DailyGacha-2.0.0-win-x64\`：绿色目录（13 个文件）。`daily_gacha.exe` 125,952 字节，SHA-256 `85b8ee2a35c1429dd2a0a60e02cb6636bf62e634524f4374af635d6688e349c4`；`data\app.so` 6,734,808 字节，SHA-256 `51a5e15a2a9368426ee0ae8f9b93fab8d69c7d9d4c3eab908bef4e215c644da4`。
- `dist\SHA256SUMS.txt`：上表 6 个分发文件的 `sha256sum` 兼容清单（小写哈希，相对 `dist` 的路径）。
- `dist\RELEASE-NOTES.md`：面向安装者的发布说明（本版看点、选哪个包、安装/升级注意事项、校验值、边界）。
- 上述 6 个分发文件在桌面 `C:\Users\ASUS\Desktop\` 各放了一份同名副本（哈希已逐个核对一致）；旧版本 APK `DailyGacha-M2-4-release.apk`、`DailyGacha-M3-release.apk`、`DailyGacha-M3-1-release.apk`、`DailyGacha-M4-release.apk` 原样保留。

## 3. 用户能看到、点到什么

### 3.1 品牌图标（Windows / Android 统一）

- 新母版 `docs/assets/app_icon_1024.png`（37,177 字节，1024×1024）：墨绿 `#24644D` 大圆角方块 + 奶油色铃铛（Material Icons `notifications_rounded`）+ 右下琥珀色圆徽章里的深绿勾。和 App 侧栏 logo 同一套视觉。
- Windows：`app_icon.ico` 重新生成（16 / 24 / 32 / 48 / 64 / 128 / 256 共 7 个尺寸，28,283 字节），同时用于 exe 图标、托盘图标（Flutter runner 沿用同一 ico）与安装程序图标；从构建出的 exe 用 `ExtractAssociatedIcon` 抽出 32×32 图标目检为铃铛品牌图标（`.tools\m5_exe_icon_extracted.png`）。
- Android：5 个密度的传统 `ic_launcher.png` 全部换成新图（48–192 px）；新增 5 个密度的 `ic_launcher_foreground.png`（108–432 px，透明前景，按 66dp 安全圆缩放，最远不透明半径 305/1024 的母版坐标）、`mipmap-anydpi-v26/ic_launcher.xml` 自适应图标引用与 `values/colors.xml` 背景色 `#24644D`。
- 用圆形遮罩合成自适应预览（`.tools\m5_adaptive_preview.png`）目检：圆内铃铛与勾完整，没有被圆形/圆角裁切。

### 3.2 Windows

- **安装程序**（`installer\windows\daily_gacha.iss`，Inno Setup 6.7.4 编译）：简体中文向导；`PrivilegesRequired=lowest`，按当前用户安装（不需要管理员）；默认目录 `{autopf}\Daily Gacha`（允许改）；开始菜单「每日二游」，可选任务「创建桌面快捷方式(&D)」（默认不勾）；`ArchitecturesAllowed=x64compatible`、`MinVersion=10.0.17763`（Windows 10 1809 / Server 2019 及以上 x64）；`SetupIconFile` 为新的品牌 ico；`UninstallDisplayIcon` 指向 `{app}\daily_gacha.exe`；`CloseApplications=yes`、`RestartApplications=no`；安装后可选立即启动；带卸载程序 `unins000.exe`。
- **绿色包**：解压 `DailyGacha-2.0.0-win-x64-portable.zip` 得 `DailyGacha-2.0.0-win-x64\` 目录，双击 `daily_gacha.exe` 即用。
- **窗口标题**：主窗口标题改为「每日二游」；`main.cpp` 用 `L"\u6BCF\u65E5\u4E8C\u6E38"` 转义，保持源码纯 ASCII。单实例互斥量仍是 `Local\DailyGacha.SingleInstance.v1`；检测到已有实例时，`FindWindowW` 先按新标题找，找不到再回退旧标题 `daily_gacha`（这样旧版 M2–M4 还在托盘里时，启动新版能唤回旧窗口然后自己退出）。
- **版本信息**：exe 的 ProductName / FileDescription / CompanyName 改为 `Daily Gacha`，LegalCopyright `Copyright (C) 2026 Daily Gacha`；`FileVersion` / `ProductVersion` 为 `2.0.0+2`（Flutter 写入的版本串）。安装程序自身的版本资源：FileVersion / ProductVersion `2.0.0`，ProductName「每日二游」，FileDescription「每日二游 安装程序」，CompanyName `Daily Gacha`。
- **数据位置不变**：安装版和绿色版都读写 `%APPDATA%\DailyGacha`；卸载只删程序文件，不删用户记录。安装版的快捷方式/卸载入口在开始菜单与「设置 → 应用」。

### 3.3 Android

- 包名仍 `com.dailygacha.daily_gacha`；应用名「每日二游」；`versionName = 2.0.0`；`versionCode`：universal **2**、arm64-v8a **2002**、armeabi-v7a **1002**、x86_64 **4002**（Flutter `--split-per-abi` 的 `versionCode*1000+abi` 规则）。
- 四个包都已用发布密钥签名（APK Signature Scheme v2），`targetSdk 36` / `compileSdk 36`，`native-code` 分别为单 ABI / universal 三 ABI；自适应图标使 `application-icon-*` 指向 `res/BW.xml`。
- 新 APK 桌面图标为品牌图标（自适应：墨绿底 + 铃铛勾）。`android:label` 仍为「每日二游」。

### 3.4 「关于」弹窗

- `settings_page.dart` 的 `AboutDialog`：版本行改为「当前版本 · M5 正式版 2.0.0（…品牌图标、Android 发布签名与分架构/通用包、Windows 安装程序与绿色压缩包…M4/M3/M2-x 保持不变）」；新增一条 `Icons.verified_outlined` 的说明：Windows 安装程序按当前用户安装、不删 `%APPDATA%\DailyGacha`、绿色包解压即用、Android 发布密钥签名与侧载。其余条目原样（M3 的「在主导航的『设备同步』页开启」等仍然准确）。

## 4. 数据与兼容性

- **数据库零改动**：`user_version` 仍 4、`schema_version` 仍 4；表结构、读模型、同步表、`settings` 键全部照旧。M1–M4 的库升级到 M5 后直接可用，无需迁移。
- **M3 同步协议、端口（TCP 47821、UDP 47820）、配对与合并规则未改**。
- **M4 的提醒 / 托盘 / 单例 / 开机自启未改**：互斥量名字、`--tray`、`setCloseToTray` 逻辑原样。窗口标题变了，但旧标题只作为单实例查找的回退。
- **升级兼容**：
  - Windows：M4 用户直接装 M5 或换绿色目录即可，读同一份 `%APPDATA%\DailyGacha`。**旧进程还开着时**它占着单实例互斥量，启动 M5 只会唤回旧窗口——先退出旧版（托盘右键「退出每日二游」）再用新版。
  - Android：M5 所有包用同一把发布密钥签名，M5 内互相升级（同 key）可保留数据；但 **M2–M4 旧 APK 是调试签名，与 M5 发布签名不同，系统不允许覆盖安装**——需先卸载旧版（会清掉手机本地数据）再装 M5。
  - versionCode：universal 2 低于各拆分包的 1002/2002/4002——先装 universal 再换 arm64 是升级，可以；先装拆分版再换 universal 属降级，系统可能拒绝。建议一开始就选定一种包。
- **密钥**：`E:\engineering\.tools\keys\daily-gacha-release.jks`（PKCS12、RSA 4096、alias `daily-gacha`、有效期 10000 天），密码随机 48 位 hex，只存在 `.tools\keys\key.properties` 与工作副本 `app\android\key.properties`（两者都被 git 忽略，未进仓库、未进安装包）。证书 SHA-256 指纹：`E7:FD:56:39:BE:98:7F:CB:EA:39:07:8D:D6:7B:1A:E8:4E:77:FE:5D:4B:CF:A3:4E:F9:DA:75:B2:55:D1:05:A1`。**私钥与密码请自行备份；丢失后无法给已安装的 App 升级。**

## 5. 实现位置

| 位置 | 改动 |
|---|---|
| `tools/make_brand_icons.py`（新，174 行） | Pillow 脚本：用 Flutter SDK 自带的 Material Icons 字体（`.tools\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf`，可用 `--font` 覆盖）画铃铛 + 勾徽章，输出母版、Android 传统/自适应前景各 5 个密度与 XML、Windows 多尺寸 ico。确定性重跑。 |
| `docs/assets/app_icon_1024.png`（新） | 1024 母版（37,177 字节）。 |
| `app/pubspec.yaml` | `version: 1.0.0+1` → `2.0.0+2`。 |
| `app/lib/ui/settings_page.dart` | 「关于」版本行改 M5，新增一条 M5 打包说明，其余不动。 |
| `app/windows/runner/main.cpp` | 新增 `constexpr wchar_t kAppTitle[] = L"\u6BCF\u65E5\u4E8C\u6E38"`；窗口 Create 用 `kAppTitle`；单实例唤醒找不到新标题时回退旧标题 `daily_gacha`。互斥量名不变。 |
| `app/windows/runner/Runner.rc` | ProductName / FileDescription / CompanyName / LegalCopyright 由 `com.dailygacha` 改为 `Daily Gacha`。 |
| `app/windows/runner/resources/app_icon.ico` | 换新（28,283 字节，7 个尺寸）。 |
| `app/android/app/build.gradle.kts` | 读 `rootProject.file("key.properties")`：存在则创建 `signingConfigs.release` 并用于 release；否则回退 debug 签名。未把任何密码写进构建脚本。 |
| `app/android/app/src/main/res/mipmap-*/ic_launcher.png`（5 个） | 换新品牌图标（48/72/96/144/192）。 |
| `app/android/app/src/main/res/mipmap-*/ic_launcher_foreground.png`（5 个，新） | 自适应前景（108/162/216/324/432）。 |
| `app/android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`（新） | `<adaptive-icon>` 引用 `@color/ic_launcher_background` 与 `@mipmap/ic_launcher_foreground`。 |
| `app/android/app/src/main/res/values/colors.xml`（新） | `ic_launcher_background = #24644D`。 |
| `installer/windows/daily_gacha.iss`（新，UTF-8 BOM） | Inno Setup 脚本：AppId `{BEFBDE45-3736-43F6-BE1A-BABDBF0A5961}`、AppVersion 2.0.0、VersionInfoVersion `2.0.0.2`、lowest 权限、中文语言、可选桌面图标任务、卸载显示图标、输出到 `..\..\dist`。编译前的绿色目录由 `BuildDir` 宏传入。 |
| `.gitignore` | 新增 `dist/`（约 163 MB 的二进制分发物不入 git，留在本地磁盘）。 |
| `dist/`（未入库） | 安装程序、绿色目录与 zip、4 个 APK、`SHA256SUMS.txt`、`RELEASE-NOTES.md`。 |
| 未改 | `app/lib/**` 业务逻辑、`app/test/**` 全部测试（80 个原样通过）、Android 清单、Windows 托盘/提醒 runner 代码、数据库层。 |

## 6. 验证记录（2026-12-27 下午）

### 6.1 静态检查与测试

- `flutter analyze --no-pub` → `No issues found! (ran in 3.0s)`。
- `flutter test --no-pub` → `00:12 +80: All tests passed!`（全部既有 80 个测试未改动原样通过）。

### 6.2 构建

环境：`PUB_CACHE=E:\engineering\.tools\pub-cache`、`JAVA_HOME=E:\engineering\.tools\jdk\jdk-17.0.21.1+2`、`ANDROID_HOME=ANDROID_SDK_ROOT=E:\engineering\.tools\android-sdk`。

- **Windows 直构受阻**：在原 `app` 目录 `flutter build windows --release --no-pub` 链接失败——`LINK : fatal error LNK1104: 无法打开文件“E:\engineering\app\build\windows\x64\runner\Release\daily_gacha.exe”`。原因是用户当时还开着旧 M4 进程（pid 27760，路径 `app\build\windows\x64\runner\Release\daily_gacha.exe`，窗口 title `daily_gacha`）占着旧输出文件。**没有结束用户进程**：用 robocopy 把 `app`（不含 build）复制到 `.tools\m5_src\app`，清掉副本的 `.dart_tool\flutter_build` 与 `windows\flutter\ephemeral`，在副本里 `flutter build windows --release --no-pub` → exit 0，42.9 s（日志 `.tools\m5_build_win.txt`；墙钟 44.3 s）。**M5 Windows 构建产物在 `.tools\m5_src\app\build\windows\x64\runner\Release`**；原 `app\build\...\Release` 仍是 M4 旧文件，未覆盖。副本包含全部当前源码与图标改动；副本构建完成后 `dist` 绿色目录即从该 Release 复制。
- **Android 分架构**：`flutter build apk --release --no-pub --split-per-abi` → exit 0，49.1 s（日志 `.tools\m5_build_apk_split.txt`），三个 APK 如上表。
- **Android 通用**：`flutter build apk --release --no-pub` → exit 0，12.4 s（日志 `.tools\m5_build_apk_universal.txt`），`app-release.apk` 56,999,725 字节（覆盖了 M4 的旧 app-release.apk）。输出目录 `app\build\app\outputs\flutter-apk\`。
- **安装程序**：`E:\engineering\.tools\innosetup\ISCC.exe "/DBuildDir=E:\engineering\dist\DailyGacha-2.0.0-win-x64" installer\windows\daily_gacha.iss` → exit 0（日志 `.tools\m5_iscc.txt`），产物 `dist\DailyGacha-2.0.0-win-x64-setup.exe` 11,488,175 字节。Inno Setup 6.7.4 从官方 GitHub release 下载并静默安装到 `.tools\innosetup`；简体中文语言文件取自官方 issrc 仓库。

### 6.3 产物核对

- **APK 签名**（`apksigner verify --verbose --print-certs`，build-tools 36.0.0）：4 个包均 `Verifies`，`v2 scheme: true`，签名者证书 SHA-256 同上；`zipalign -c -P 16 4` 四个包均 exit 0。
- **aapt2 badging**：`package: name='com.dailygacha.daily_gacha' versionCode='<见上>' versionName='2.0.0'`；`sdkVersion:'24'`、`targetSdkVersion:'36'`、`compileSdkVersion='36'`；`application-label:'每日二游'`；`application-icon-*` 指向 `res/BW.xml`；`native-code` 分别为单 ABI / universal `arm64-v8a, armeabi-v7a, x86_64`。四个包的版本号/签名/对齐均已单独检查。
- **Windows 文件**：`daily_gacha.exe` 125,952 字节，SHA-256 `85b8ee2a…49c4`；`data\app.so` 6,734,808 字节，SHA-256 `51a5e15a…4da4`；`flutter_windows.dll` 21,333,504；`sqlite3.dll` 1,746,432；共 13 个文件。VersionInfo：FileVersion/ProductVersion `2.0.0+2`、ProductName/FileDescription/CompanyName `Daily Gacha`。exe 含 UTF-16LE「每日二游」窗口标题字符串。
- **安装程序**：VersionInfo 如 3.2；静默安装见 6.4。
- **图标目检**（read_image）：新母版、圆形自适应预览、从 exe 抽出的 32×32 图标；旧默认蓝色 Flutter logo 已被替换。

### 6.4 安装 / 卸载实测（临时目录，不动真实安装位置）

- 安装：`dist\DailyGacha-2.0.0-win-x64-setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CURRENTUSER /DIR="E:\engineering\.tools\m5_install_test" /LOG="E:\engineering\.tools\m5_install_log.txt"` → exit 0；日志末尾 `Installation process succeeded.`、`Need to restart Windows? No`。
- 安装后 `.tools\m5_install_test` 内 15 个文件、33.73 MB；安装出的 `daily_gacha.exe` SHA-256 与 `dist` 绿色目录一致（`85b8ee2a…49c4`），`data\app.so` 一致（`51a5e15a…4da4`）。
- 开始菜单快捷方式 `C:\Users\ASUS\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\每日二游.lnk` 已创建，TargetPath 指向 `.tools\m5_install_test\daily_gacha.exe`。
- 卸载注册表项（HKCU `Software\Microsoft\Windows\CurrentVersion\Uninstall\{BEFBDE45-3736-43F6-BE1A-BABDBF0A5961}_is1`）存在：DisplayName 每日二游、DisplayVersion 2.0.0、Publisher Daily Gacha、InstallLocation `.tools\m5_install_test\`、UninstallString 指向 `unins000.exe`。
- 卸载：`unins000.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART` → exit 0。卸载后安装目录不存在、开始菜单快捷方式不存在、卸载注册表项 0 个。
- **真实库未受影响**：真实 `%APPDATA%\DailyGacha\daily_gacha.db` 当时被运行中的旧进程锁着（直接取哈希报共享冲突 E485），改用 SQLite `file:…?mode=ro` 只读 URI + 在线备份到 `.tools\m5_realdb_before.db` / `m5_realdb_after.db`（各 159,744 字节）。安装/卸载前后快照 SHA-256 均为 `8af8bc26c05b8abc670d91c37adf7204dd4aa054593b22774308dbd9a6341fdc`。未新增真实库备份、未写真实注册表开机项。

### 6.5 绿色包核对

`Expand-Archive` 解压 `dist\DailyGacha-2.0.0-win-x64-portable.zip` 到 `.tools\m5_portable_test` → 得到 `DailyGacha-2.0.0-win-x64\`，13 个文件逐个 SHA-256 与 `dist` 绿色目录完全一致；解压出的 exe 哈希 `85b8ee2a…49c4`。

### 6.6 Windows 启动冒烟（互斥改名副本，交付 exe 不动）

困难：用户旧进程 pid 27760（M4，旧标题 `daily_gacha`）仍在运行并占着**正式的单实例互斥量**，直接启动 M5 的 exe / 安装版只会走「已有实例 → 唤回旧窗口 → 自己退出 0」的分支，看不到新窗口。不能杀用户进程，故：

1. 把 `dist\DailyGacha-2.0.0-win-x64` 复制到 `.tools\m5_smoke_app`。
2. 只在该副本的 `daily_gacha.exe` 里把唯一一处 UTF-16 `Local\DailyGacha.SingleInstance.v1` 的尾部 `v1` 改成 `sm`（字节偏移 57120、57122 共 2 个字节不同；其余与交付 exe 字节完全相同，交付 exe 的 SHA-256 仍 `85b8ee2a…49c4`）。
3. 用 `APPDATA=E:\engineering\.tools\m5_smoke_appdata`（全新空目录）启动该副本 → pid 1316；不到 1 秒窗口出现，3 秒后 `MainWindowTitle=每日二游`、`Responding=True`；`CloseMainWindow()`（WM_CLOSE）→ 进程退出，exit code **0**。
4. 生成全新库 `.tools\m5_smoke_appdata\DailyGacha\daily_gacha.db` 139,264 字节：`integrity_check ok`、`user_version=4`，表 13 张（accounts、confirm_ops、day_overrides、delete_ops、field_set_ops、game_links、games、launch_facts、makeup_ops、meta、servers、settings、sync_peers），各业务表 0 行、settings 空——与全新安装的初始库一致。

说明：这证明的是「M5 构建出的 exe（除单实例互斥名 2 字节）能从零启动、显示新标题并正常退出」；**没有**直接用交付 exe 启动（被用户旧进程占着互斥名）。

### 6.7 未做的验证（如实）

- **没有**截图目检 M5 的窗口/安装向导/桌面图标（Windows CUA 始终无授权；安装向导是非交互静默安装）。
- **没有**在 Android 真机或模拟器上安装运行 M5 APK（`adb devices` 为空）：APK 的签名、对齐、清单、图标资源与 versionCode 只做了构建产物检查。
- **没有**对安装/绿色版中的 exe 在「正式互斥名」下直接做启动测试（原因见 6.6）。
- 没有验证真实 Android 上从 M4（调试签名）覆盖安装 M5 的失败提示（按 Android 签名规则推断必须卸载重装）；没有实机验证自适应图标在桌面上的最终裁切形态（只做了圆形预览）。
- 没有做 Windows Authenticode 签名，SmartScreen 行为未实测。

## 7. 边界与已知限制（如实）

- **Windows exe / 安装程序未做 Authenticode 代码签名**：SmartScreen 或杀毒软件可能提示未知发布者，需要用户点「更多信息 → 仍要运行」。发布者是 `Daily Gacha` 的自填元数据，不是证书验证的身份。
- **旧进程必须先退出**才能用 M5 的 Windows 版（单实例互斥名未改）；旧版 M4 的 `FindWindow` 用旧标题找不到新 M5 窗口吗？——M5 新版找旧版有回退，旧版找新版只认旧标题 `daily_gacha`：若反而是**旧版 exe 后启动**，它找不到 M5 窗口，会尝试创建第二个窗口/实例（互斥量存在但旧版只按标题找窗口，找不到就直接继续创建窗口）。所以升级后请只从新安装位置启动，别再把旧目录的 exe 当快捷方式。
- **Android 换签名**：M2–M4 的调试签名版无法覆盖升级到 M5，卸载会清本地数据；M5 以后若丢失发布密钥同样无法升级。release `key.properties` 只在本机，全新克隆仓库后需自行配置，否则 release 构建会静默回退到调试签名（产物签名会与 M5 不同）。
- **ABI/versionCode**：universal 的 versionCode 是 2；各拆分包 1002/2002/4002。装过拆分包再换 universal 属降级，可能要先卸载。
- `dist/` 不入 git（`.gitignore`）；仓库克隆后没有现成二进制，需按第 8 节重建（密钥也要自备）。`.tools` 下的构建副本、安装测试目录、快照备份、密钥都不入 git，也不随分发包走。
- 代码回滚到 M4（`git checkout v1.9-m4-reminders -- app/`）后仍是 v4 数据库、`1.0.0+1` 应用版本、旧图标、旧标题与旧 debug 签名；已安装的 M5 数据不受影响但可能因签名不同无法直接覆盖（Android）。
- 其余 M4 及更早的边界全部沿用（Windows 提醒依赖进程常驻、托盘气泡不是 Toast、Android 通知未真机验证、M3 局域网明文无云端等，见 `docs/m4-delivery.md`）。

### 7.1 实测补记：为什么装了 2.0.0 还是看到旧窗口（2026-12-27 下午）

- **现象**：用户双击新快捷方式后，窗口标题仍是 `daily_gacha`、图标还是 Flutter 标志，左下角还是旧版「离线可用」卡片，并问「怎么把老版本删掉」与「手机该下哪个 APK」。
- **根因**：旧 M4 开发构建进程（pid 27760，`E:\engineering\app\build\windows\x64\runner\Release\daily_gacha.exe`，文件版本 1.0.0+1，13:23 启动）仍驻留在托盘、占着单实例互斥量。用户其实已把 M5 装到 `E:\新建文件夹\Daily Gacha\daily_gacha.exe`（2.0.0+2，sha256 `85b8ee2a…49c4`，与交付 exe 一致），桌面和开始菜单 `每日二游.lnk` 也都指向它；点快捷方式时 M5 检测到已有实例，按回退标题把旧窗口唤了出来。**新包本身标题/图标已改**（exe 资源抽检过，重开进程后 `MainWindowTitle` 为「每日二游」）。
- **处理**：结束旧 pid 27760 → 启动已安装 M5（pid 34328，窗口标题「每日二游」，Responding=True）→ 删除旧开发构建目录 `app\build\windows\x64\runner\Release`（生成的中间产物，可重建；`.tools\m4_src` 等留档未删；`dist` 与安装目录不受影响）。真实数据目录 `%APPDATA%\DailyGacha` 未动。
- **以后怎么升级/删旧**：托盘里的绿色铃铛图标右键 → 退出（或任务管理器结束 `daily_gacha.exe`），再从开始菜单/桌面「每日二游」启动新版。Windows 上 M2–M4 只是开发构建目录的 exe，没有注册过卸载项；M5 起才有正式卸载入口（设置 → 应用 → 每日二游，或安装目录 `unins000.exe`；卸载不删 `%APPDATA%\DailyGacha`）。
- **手机选包**：直接装 `DailyGacha-2.0.0-android-arm64-v8a.apk`（2017 年后的手机绝大多数是 64 位，约 19.7 MB）；提示装不上或不确定时再换 `universal` 备用（约 57 MB）。旧 APK 是调试签名，必须先卸载旧版（会清手机本地数据，需要重新和电脑配对，提醒重设）。注意 universal 的 versionCode 2 低于拆分包，先装 universal 再换拆分包可以，反过来可能被拒。
- **桌面整理**：`每日二游-2.0.0-安装包\`（可读文件名的 4 个推荐文件 + `安装说明.txt`）；`每日二游-其他架构与旧版本\`（M5 的 armeabi-v7a、x86_64 与 M2-4/M3/M3-1/M4 旧 APK 留档）。`dist\` 下的标准名文件与 `SHA256SUMS.txt` 不变。

## 8. 重新构建与打包（复现用）

```powershell
# 0) 环境（每个新终端）
$env:PUB_CACHE='E:\engineering\.tools\pub-cache'
$env:JAVA_HOME='E:\engineering\.tools\jdk\jdk-17.0.21.1+2'
$env:ANDROID_HOME='E:\engineering\.tools\android-sdk'
$env:ANDROID_SDK_ROOT=$env:ANDROID_HOME
$env:PATH="E:\engineering\.tools\flutter\bin;$env:JAVA_HOME\bin;$env:PATH"
# 0b) 如需重生成图标（需要 Pillow 的 python）
python tools\make_brand_icons.py

# 1) 测试与 Android
cd E:\engineering\app
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --no-pub --split-per-abi
flutter build apk --release --no-pub

# 2) Windows（若旧进程占着 app\build 的 Release 输出，改在副本里构建，见 6.2）
robocopy E:\engineering\app E:\engineering\.tools\m5_src\app /E /XD build
cd E:\engineering\.tools\m5_src\app
flutter build windows --release --no-pub
# 产物：build\windows\x64\runner\Release\*

# 3) 组装 dist：复制 Release 到 dist\DailyGacha-2.0.0-win-x64，复制 4 个 APK 到 dist\apk
#    压缩绿色目录为 dist\DailyGacha-2.0.0-win-x64-portable.zip

# 4) 安装程序
& 'E:\engineering\.tools\innosetup\ISCC.exe' '/DBuildDir=E:\engineering\dist\DailyGacha-2.0.0-win-x64' 'E:\engineering\installer\windows\daily_gacha.iss'

# 5) 哈希清单（在 dist 目录）
#    Get-FileHash … -Algorithm SHA256  → SHA256SUMS.txt
```

签名材料：`.tools\keys\daily-gacha-release.jks`、`.tools\keys\key.properties`（模板 / 说明在 `.tools\keys\README.txt`）；工作副本 `app\android\key.properties`。安装 Inno Setup 的脚本/日志与语言文件在 `.tools\`（未入库）。

## 9. 存档与回滚

- **实现提交**：`ae70552`（`feat(app): M5 正式打包发布 — 品牌图标、发布签名、分架构/通用 APK、Windows 安装程序与绿色包`）。
- **标签**：`v2.0.0-m5-release` 指向实现提交；上一标签 `v1.9-m4-reminders` 指向 `395d030` 不变。
- **DSH 手动快照**：`20261227-135422-3fea`，原因「M5 交付存档：双端正式打包与发布（2.0.0，实现提交见上）」，tags `daily-gacha`、`v2.0.0-m5-release`。
- **文档提交**：见 `git log -- docs/m5-delivery.md` 最新一条（`docs: M5 交付说明与决策记录（双端正式打包与发布）`）；其后一条 `docs: record M5 archive commit and snapshot` 只补记本段与哈希。
- **分发物**：`E:\engineering\dist\`（见第 2 节；`SHA256SUMS.txt` 是权威清单）以及桌面同名副本。`dist/` 被 `.gitignore` 忽略，不在 git 历史里。
- **回滚**：`git checkout v1.9-m4-reminders -- app/ installer/ tools/ docs/assets/` 可把应用代码、安装脚本、图标生成脚本与母版退回 M4 状态（`dist/` 与 `.tools/` 不在版本控制，需自行删除/备份）。数据库仍 v4，无需迁移。已安装的 M5（Android 发布签名）不能覆盖装回 M4 调试签名版；Windows 可直接换回 M4 exe（其不认 M5 的中文标题回退，仅影响同时混跑旧新版时的互唤）。
- **备份提示**：`E:\engineering\.tools\keys\` 请单独备份；`%APPDATA%\DailyGacha`（Windows 真实数据）与 Android 端数据不包含在 git 或分发物中。

## 10. 下一里程碑

- **M0–M5 原计划全部完成**：M5 已交付（本文件）。
- 未承诺的后续方向：Android 真机端到端验收与省电/通知适配、跨网加密私有组网（TURN）、Windows 服务级后台与 Toast、勿扰时段、自动更新、更多平台（iOS / macOS / Linux）、上架应用商店。

---

文档提交：`86d9fc2`；归档补记见其后一条只更新本段的提交。
