# M3 交付：多设备同步（局域网配对 · 双向增量合并 · 图标随引用同步）

> 交付时间：2026-12-27 中午（Asia/Shanghai）
> 范围：原计划 **M3「多设备同步」**，按 `docs/decisions-daily-gacha.md` 的同步基线与 M1 已写好的合并规则实现。用户 m04552：「M2验收完毕，开始实现M3。注意非必要不要改动已有的功能」。
> 命名：本版就是 **M3**（M2-1…M2-4 是 12-27 上午对 M2 的修订）。M4 通知/托盘/后台/自启、M5 双端正式打包仍未开始。
> 对应基线：`docs/decisions-daily-gacha.md`（本次追加「## 实现记录 M3」）
> 存档：见文末「7 存档与回滚」。
> 后续：M3-1 修订已按用户反馈把「设备同步」从设置页移到主导航独立页、调整 Windows 左下角状态卡与手机端发现提示；本文件描述的是 M3 当时的状态，最新界面见 `docs/m3-1-delivery.md`。

## 1. 这一版解决什么

- 之前每台设备各自记录。M3 让 Windows 电脑与 Android 手机（同一套 Flutter 代码）**各自保存完整副本、离线照常可用**；连上同一个 Wi‑Fi / 热点时，打开「设备同步」并用 6 位一次性配对码亲手把另一台设备配对进来，之后两台设备**每约 20 秒自动双向合并**一轮，也可以随时点「立即同步」。
- 不需要注册、没有服务器、不经过云端；同步**默认关闭**，只有打开开关并用配对码添加过设备，才会在局域网监听、交换数据。
- 既有功能（每日清单/确认/撤回、日历与补记、发现本机游戏、添加游戏、今天启动过、自定义名称与图标）的**业务行为没改**；改动集中在新增同步引擎/仓库/界面，以及必要的设置入口、底部说明、Android 联网清单、数据库 v4 迁移（`sync_peers` 是设备本地表，M1 设计里已规划、不参与同步）。
- 明确不做（边界）：公开在线服务/账号、跨网穿透、端到端加密、后台常驻（应用退出即停）。见第 6 节。

## 2. 用户能看到、点到什么

### 2.1 设置页：多设备同步卡片

- 「设置」页数据卡片下方出现「多设备同步」说明：「离线优先：每台设备都有完整记录；同一 Wi-Fi / 热点下，和亲手配对过的设备双向合并。不经过云端，默认关闭。」状态摘要：
  - 关闭（默认）：「已关闭（默认）。开启后才会在局域网监听，并且只与配对过的设备交换数据。」
  - 已开启、还没有配对设备：「已开启 · 正在监听端口 N · 还没有已配对设备」
  - 已开启、有配对设备：「已开启 · 正在监听端口 N · 已配对 M 台设备」
  - 正在启动或启动失败：`syncStartError` 的原文（如「正在开启同步服务…」或端口绑定失败原因）
- 按钮「打开设备同步」→ 进入「设备同步」页。
- 统计卡片底部说明改为：「记录优先保存在这台设备上，平时不联网、不上传。多设备同步默认关闭：只有你在『多设备同步』里开启并用配对码亲手添加设备后，才会在局域网内与这些设备直接交换记录，不经过云端。」
- 侧栏底部（宽屏）/「设置」底部（窄屏）的离线说明改为「记录优先存在本机；设备同步默认关闭。」（原「所有记录只保存在这台设备上。」不再准确）。
- 「关于」版本行：「当前版本 · M3 多设备同步（在 M2-4 的基础上新增：局域网设备配对、双向增量合并、冲突按操作时钟收敛、图标随引用同步。M2-1…M2-4 的游戏识别、启动提示、日历与补记保持不变）」；并新增一条「已具备（M3，默认关闭）」的说明。

### 2.2 「设备同步」页（`SyncPage`）

- 顶部横幅：「离线优先：每台设备都保存完整记录。只有你开启同步并用配对码亲手添加设备后，才会在同一个 Wi-Fi / 热点内直接和这些设备双向合并，不经过任何云端。」
- 「这台设备」卡：`设备名称 · 平台`；「改名」弹窗（最多 40 字，空不保存）；「开启设备同步」开关（默认关）。关闭状态：「已关闭（默认）。开启后才会在局域网监听，并且只与配对过的设备交换数据。」；运行中：「正在监听端口 N（仅局域网）· 只与已配对设备同步」。开启后列出「本机地址（在另一台设备上填这里）」：非回环 IPv4 地址 `ip:port`（192.168 优先），可选中复制；没有可用地址时提示先连 Wi‑Fi/热点。若路由器或防火墙挡住广播，可以用这里的手动地址。
- 「让另一台设备添加这台」卡：说明「先在这台点『生成配对码』，再在另一台设备的『已配对设备 → 添加已配对设备』里填入下面的地址和 6 位数字。两台设备要连在同一个 Wi-Fi / 热点。」按钮「生成配对码 / 重新生成配对码」→ 显示 6 位数字（`Key('sync-invite-code')`）、「地址：ip:port」列表、「5 分钟内有效（到 HH:mm:ss）· 只能用一次 · 重新生成会让上一个失效。」同步开关没开时按钮不可用，并提示「同步开关打开后才能生成配对码。」；开启后说明「对方把上面的地址和配对码填进它的『添加已配对设备』后，两边会自动互相配对并立刻同步一轮。」
- 「已配对设备」卡：列表含设备名、`平台 · ip:port`、「立即同步」「解除配对」与最近一次结果（「已配对，还没同步过」/「已是最新」/「收 N 行 · 发 M 行[ · 图标 K]」/「失败：… · 时间」）；为空时提示「还没有已配对设备。先在一台设备上生成配对码，再在另一台点上面的『添加已配对设备』。」；有设备时底部「立即同步全部」。卡片说明：「只有这里列出的设备能读写本机记录。配对后每约 20 秒自动同步一轮；也可以点『立即同步』。」
- 「添加已配对设备」对话框：
  - 「搜索附近设备」（UDP 广播发现，约 2.5 秒）：列出附近设备（名字、平台、地址、已配对标记）；点未配对的设备把地址填入输入框；搜不到给出手动填写地址的提示。
  - 手动输入「对方地址（IP:端口）」（如 `192.168.1.23:47821`，接受粘贴带 `http://`、尾斜杠、IPv6 方括号）与「6 位配对码」；字段有校验错误提示（地址格式缺端口或端口越界、配对码需 6 位数字）。
  - 「配对并同步」：成功关闭弹窗并提示「配对成功，并已完成第一轮同步」；如果本机同步开关没开，会先自动开启同步再配对。
- 「同步什么、怎么合并」规则卡（页面原文 7 条）：
  1. 会同步：游戏、区服、账号（含名称、顺序、每日刷新时间、自定义图标）、每日确认与撤回、补记、删除记录、游戏启动记录。
  2. 不同步：本机游戏目录发现结果、程序/安装目录/包名绑定、启动跟踪开关、设备名称、同步密钥与地址、界面偏好。这些每台设备各自保留。
  3. 同一天同一账号的确认/撤回、同一字段的改名、同一天的补记/撤回补记：按操作时钟比较，最大者胜出；时钟相同按设备 ID 决定。两端离线各改各的，同步后仍会得到同一个结果。
  4. 游戏启动记录只按事件 ID 去重取并集，只用于「今天启动过」的提示，不会替你确认每日奖励。
  5. 删除优先：只要某条游戏/区服/账号被任何一端删除过，墓碑会同步过去，另一端之后的改名、确认、补记都会在同步时应收敛为已删除，不会再把它复活。
  6. 同步时机：开关开启后每约 20 秒自动同步一轮；回到前台或点「立即同步」也会同步。关闭应用或关闭开关后停止。
  7. 网络与安全：只在同一局域网/热点内直连（HTTP，未加密），靠配对码和每台设备的共享密钥挡住陌生设备；不要连公共 Wi-Fi。跨网络、纯移动数据不可达，未做内网穿透。

### 2.3 什么时候同步

- 打开「开启设备同步」后：开始监听（默认 47821 起最多试 10 个端口），并每约 20 秒和每台已配对设备各同步一轮。
- 配对成功时立刻一轮（`pairWithDevice` 内）。
- 应用回到前台（`AppLifecycleState.resumed` → `AppController.onAppResumed`）时：若已开启同步，确保服务在跑，并立刻 `syncAllNow()`。
- 冷启动恢复：`startTicker` 中若 `sync_enabled` 为真，自动启动引擎（不用再点开关）。
- 关闭开关：引擎 `stop()`，不再监听/广播，释放端口并清掉待用配对码与附近设备列表。
- 应用退出/被系统杀掉：监听随之停止（这一版没有后台常驻；Android 切到后台后仍可能被系统杀掉，下次回到前台再同步）。

### 2.4 出错提示（界面原文）

- 配对码不存在/过期：「配对码不存在或已过期，请在对方设备上重新生成」；用过一次后同样失效。
- 配对码错误：「配对码不正确」；错满 5 次：「配对码错误次数过多，已作废，请重新生成」。
- 协议版本不同：「同步协议版本不一致，请把两台设备升级到同一版本」。
- 对端拒绝（被解除配对或令牌不对）：「配对已失效或共享密钥不匹配，请在对方设备上重新配对」。
- 超时：「连接超时：请确认两台设备在同一网络、对方已开启同步，并允许防火墙访问」；连接不上：「连接不上对方：…」；404：「对方不是这台应用的同步服务，请检查地址和端口」。
- 不能和自己配对：「不能和自己配对」；空地址「请填写对方的地址」；端口无效「端口无效」；配对码格式「配对码是 6 位数字」。

## 3. 数据模型与迁移

- 用户库：`%APPDATA%\DailyGacha\daily_gacha.db`（Windows）/ 应用文档目录（Android）。**M3 迁移 `user_version` 3 → 4、`schema_version` 3 → 4**，只新增设备本地的 `sync_peers` 表（不同步）：

  ```sql
  CREATE TABLE IF NOT EXISTS sync_peers(
    device_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    platform TEXT NOT NULL,
    address TEXT NOT NULL,
    token TEXT NOT NULL,
    paired_at TEXT NOT NULL,
    last_synced_at TEXT,
    last_result TEXT
  );
  ```

- 既有 8 张同步表白名单（`syncTableSpecs`，按此顺序导入）：

  | 表 | 同步列 |
  |---|---|
  | games | id, name, reset_minute, icon_ref, created_at, deleted_at |
  | servers | id, game_id, name, reset_minute, sort_order, created_at, deleted_at |
  | accounts | id, server_id, name, sort_order, created_at, deleted_at |
  | confirm_ops | op_id, account_id, service_day, completed, clock, device_id, recorded_at |
  | makeup_ops | op_id, account_id, target_day, makeup, clock, device_id, recorded_at |
  | field_set_ops | op_id, entity_kind, entity_id, field, value, clock, device_id, applied |
  | delete_ops | op_id, entity_kind, entity_id, clock, device_id |
  | launch_facts | event_id, game_id, source_device_id, started_at, collected_at, source |

- `settings` 新增键 `sync_enabled`（`'1'` / `'0'`，无该键即关闭）；`sync_peers` 存对端 deviceId、名字、平台、地址、token、paired_at、最近同步时间与结果。`meta` 里 `device_id`、`lamport`、`schema_version` 不进同步。
- 不同步的设备本地内容：`game_links`（发现/绑定缓存）、`settings`、`meta`、`sync_peers`、界面偏好、图标文件本身（图标只在未删除游戏的 `icon_ref` 引用了 `icons/games/<16位hex>.png` 且对端缺这个文件时才随引用搬运，校验 PNG 头、≤3MB，已存在不覆盖）。
- 冲突由已有操作日志读模型决定：`confirmWinner` / `makeupWinner` / `currentFieldValue` 都按 `(clock, deviceId, opId)` 最大者胜；`delete_ops` 墓碑优先。同步只是把缺的行原样导入并重算实体当前值，没有新增"当前值"表。

## 4. 实现位置

| 位置 | 改动 |
|---|---|
| `app/lib/sync/sync_models.dart`（新，194 行） | 协议常量（版本 1、默认端口 47821、尝试 10 个、发现端口 47820、轮询 20 秒）；8 张表白名单 `syncTableSpecs`；设备/配对/结果模型；`parseSyncAddress` / `formatSyncAddress` / `syncPlatformLabel` |
| `app/lib/sync/sync_repository.dart`（新，343 行） | `inventory()`、`rowsFor()`、`rowsForTables()`、`applyRows()`（事务导入）、图标 `missingIconRefs/collectIcons/storeIcons`、同步 peer 增删改查；装饰性校验 |
| `app/lib/sync/sync_engine.dart`（新，732 行） | 配对码与邀请、HTTP 服务（info/pair/sync/push）、token 认证、UDP 发现、拉取-合并-推送、自动同步定时器、错误文案、`observeClock` |
| `app/lib/ui/sync_page.dart`（新，879 行） | 设备同步页（2.2 全部界面）与「添加已配对设备」对话框 |
| `app/lib/ui/settings_page.dart` | 「多设备同步」卡片；说明与「关于」文案 |
| `app/lib/ui/home_page.dart` | 侧栏底部离线说明文案（1 行） |
| `app/lib/app_controller.dart` | `syncEnabled` / `syncRunning` / `syncPort` / `syncInvite` / `syncPeers` / `syncPlatform` / `deviceName` / `syncStartError`；`setDeviceName`、`setSyncEnabled`、`localSyncAddresses`、`createPairingInvite`、`pairWithDevice`、`discoverNearbyDevices`、`syncPeerNow`、`syncAllNow`、`unpairDevice`；内部 `_startSyncIfNeeded` / `_doStartSync` / `_ensureSyncForPairing` / `_onSyncChanged`；`startTicker` / `onAppResumed` / `dispose` 接入；本机地址列表与附近设备列表由 `SyncPage` 自己在页面状态里调 `localSyncAddresses` / `discoverNearbyDevices` 取得 |
| `app/lib/data/local_store.dart` | 打开时 v3→v4 建 `sync_peers`；`lamportValue` / `observeClock` / `_lamport` 元数据读写；不改确认/补记/删除业务写入 |
| `app/test/m3_sync_test.dart`（新，442 行） | 9 个同步引擎/仓库回环测试 |
| `app/test/m3_widget_test.dart`（新，152 行） | 2 个设置页/同步页/添加设备对话框界面测试 |
| `app/test/core_test.dart`、`app/test/m2_data_test.dart` | 仅把 v3/schema 3 的迁移断言更新为 v4（旧库迁到 v4 后） |
| `app/android/app/src/main/AndroidManifest.xml` | 加 `INTERNET` 权限与 `android:usesCleartextTraffic="true"`（局域网 http 配对/同步必需，注释说明） |

关键流程（`SyncEngine`）：

- **配对** `pairWithDevice(host, port, code)`：生成 32 字节 hex token → `POST /api/v1/pair`（protocol、code、device、listenPort、token）→ 对端校验通过后 `upsertSyncPeer` 记下对端 IP+端口；对方地址取自连接来源地址，不信任请求体里的地址。配对码 6 位、5 分钟、一次性、错 5 次作废、常量时间比较、不能和自己配对。`/api/v1/info` 无需认证（只返回协议/设备信息/端口）；`/api/v1/sync` 与 `/api/v1/push` 需要 `x-dg-device` + `x-dg-token` 请求头，与 `sync_peers` 里该设备的 token 常量时间比较，失败 401。请求体上限 32MB、按不可信数据解析。
- **一轮同步** `_syncWithPeer(peer)`：POST `/api/v1/sync` 送 `have`（每表 id+clock）+ `needIcons`（本机缺的图标引用）→ 对端返回自己缺的行 `send` + 自己需要的 id `need` + 本机需要的图标 → 本地 `applyRows` → 若对端 `need` 非空，再 POST `/api/v1/push` 带上对端缺的行与本机被需要的图标 → 对端再 `applyRows` + `storeIcons`。拉取循环最多 2 轮，所以"拉下来的新行又引用了没拉过的图标"能在同一轮补齐。`_roundBusy` 防重入；单轮结果写入 peer 的 `last_result`/`last_synced_at`。
- **落库** `applyRows`：单个 `BEGIN IMMEDIATE … COMMIT` 事务 → 白名单列清洗/类型检查（bool 转 0/1；clock 必须整数；主键非空；不认识的列丢弃）→ 按 `syncTableSpecs` 顺序 `INSERT OR IGNORE`（父行不存在则跳过，计入 skipped）→ 对 games/servers/accounts 用 `currentFieldValue` 重算实体字段、用 `delete_ops` 应用墓碑（`deleted_at = COALESCE(deleted_at, now)`，删除优先）→ `observeClock(maxClock)` 推进 Lamport 时钟 → COMMIT。导入幂等（重复导入不重复写），`launch_facts` 只按 event_id 去重取并集。
- **发现**：UDP 47820 广播（beacon：app/version/deviceId/name/platform/port/pairing），3 秒一次；收到后更新附近设备（15 秒过期），若对方是自己已配对设备且 IP 变了则更新地址；`discoverNearby()` 等待约 2.5 秒收集。广播绑定失败会静默降级为手动地址（不阻断同步）。
- **平台**：全部是纯 `dart:io`（HttpServer / HttpClient / RawDatagramSocket）+ FFI SQLite，没有 Flutter 插件、没有新增第三方依赖；Windows 与 Android 共用同一份代码。

## 5. 验证记录（2026-12-27，最终提交 `2430a03`）

### 5.1 静态检查与测试

- `flutter analyze --no-pub` → `No issues found! (ran in 2.4s)`（最后一次文案修改之后重跑）。
- `flutter test --no-pub` → `00:06 +61: All tests passed!`
  - 原有 50 个全部保持通过；新增 `m3_sync_test.dart` 9 个、`m3_widget_test.dart` 2 个（`core_test` 19、`widget_test` 5、`m2_data_test` 13、`m2_1_test` 5、`m2_2_test` 4、`m2_widget_test` 3、`m3_sync_test` 9、`m3_widget_test` 2、`m2_windows_live_test` 1）。
  - `m3_sync_test` 用真实 `SyncEngine`（回环 127.0.0.1）+ 真实 SQLite 文件覆盖：地址解析与格式化（容忍 `http://`、尾斜杠，拒绝无端口/越界端口）；新库迁移到 v4 且有 `sync_peers`、默认无配对设备；远端行导入按表顺序落库、确认/补记/改名立即可见、导入幂等且 Lamport 时钟被推进；同一天确认/撤回冲突按操作时钟大者胜出，两端反复交换后收敛到同一个赢家；同字段改名冲突时钟相同按设备 ID 决定、更高时钟覆盖；删除优先（墓碑同步后对端之后的改名与确认不复活它）；图标只收合法引用、PNG 头不对拒绝、已存在文件不覆盖；配对 → 双向同步（含图标）→ 错误配对码 → 令牌被篡改后同步失败；并发改名经真实一轮同步收敛。
  - `m3_widget_test` 覆盖：设置页默认关闭、改名、关闭时配对码按钮禁用；开启后显示监听端口、生成一次性配对码、添加设备对话框校验地址与配对码。
  - 唯一对旧测试的改动：`user_version` 提升导致 `core_test.dart`、`m2_data_test.dart` 的版本断言由 3 改为 4。

### 5.2 构建

- 环境：Windows；Flutter SDK `E:\engineering\.tools\flutter`；`PUB_CACHE=E:\engineering\.tools\pub-cache`；`JAVA_HOME=E:\engineering\.tools\jdk\jdk-17.0.21.1+2`；`ANDROID_HOME=E:\engineering\.tools\android-sdk`。
- `flutter build windows --release --no-pub` → exit 0，27.7 s。
- `flutter build apk --release --no-pub` → exit 0，33.8 s，`app-release.apk` 54.0 MB。
- 最终构建日志：`.tools/m3_final_build_win.txt`、`.tools/m3_final_build_apk.txt`。

### 5.3 产物核对（`.tools/m3_sync_artifact_check.py` → `.tools/m3_sync_artifact_report.txt`）

| 产物 | 大小（字节） | SHA-256（前 8 位…后 4 位） | 文案检查 |
|---|---:|---|---|
| Windows `data/app.so` | 6,652,888 | `1bf03603…44bc` | 必备文案缺 0 项；旧文案 0 命中 |
| Windows `daily_gacha.exe` | 90,624 | `ac3183a2…6561`（与 M2-4 相同） | — |
| `app-release.apk` | 56,608,185 | `8444830e…a614` | 70 个条目，含 `classes.dex` 与 Flutter assets；dex 含 `dailygacha` |
| `lib/arm64-v8a/libapp.so` | 5,964,760 | — | 缺 0 项；旧文案 0 命中 |
| `lib/armeabi-v7a/libapp.so` | 6,537,800 | — | 缺 0 项；旧文案 0 命中 |
| `lib/x86_64/libapp.so` | 6,095,832 | — | 缺 0 项；旧文案 0 命中 |

- 新增必备文案示例（在对应平台的 `app.so` 里按 UTF-16LE 查到）：「当前版本 · M3 多设备同步」「多设备同步」「设备同步」「生成配对码」「重新生成配对码」「添加已配对设备」「立即同步全部」「解除配对」「搜索附近设备」「正在监听端口」「本机地址（在另一台设备上填这里）」「同步开关打开后才能生成配对码」；平台差异文案（Windows「请回到主页面，点右上角的「添加游戏」」/A… ）保持；旧 M2-4 文案（「当前版本 · M2-4」「没领完 / 补记」「昨日已补记」「昨日已撤回补记」「昨天已完成」「手动输入游戏名」「选择程序…」「从截图识别游戏」等）各平台 0 命中。
- 最后一次文案修正后另查：新句「关闭应用或关闭开关后停止」在 Windows `app.so` 与 3 个 ABI 的 `libapp.so` 中均存在；旧句「关闭本页、关闭应用或关闭开关后停止」四处 0 命中。
- `aapt2 dump badging`：package `com.dailygacha.daily_gacha`，versionName 1.0.0，label 每日二游，launchable-activity `.MainActivity`；uses-permission `PACKAGE_USAGE_STATS`、`INTERNET`（以及系统自动补的 `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`）。manifest xmltree 中 `android.permission.INTERNET` 与 `usesCleartextTraffic=true` 均在。

### 5.4 Windows Release 副本冒烟（默认关闭同步）

- 把最终 Release 复制到 `.tools/smoke-m3-sync/app`（`data/app.so` SHA-256 与构建一致 `1bf03603…`）；用 `.tools/m3_sync_smoke_prep.py` 对真实库做只读在线备份到 `.tools/smoke-m3-sync/DailyGacha/daily_gacha.db`（同时复制 `device_id.txt` 与 `icons/`），不触碰真实库。
  - 备份前真实库：147,456 字节，integrity ok，`user_version = 3`；games 5、servers 6、accounts 7、confirm_ops 37、makeup_ops 10、game_links 5、launch_facts 5；`sync_enabled` 无该键。
- 以 `APPDATA=E:\engineering\.tools\smoke-m3-sync` 启动副本：pid 27548，窗口标题 `daily_gacha`、Responding=True；监听 TCP 端口 0 个（同步默认关闭不监听）；`CloseMainWindow` 后正常退出，exit code 0。
- 运行后备份库：155,648 字节，integrity ok，`user_version = 4`；表含 `sync_peers`（0 行）；`sync_enabled` 仍未写；业务表行数不变（5/6/7/37/10/5/5）。
- 冒烟前后对真实库 `C:\Users\ASUS\AppData\Roaming\DailyGacha\daily_gacha.db` 算 SHA-256 都是 `107D3D6A27A6A1E178B3FCB42FC02F7EB58D9DAE83F352A958C7A1891044B850`（未改动）。
- 冒烟结果明细由 `.tools/m3_sync_dbcheck.py` 打印。

### 5.5 未保留为自动化用例的验证

- UDP 自动发现曾写入 `m3_sync_test.dart`：单跑通过（`+10: All tests passed!`），但全量并行跑时与 `m3_widget_test` 的引擎争用固定端口 47820，偶尔 B 收不到 A 的广播导致测试失败。已删除该测试块，全套回到 61 个稳定通过；发现功能用一次性探针（同机两个引擎 `probe-a` 47821、`probe-b` 47822，互相出现在 `discoverNearby` 中，地址 `10.114.134.139:47821/47822`，`paired=false`）验证过后删除探针。
- 这是**验证边界**，不是产品缺陷：自动发现在同机多实例或广播被屏蔽时可能不生效，此时用「本机地址 + 配对码」手动填。

## 6. 边界与已知限制（如实）

- **没有在 Windows↔Android 真机之间实际配对同步过一次**：环境没有 Android 设备或模拟器；Windows CUA 没有访问授权、没有截图目检。协议/合并正确性由同一台机器上两个真实引擎（回环 HTTP + 真实 SQLite）的 9 个测试保证；Android 只做了编译与 APK 产物检查；Windows 只做了启动/退出冒烟。Android 真机上的联网权限、明文 HTTP、端口监听行为（厂商省电限制、系统防火墙）没有真机验证。
- **传输未加密**：同一 Wi‑Fi/热点内是明文 HTTP。配对码（6 位、5 分钟、一次性、错 5 次作废）与每设备随机 32 字节 token 只能挡住未配对设备；能抓包的同网设备可以看到同步内容。界面已提示只在可信网络使用、不要连公共 Wi‑Fi；加密私有组网/TURN 仍只是以后可选方向，本版不做。
- **跨网不可用**：必须同网段/热点；路由器 AP 隔离、Windows 防火墙阻挡入站（TCP 47821–47830、UDP 47820）时自动发现或配对会连不上。需要允许应用通过防火墙或换能直连的网络；实在无法自动发现时用「本机地址 + 配对码」手动填地址（仍需网络可达）。
- **无后台常驻**：应用退出/被系统杀掉即停止；Android 切后台后系统可能冻结或杀掉进程，回到前台时会补一轮。M4 的通知/托盘/自启/后台没做。
- **不是实时推送**：自动同步是约 20 秒轮询一次；A 刚改的记录，B 最迟约 20 秒后（或回到前台、或手动点「立即同步」）看到。
- **不参与同步的内容**：本机发现缓存、游戏路径/包名绑定 `game_links`、启动跟踪开关等设置、设备名称、配对密钥、界面偏好、`meta`；这些每台各自保留（页面规则卡已写明）。图标只在被未删除游戏引用时按缺搬运，且不覆盖对端已有同名文件。
- **删除语义**：删除优先（有 `delete_ops` 墓碑的一律 `deleted_at`）；如果两台设备在没互相同步前一个改名、一个删除，删除赢，之后对端再用同 id 写入不会复活它。与 M1 读模型一致。
- **界面相关**：旧版仍在运行的应用窗口要关闭重开才会加载 M3（M2-4 交付文档已提醒过）；「关于」写 M3，但 `pubspec` 打包版本号仍是 1.0.0（APK versionName 1.0.0，未改打包版本号）。改动后没有再做一次人工目检（CUA 无授权），界面文字以源码与 widget 测试为准。

## 7. 存档与回滚

- **实现提交**：`2430a0310d9f00215260a8066969fd9b08417529`（`2430a03`，由 `4b45374` amend 而来：提交后补修了同步页规则文案「关闭本页、关闭应用或关闭开关后停止」→「关闭应用或关闭开关后停止」，因为关闭同步页并不会停引擎）；13 个文件，+3005 / −12；父提交 `5893c03`（M2-4 文档归档）。
- **标签**：`v1.7-m3-sync` 指向 `2430a03`（已强制移动；此前的 `4b45374` 不再被标签引用，仍可从 reflog 找回）。
- **文档提交**：`c9c54f9` `docs: M3 交付说明与决策记录（多设备同步）`（父提交 `2430a03`）；其后一条 `docs: record M3 archive commit and snapshot` 只补记本段。
- **DSH 手动快照**：`20261227-121530-15df`，原因「M3 多设备同步交付存档（最终版：修正同步页规则文案后重建并复核）」，tags `daily-gacha`、`v1.7-m3-sync`，6 个文件。
- 中间快照 `20261227-121227-efb7`（对应 amend 前的 `4b45374` 与第一次构建）已用 `undo_note` 标记为 `superseded`（「已被 20261227-121530-15df 取代」）；它不含最终文案修正与最终构建产物，回滚时请用新快照。
- **APK**：`C:\Users\ASUS\Desktop\DailyGacha-M3-release.apk`（56,608,185 字节，SHA-256 `8444830EFCCB8BDB969F902CA77702883B43856AAA1C75D54FDC7C69CE48A614`，与构建产物一致）；桌面保留了上一版 `DailyGacha-M2-4-release.apk`。
- **Windows 可执行文件**：`app\build\windows\x64\runner\Release\daily_gacha.exe`（整个 Release 目录可拷走运行）。
- 回滚：代码可 `git checkout v1.6-m2-4-cleanup -- app/` 回到 M3 之前（会丢掉 M3 以后的改动）；如果已经在 M3 里打开过应用，本地库已是 v4（多一张空的 `sync_peers` 表）。回滚应用版本前请先备份 `%APPDATA%\DailyGacha`，并评估旧版本能否打开 v4 数据库。DSH 手动快照仅保存配置/插件状态，不包含应用代码与数据库。

## 8. 下一里程碑

- **M4（未开始）**：通知提醒、托盘/后台常驻、开机自启等（按原计划，具体范围到做时再确认）。
- **M5（未开始）**：双端正式打包与发布。
- **可选（未承诺）**：TURN/加密私有组网让异地设备也能同步；后台执行；冲突详情可视化。

---

文档提交：`c9c54f9`；归档补记见 `git log -- docs/m3-delivery.md` 最新一条。
