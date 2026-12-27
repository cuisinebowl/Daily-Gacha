# 二游每日提醒器 — 决策记录

> 状态：需求访谈已完成；技术栈已选方案 A（Flutter）；2026-12-26 获用户确认，开始 M0–M1；M1 已交付，同日晚按用户反馈修订为 v1.1（见「需求修订 v1.1」）；2026-12-27 交付 M2「自动识别 + 启动记录」（见「实现记录 M2」与 `docs/m2-delivery.md`）；同日上午按真机试用反馈交付 **M2-1** 修订「游戏级启动提示 · 日历 · Android 识别补齐与截图识别 · Windows 路径添加」（见「需求修订 M2-1」与 `docs/m2-1-delivery.md`）；同日上午再按真机试用 M2-1 反馈交付 **M2-2** 修订「选程序修复 · 手动定位留档 · 自定义游戏名与图标 · 移除截图识别」（见「需求修订 M2-2」与 `docs/m2-2-delivery.md`）；同日上午再按真机试用 M2-2 的反馈交付 **M2-3** 修订「今日页补记入口统一跳转日历 · 发现对话框去掉添加游戏入口并指引回主页面」（见「需求修订 M2-3」与 `docs/m2-3-delivery.md`）；同日上午再按真机试用 M2-3 的反馈交付 **M2-4** 修订「今日页只留一个跳转日历的补记入口 · 发现对话框只负责发现与纳入（去掉 Windows 手动选择程序/目录区）」（见「需求修订 M2-4」与 `docs/m2-4-delivery.md`）。**修订版本用 M2-1 / M2-2 / M2-3 / M2-4 / M3-1 编号**；2026-12-27 中午 M2-4 验收通过后，按用户指示开始并交付原计划 **M3「多设备同步」**（见「实现记录 M3」与 `docs/m3-delivery.md`）；随后按 M3 试用反馈交付 **M3-1** 修订「设备同步独立成页 · Windows 左下角状态卡可收纳 · 手机端去掉顶栏重复的「+」并更新发现提示」（见「需求修订 M3-1」与 `docs/m3-1-delivery.md`）；2026-12-27 下午 M3-1 验收通过后，按用户指示「M3验收完毕，开始实现M4。注意非必要不要改动已有的功能」开始并交付原计划 **M4「每日提醒、托盘常驻与开机自启」**（见「实现记录 M4」与 `docs/m4-delivery.md`）；2026-12-27 下午 M4 验收通过后，按用户指示「M4验收完毕，开始实现M5。注意非必要不要改动已有的功能」开始并交付原计划最后一项 **M5「双端正式打包与发布」**（2.0.0：品牌图标 · 专属发布签名 · 分架构/通用 APK · Windows 安装程序与绿色包；见「实现记录 M5」与 `docs/m5-delivery.md`）。
> 规则：每条决定记录「结论 + 理由」；尚未确定的问题列在末尾。
> 更新：2026-12-26，记录到第七轮回答（Q17）；同日晚追加 v1.1 修订；2026-12-27 追加 M2 实现记录、M2-1 修订记录、M2-2 修订记录、M2-3 修订记录与 M2-4 修订记录；同中午追加 M3 实现记录（多设备同步）；随后追加 M3-1 修订记录（设备同步独立成页 · Windows 左下角状态卡 · 手机端去重「+」）；同下午追加 M4 实现记录（每日提醒、托盘常驻与开机自启）；随后追加 M5 实现记录（双端正式打包与发布 · 2.0.0）。

## 已确定

### 1. 访谈方式
- **结论**：用户选择「拷打」强度；保留决策记录，方便后续逐个实现功能。
- **理由**：用户要求直接上拷打强度，并明确希望后续实施方案时能回看结论和理由。

### 2. 两类漏报都怕
- **结论**：既怕「今天根本没玩某款游戏」，也怕「玩了但每日任务或奖励没领完」。
- **理由**：用户回答两种情况都怕，所以「玩过」和「奖励领完」都要覆盖。

### 3. 设备与游戏分布
- **结论**：Windows 电脑 + Android 手机；手机上的二游更多，有些只有手机有、有些只有电脑有、有些两端都有。要按账号管理，两端访问同一个界面且数据同步。
- **理由**：用户的实际环境与需求。手机端不是电脑清单的只读镜像，必须能管理只在手机上的游戏。

### 4. 「完成」只能由用户确认
- **结论**：Q5 选 A。「今天玩过」可以依据启动记录辅助推断，但只有用户亲自点确认，才把账号标成「每日已完成（每日奖励已领完）」。程序不自动把「启动过 / 玩了一会儿」当成已完成。
- **理由**：程序从外部看到的运行时间无法区分打完了、停在标题页或还没领奖励。把玩过当完成，正是用户最怕的漏报。

### 5. 游戏识别：自动为主、手动为辅
- **结论**：Q7 选 A + B，以 A 为主。自动发现候选并识别常见游戏名，首次点一下纳入清单；识别不出时，可以选择程序或目录，程序尽量识别游戏名和图标。
- **理由**：用户明确要求自动为主；手动是自动识别失败时的备选，而不是相反。

### 6. 账号身份的分级
- **结论**：Q8：按「游戏 → 区服 → 账号」的层级区分条目。
- **理由**：同游戏多区服、多账号每天分别完成，不能以一个游戏名合并所有角色。

### 7. 第一版就做 Android 自动识别
- **结论**：Q9 选 A。第一版包含自建的 Android 应用，向用户申请访问已安装应用的权限和「使用情况访问」授权，自动发现游戏并记录启动情况。不只做浏览器端的手动添加。
- **理由**：用户要求直接实现 A，不等后续版本；手机游戏更多，手动维护成本高。
- **需实机验证**：「使用情况访问」属于系统设置中的特殊权限，必须由用户手工开启，不是普通弹窗权限；不同厂商的省电策略可能影响后台记录或通知；以后公开上架时需另查商店的权限政策。

### 8. 第一版先自用，不先做供公众使用的服务器
- **结论**：Q10 选 A：第一版自用，先不搭一套给别人注册使用的在线服务。原来设想的「同一 Wi‑Fi 访问电脑」已因 Q14 改为手机可离线独立使用；第一版不做云服务器，Q17 又确定「能连通时同步」是核心，私有组网仅在试通后作为可选连接方式。
- **理由**：用户要求第一版先自用，公开给别人使用时再升级到访问范围更大的在线服务。

### 9. 多账号由用户逐个确认
- **结论**：Q11：同一游戏允许多个账号。程序不尝试识别登录的是哪个账号；程序内显示多个账号，「玩过」只作游戏级提示，每个账号的「每日已完成」由用户逐个确认。
- **理由**：一个账号领完不能代表另一个账号也已完成；用户明确同意程序不需识别登录账号。

### 10. 每日分界按各游戏重置时间
- **结论**：Q12 选 A。每个游戏按自己的重置时间划分当日，并支持用户自由更改；未单独设置的游戏共用一个默认时间（建议 04:00，最终默认值待技术方案确定）。
- **理由**：二游重置时间不同，跨午夜时按自然日会算错；用户要求这些时间可自由调整。
- **v1.1 修订（2026-12-26）**：每款游戏都有自己的刷新时间，新建游戏默认 04:00；入口就在每款游戏名称旁，不再提供「全局默认重置时间」设置。

### 11. 每天只需确认“每日奖励已领完”
- **结论**：Q13 选 A。每个「游戏 → 区服 → 账号」每天只有一个确认，即每日奖励是否已领完；不拆成签到、每日任务、体力等子项。
- **理由**：用户明确只管日常奖励领完，不需要逐项维护。

### 12. 账号是每日完成状态的主体
- **结论**：同一账号在 Windows 与 Android 看到的应是同一条逻辑状态，不按设备拆成两条；每台设备各有一份副本（第 14 条），适合时同步成一致。设备只影响启动记录从哪一边产生。
- **理由**：用户 Q6 要求按账号管理、两端同一界面同步，Q8 规定了游戏→区服→账号的层级；第 14 条补充手机必须能独立工作。

### 13. 重置时间按游戏单独设置（v1.1 修订）
- **v1.1 结论（2026-12-26，取代原结论）**：重置时间是每款游戏自己的设置，显示在每款游戏名称旁，各游戏互不影响；新建游戏默认 04:00，可随时单独修改。去掉设置页的全局默认时间入口；同一游戏的所有区服共用一个游戏级时间，区服级覆盖入口移除。底层继续用逐字段操作日志（LWW）承载游戏级 `reset_minute`；旧表的 `servers.reset_minute` 列原样留存但不再读取，也不再提供修改入口，后续有真实需要可重新加回。
- **修订理由**：用户反馈「这个时间设置应该加在每个游戏后面，每个游戏可以单独分别设置每日奖励刷新时间，这样才符合实际情况」。原「全局默认 + 继承 + 区服覆盖」的分层不符合这个实际用法。
- **原结论（已被取代，留作历史）**：重置时间默认在游戏级设置，所有区服继承；允许某个区服单独覆盖。原理由：国服与国际服等重置时刻可能不同；第 6 条已区分区服，按区服覆盖即可，不要求用户每个区服都填。

### 14. 手机不依赖电脑在线
- **结论**：Q14 选 A。手机保留一份完整、可独立使用的清单和当天记录。电脑关机、手机不在同一局域网时，仍能查看、手动确认、记录启动；之后连上可互通的网络时自动合并。设备不同步时不是只能占位。
- **理由**：用户手机上游戏更多，不应让电脑开机变成玩手机游戏的前置条件。
- **同步规则方向**：手动确认取最后一次操作的结果（要能撤回误勾）；启动记录只追加，两端不互删、不互相覆盖。
- **相关决定**：流量与校园网不能默认直接连通的情况由第 18 条处理：不要求实时同步；私有组网只作可选强化。

### 15. 主动通知默认关闭，由用户开启并设时间
- **结论**：Q15 选 C 并补充：第一版要做出主动通知功能（按 Q15 的 A 方案：Android 系统通知，Windows 可弹托盘通知；每天汇总；时间和是否重复提醒可设），但默认不主动通知，必须由用户亲自开启并设提醒时间后才发送。
- **理由**：用户既不想被默认打扰，又需要主动提醒的能力；设置权归用户。

### 16. 昨日可补记，但保留原状态
- **结论**：Q16 选 B。过了游戏当天的重置时间后，可把昨天某账号的「每日奖励已领完」往回补记；记录必须明确显示「补记」，不改写原来的未完成状态。
- **理由**：允许修正「实际领完，只是忘了点确认」的情况，也不把昨天的事冒充成今天的完成。

### 17. 电脑校园网 + 手机流量：默认不能直接实时同步（事实边界）
- **结论（事实判断）**：第 8 条的第一版本地同步要求两台设备能互相访问。流量卡和校园网通常属于不同网络，运营商一侧也不接受手机主动连入，默认不能直接同步；「同一个 Wi‑Fi」不是字面要求，例如手机热点让电脑加入也可用，但手机和电脑各走各的网络就不行。校园网还可能禁止设备互访。
- **在已选方案下的效果**：仍可各自独立使用（第 14 条），回到同一家庭 Wi‑Fi 后自动合并；**要手机用流量时立即同步，需要额外通道**——加密虚拟局域网（如 Tailscale；依赖第三方与校园网是否放行），或第一版就上云服务器。是否加、何时加见 Q17。

### 18. 同步的取舍：离线各自用是核心，随时同步作为可选增强
- **结论**：Q17 回答：A 作为核心，B 作为试通后再加的可选连接方式。第一版必须让电脑和手机在不能连通的时期各自正常使用，连通后再合并；不要求必须实时同屏。
- **结论**：C（第一版就上云服务器）不做。B（如 Tailscale 的加密私有组网）先实机试通，可以后再作为可选连接方式接入，不让核心功能依赖它；目前还没有试通。
- **理由**：用户接受离线各自使用；临时校园网 + 流量组合不改变核心可用性。额外通道会增加依赖和故障来源，先验证再采用。

## 第一版范围（据此拆功能）

### 两个客户端，同一个账号清单
- **Windows 端**：扫描安装目录 / 启动器找到候选游戏；记录哪些游戏启动过；看到全部游戏→区服→账号，手动确认每日奖励；可显示托盘通知（需用户开启）。
- **Android 端**：自动发现手机上的游戏；通过「使用情况访问」取得启动记录；离线可看完整清单并手动确认；发出系统通知（需用户开启）。
- **同一账号一条逻辑状态**：设备只影响启动记录来自哪里；不按 Windows / Android 拆成两份完成状态。
- **不含**：自动识别登录账号、自动判断奖励是否领完、第一版的在线注册服务或云同步。

### 每天的状态
- 对象：游戏 → 区服 → 账号。
- 每天每账号只有一个确认项：「每日奖励已领完」。
- 程序看到游戏启动时，只能显示游戏级的「有启动记录，还没确认」；**每个账号的「已确认」必须由用户手动点**。
- 日界线：按该游戏的重置时间（v1.1：仅游戏级，每款游戏独立保存，见第 13 条修订）。新建游戏默认 04:00；用户可在该游戏名称旁随时改。
- 补记：过了重置时间可给昨天标记「奖励已领完」，但明确是「补记」，原来的未完成记录保留。

### 通知
- 主动通知功能属于第一版，但**默认关闭**。
- 用户自行开启并设置提醒时间后，每天按列表发汇总（Android 系统通知；Windows 托盘通知）；可设置重复提醒。
- 不开启时只在打开清单时查看；第一版无需为未开启的用户弹提醒。

### 同步
- 手机保留完整副本，离线也能记录和确认；能连上时自动合并。
- 同步规则的设计建议（尚未定稿）：手动确认按最后一次操作确定，允许撤回误勾；启动记录只追加；补记与当天确认分开。实现时须处理两端同时改动、时钟偏差和删除/撤回；不能简单整库覆盖。
- 不提供第一版的公开在线服务；加密私有组网可后加。第一版数据只在你自己的 Windows、Android 上。

## 待确认的问题

- 技术栈与实现方案：已选定，见下方「技术选型（已确认）」。
- 实机验证项：手机型号 / Android 版本上「使用情况访问」能否稳定记录启动、「允许通知」与厂商省电策略的影响；使用前需要用户亲自授权。尚未验证，不能许诺对所有机型可靠。
- 自动识别依赖游戏清单的来源与维护方式（Windows 安装目录、启动器清单、Android 包名），无法保证覆盖全部游戏，手动添加必须保留。
- 可调默认值：新建游戏的默认重置时间 04:00（v1.1 起每款游戏独立保存自己的刷新时间，无全局设置）、默认提醒时间与重复频率，均不阻塞需求定稿。

## 下一步（需求已够定稿，尚未开始重要执行）

1. 以本文件作为第一版的需求基线，先做技术选型和一小份实现顺序。
2. 第一版按此拆分先后实现：数据模型与每日计算（纯规则和测试）→ Windows / Android 各自的游戏识别、启动记录和手动确认 → 同步与冲突处理 → 通知设置 → 真机实测。
3. B（私有组网）在核心流程完成后单独试通，不进入「必须可用」的验收条件。

## 技术选型（已确认）

### 用户确认（2026-12-26）
- **结论**：用户确认「按方案 A 开始 M0–M1」，并说明没有程序开发基础。
- **要求**：之后每个版本、每一次改动都存档，能用 Git 或 DSH 插件方便撤销。采用本地 Git 提交 + 标签，另保留 DSH 配置快照。
- **理由**：用户授权按推荐栈开始前两个里程碑，不需要用户自己会开发或运行命令。

### 方案 A（选定）：Flutter + Dart 共用界面，平台层只有薄适配
- **技术栈**：Flutter stable（调研时 3.50.4）与 Dart、SQLite + drift；flutter_local_notifications 做平台提醒；tray_manager、window_manager、launch_at_startup 处理 Windows 托盘/窗口/自启；Android 用 Kotlin 调 PackageManager、UsageStatsManager；Windows 用 Win32 查进程；Dart 内实现同步协议。
- **为什么适合**：Windows 与 Android 都是稳定支持目标；界面、每日规则、数据库、同步共用一份 Dart 代码，平台特有能力占比小。Windows 通知插件的 ScheduledToastNotification 路线已有社区维护的正式版实现。
- **开发难度 / 维护成本**：中等。需要 Flutter、Android SDK/Android Studio、JDK 17+、Visual Studio 的 C++ 桌面开发工作负载。通知插件版本间存在破坏性变更，需锁定依赖并做实机验证。
- **目标地区能否顺利使用**：本地离线可用，不依赖云服务或 Google 服务；自用侧载可行。同步仍受校园网/流量互通限制。
- **自己管理**：无服务器、无云密钥；设备上的配对密钥和证书；Android 特殊权限、通知和自启由用户开启；小型游戏识别表。
- **主要风险**：厂商省电策略；QUERY_ALL_PACKAGES 的商店政策（自用侧载不受影响）；Windows 完全退出托盘后漏记启动；桌面通知插件仍需真机实测。

### 备选方案 B：Kotlin Multiplatform + Compose Multiplatform
- **结论**：不选。Android 与 Windows/JVM 桌面均为官方稳定目标，托盘 API 官方提供，但 Windows 后台提醒、进程和图标等外围能力要自行补更多原生代码；用户没有 Kotlin 先验优势。
- **调研事实**：CMP 1.13.0；Android/JVM 桌面 stable；jpackage 自带运行时生成 MSI/EXE；Windows/Linux 只能本机打包。

### 决策依据与来源（调研日 2026-12-26）
- Flutter 平台支持：https://docs.flutter.dev/reference/supported-platforms
- Flutter Windows 环境：https://docs.flutter.dev/platform-integration/windows/setup
- Windows 定时通知：https://learn.microsoft.com/en-us/windows/apps/design/shell/tiles-and-notifications/scheduled-toast
- Android UsageStatsManager：https://developer.android.com/reference/android/app/usage/UsageStatsManager
- CMP 平台：https://kotlinlang.org/docs/multiplatform/supported-platforms.html
- CMP 托盘：https://kotlinlang.org/docs/multiplatform/compose-desktop-tray.html

### M0–M1 的边界（选型时向用户展示）
- **M0**：环境、真机风险样机（Android 使用情况访问/通知/互通在真实手机验证；本次先完成可执行的 Windows 环境与样机）。
- **M1**：每日规则、SQLite 操作日志、离线手动清单闭环；先完成可在电脑独立运行的实现，再进入 M2 识别与启动记录、M3 同步、M4 通知、M5 双端打包。
- **默认值**：新建游戏默认重置 04:00（v1.1 起改为每款游戏自己保存，可随时在该游戏名称旁修改）；提醒首日默认 21:00（功能默认关闭）；这些默认值可改。
- **同步规则定稿方向**：确认/撤回、补记以操作日志的混合逻辑时钟最后写入胜出，平局按设备 ID；启动记录只做并集；删除用墓碑并优先；实体字段逐字段 LWW。详见 docs/m1-delivery.md。

## 需求修订 v1.1（2026-12-26 晚，M1 交付后）

- **用户反馈原话**：「这个时间设置应该加在每个游戏后面，每个游戏可以单独分别设置每日奖励刷新时间，这样才符合实际情况。别的地方目前没发现问题。」
- **落地结果**（实现细节与验证见 `docs/m1.1-delivery.md`）：
  1. 今日清单里，每款游戏的名称旁有自己独立的刷新时间按钮（`每日 04:00 刷新`），桌面端在选中游戏卡头，窄窗口/手机式布局在游戏卡头。点开可改这一款游戏的时间，其他游戏不受影响。
  2. 左侧游戏列表的每一项、选中游戏卡头、窄窗口/手机式的游戏卡头，都会显示该游戏自己的刷新时间与「下次刷新」；添加游戏时就可以选定刷新时间（默认 04:00），编辑区服/账号弹窗顶部的游戏行也可以改。
  3. 设置页删除「每日重置时间」整块（含全局时间、下次重置预览）；改为一行提示：刷新时间在「今日清单」里每款游戏名称旁单独设置。
  4. 数据层每款游戏保存自己的 `reset_minute`，去掉了全局默认和区服覆盖的计算；旧数据会自动迁移（`user_version` 1 → 2）：原来实际生效的时间（游戏自己的时间，否则原全局默认 04:00；未设置过则为 04:00）固化为该游戏自己的时间并写入字段操作日志，旧全局设置键删除。旧区服级覆盖值不再生效；已确认的历史记录不重算。
- **未变部分**：每日确认/撤回、补记、离线使用、数据模型与同步合并方向、里程碑顺序均不变。

## 实现记录 M2（2026-12-27，自动识别 + 启动记录）

> 实现细节、验证证据与边界见 `docs/m2-delivery.md`。以下只记落实需求时新增/确定的工程决定，不改变前面的需求结论。

1. **本机绑定是设备本地数据，不进同步。** 新增 `game_links` 表（`game_id`、`platform`、`kind`、`link_key`、`label`、`dictionary_id`、`icon_ref`、`linked_at`，唯一约束 `(platform, link_key)`），数据库 `user_version` 2 → 3。它只描述「这台设备上的哪个程序/包属于哪款游戏」，M3 同步游戏、区服、账号和确认记录时不传这张表；`icon_ref` 已作为游戏字段写入操作日志（沿用 M1 决定），跨设备图标的处理留到 M3/M5。
2. **Windows 自动发现来源：快捷方式（开始菜单/桌面）、注册表卸载项、Steam 库。** 只报字典里认识、且能在安装目录里找到主程序 exe 的候选；不做整盘目录遍历（慢且容易把启动器/工具当游戏）。找不到的用「选择程序… / 选择目录…」或手动输入游戏名兜底。系统查询用 Windows 自带的 PowerShell 5.1（注册表/快捷方式/系统对话框/图标/版本信息）+ `dart:ffi` 调 kernel32（只读进程快照），不引入 Flutter 插件。
3. **最小字典 12 款，先以 exe 为准。** 内置 原神、崩坏：星穹铁道、绝区零、崩坏3、鸣潮、蓝色星原：旅谣、明日方舟：终末地、尘白禁区、战双帕弥什、胜利女神：妮姬、重返未来：1999、赛马娘。名称/目录只在「整体匹配或带常见后缀（Game/Launcher/快捷方式等）」时命中；最终绑定主程序 exe 的完整路径，所以辅助工具同名不会被当成游戏。词典没收录的游戏仍可识别名字（文件描述/目录名）并手动纳入。
4. **Android 发现不申请 `QUERY_ALL_PACKAGES`。** Manifest 用 `<queries>` 声明 MAIN/LAUNCHER 查询，列出桌面有启动入口的应用，Dart 侧只保留系统标为游戏或名称命中二游词典的应用；用系统 PackageManager 取图标/名称，用 `UsageStatsManager.queryEvents` 读取前台事件（连续同包合并）。需要用户在系统设置里亲自开启 `PACKAGE_USAGE_STATS`（使用情况访问）；App 只展示入口并检查 AppOps 状态，不能代用户授权。**此能力尚未在 Android 真机/模拟器上运行过**（见交付说明）。
5. **启动记录按游戏级、只追加、幂等。** 只有本机已绑定且未删除的游戏才产生启动事实；事件 ID：Windows `win:<deviceId>:<pid>:<进程创建时间毫秒>`（创建时间取不到时为空串），Android `android:<deviceId>:<包名>:<事件时间戳毫秒>`；同一进程/同一事件反复采集不会重复。只给「今天有启动 · 尚未确认」的提示，不写确认操作、不改账号状态。
6. **启动跟踪默认关闭，由用户开启。** 设置项 `tracking_enabled`（缺省关）。Windows 开启后在本应用打开期间约每 5 秒看一次进程；Android 开启后先检查/引导使用情况访问授权，应用运行期间约每 20 秒并在回到前台时补采一次（游标存 `android_usage_cursor_ms`，默认从当天本地 0 点起）。应用完全退出或系统杀后台时不采集；概率性漏记在下一里程碑（托盘/后台/通知，M4）处理。M2 没有改 M1 的同步边界。
7. **启动时不会自动把候选加入清单。** 扫描只出现在「发现本机游戏」对话框里，每个候选由用户点「纳入清单」后才新建游戏（默认区服「默认区服」/账号「主账号」/刷新时间 04:00）并绑定、复制图标。已在清单里的候选显示「已在清单」。
8. **验证环境边界（如实）。** Windows：真机扫描、真机进程启动记录（系统 ping.exe 代替游戏）、真实 Release 启动 + 复制库 v3 迁移均已验证；未实际启动任何真实游戏。Android：Kotlin 编译进 debug APK 成功、Dart 侧由注入假实现的测试覆盖；没有真机或模拟器，使用情况访问的实际行为与厂商后台限制未验证。M3 同步、M4 通知/托盘/自启、M5 双端正式打包尚未开始。

## 需求修订 M2-1（2026-12-27 上午，用户真机试用 M2 后）

> 用户反馈原话要点：①「今天有启动」应该标在游戏附近，不要加在「尚未确认」前面（账号多时每个账号都写一遍难受），文本改成「今天启动过」；② 加日历，要有年月日，可以分别查看每天的「今日二游」界面，用红色和绿色区分「有遗漏」和「当天全部完成」，以后补记上也算全完成；③ Android 游戏识别很不全，只识别出原神，云游戏怎么办（可以加图片识别游戏：上传截图获取游戏名和图标），添加游戏界面最后要能让用户选择本机已安装的应用，防止游戏只被识别成应用；④ Windows 添加游戏要能指定文件路径，再精准识别。实现细节、验证与边界见 `docs/m2-1-delivery.md`。
>
> 命名：本批交付时曾按「M3 修订」记录，用户试用后要求修订版本统一用 M2-1 / M2-2 编号，以免和原计划的 M3 多设备同步混淆；本记录已更正为 M2-1，原 M3 称呼不再使用。
>
> **后续变化**：本节关于 Android 截图识别与图标裁剪的第 4、5 条，已由 M2-2 按用户要求撤销（代码、ML Kit 依赖与测试均已删除）；保留原文作为 M2-1 当时的历史记录，当前有效状态见「需求修订 M2-2」。

1. **启动提示改为游戏级，文案「今天启动过」。** 用 `LaunchHint` 挂在游戏名旁（左侧游戏列表、窄屏切换条、选中游戏卡头部），同一款游戏不管几个账号只提示一处；账号状态只表达「尚未确认 / 今日已领完 / 已补记」。判断仍是 `hasLaunchInWindow(game.id, 当天, 该游戏的 resetMinute)`，不写确认、不按账号区分。它覆盖 M2 实现记录第 5 条中「今天有启动 · 尚未确认」这一句。
2. **日历独立成页，按每款游戏自己的游戏日汇总。** 入口在宽屏侧栏和窄屏顶栏（「日历」）。自然月、周一起始；可切换年、月并「回到今天」。每天每款游戏按自己的刷新时刻得到游戏日窗口，**窗口结束前已创建的账号**才计入这一天（用 `accounts.created_at`，老数据没有创建时间则计入），所以今天新加的游戏/账号不会把过去算成有遗漏。**涂色规则**：未来日期、没有计入账号的日子不涂色；计入账号全部完成（亲手确认或补记）→ 绿；至少一个计入账号未完成 → 红。颜色不落库，每次由确认/补记操作日志现算；删除的游戏或账号不再计入，撤回补记/撤回确认后颜色随之恢复。
3. **可以在日历里任选过去某天补记或撤回。** 点日历的某一天，下方按游戏 / 区服 / 账号列出当天状态。今天走原来的「每日奖励已领完 / 撤回」；过去未完成可「补记已领完」，已补记可「撤回补记」，历史上亲手确认过的可「撤回确认」；未来日期不可操作。补记仍只追加 `makeup_ops`、不覆盖原确认记录，所以补记后该天变绿、撤回后恢复红。今日页原有的「给昨天补记」保留。**数据模型没有变化**（仍 `user_version = 3`、无新表）。
4. **Android 识别补齐 + 全部应用选择 + 截图识别。** 内置词典由 12 条扩到 31 条（新增明日方舟、泰拉瑞亚、金铲铲之战、白云之城、挺进地牢、少女前线2、蔚蓝档案、无期迷途、白荆回廊、归龙潮、异环、二重螺旋、物华弥新、雷索纳斯、阴阳师、碧蓝航线、公主连结Re:Dive、坎公骑冠剑等）；名称匹配容忍「云· / 云」前缀，云游戏与本地同款归到同一款，启动记录也归到这款游戏。截图 OCR 使用宽松包含匹配（英文按完整单词、至少 4 个字母；同款多处命中取别名最长或位置更靠上的一处）。发现对话框的扫描仍只列「系统标为游戏或名称命中词典」的已安装应用，但「添加游戏」另有「选择本机已安装的应用…」，列出**全部**有桌面入口的应用（不要求系统标成游戏），选中后填名称/图标，保存时绑定包名，以后该应用的启动可被记录。
5. **Android 截图识别完全离线、只作填表辅助。** 系统图片选择器选图后复制到应用缓存 → 端侧 ML Kit 中文文字识别（`com.google.mlkit:text-recognition-chinese:16.0.1`，模型随 APK 内置，不联网、不上传截图）→ 在文字行里做词典宽松匹配，给出名称候选 → 默认在命中文字正上方取与文字同宽的方形区域作图标，可拖动/调整裁剪框 → 「使用这个结果」把名称和图标带回「添加游戏」表单，**仍要用户亲手点「添加游戏」才保存**。新加游戏的图标写 `icons/games/<hash>.png` 并在游戏没有图标时记一条 `game.icon_ref` 字段操作；认不出词典也可以用裁剪图标并手填名称。
6. **使用情况访问的包名白名单与合并修正。** 应用把当前已绑定的 Android 包名传给原生 `usageEvents`，原生只回传白名单内的前台事件；并修正「游戏 → 回到本应用 → 同一游戏」被误合并成一次启动的问题（先更新上一个包名再跳过本应用）。授权位置、`tracking_enabled` 默认关闭、约 20 秒轮询与回到前台补采均不变。
7. **Windows 添加游戏支持指定路径精准识别。** 「添加游戏」对话框增加「用本机程序精准识别（可选）」：可粘贴 `.exe` 或安装目录完整路径、点「浏览程序…」「浏览目录…」或「识别这个路径」，复用本机识别（词典 / 程序名 / 目录名 / 文件描述 / 程序图标）。认出时预填名称和图标，保存时写 `game_links`（绑定启动记录并复制图标）；认不出时明确提示「可以照常手动填写名称添加；只是不会绑定启动记录」。原「发现本机游戏」里的手动选程序/目录入口保留。不新增 Flutter 插件，沿用 PowerShell + FFI。
8. **验证与边界（如实）。** Dart 侧 `flutter analyze` 无问题、50 个测试全过（含日历补记/撤回/新账号不追溯、截图匹配、真实 PNG 裁剪、假平台下的安装应用选择、截图识别流程、Windows 路径识别与绑定）；Windows 与 Android release 构建成功，APK 内含 ML Kit 中文模型与 OCR 原生库。**Android 没有在真机或模拟器上运行过**：使用情况访问、全部应用列表、截图 OCR 与裁剪的实际效果（尤其云游戏截图）未真机验证；Windows 新界面没有截图目检（CUA 仍无访问授权），由 widget 测试覆盖。原计划的 M3 多设备同步尚未开始。

## 需求修订 M2-2（2026-12-27，用户真机试用 M2-1 后）

> 用户反馈原话要点：①「浏览程序…」选不到 `.exe`，实测和浏览目录一样只能选文件夹，要实现能选到 `.exe`；② 手动定位添加过的游戏要保存到「发现本机游戏」里；③ 今日清单里的游戏要能自定义游戏名和游戏图标；④ 手机上把截图识别图片的功能删掉，保留添加应用功能就够了；⑤ 版本别命名成 M3，用 M2-1、M2-2 这种，免得后面做 M3 时搞混。实现细节、验证与边界见 `docs/m2-2-delivery.md`。

1. **修订版本命名 M2-1 / M2-2，不占用 M3。** 上一批用户修订改称 M2-1（提交、标签 `v1.3-m2-1-calendar`、快照备注与交付文档同步更正；原代码树不变），本批称 M2-2（标签 `v1.4-m2-2-custom`）。原计划 M3 多设备同步、M4 通知/托盘/自启、M5 双端打包的编号与范围不变，仍都未开始。
2. **「浏览程序…」真的只选 `.exe`。** 根因是 Windows 选择对话框的 PowerShell 脚本里 `$program` 从未被赋值，导致程序选择与目录选择都走了文件夹分支。改为把选择模式（`program` / `directory` / `image`）经环境变量传给脚本：`program` 用 OpenFileDialog（标题「选择游戏主程序（.exe）」，过滤 `*.exe`）；`directory` 用 FolderBrowserDialog；`image` 用 OpenFileDialog 图片过滤（标题「选择游戏图标图片」）。取消返回 null。已用枚举真实窗口的方式验证三种对话框标题与取消返回（见 m2-2 交付文档）。
3. **手动定位添加过的游戏留档到「发现本机游戏」。** `linkGame` 除了绑定关系，还把 `label`（Windows 存所选/识别到的程序或目录显示路径，Android 存包名）和 `icon_ref`（已复制进应用目录的图标相对路径，可为空）写进 `game_links`；「发现本机游戏」通过 `_withSavedLinks` 把这些本机绑定补进候选列表：扫描结果（含同游戏的其它已绑定 key）还没覆盖到的绑定才补，Windows 来源标「手动定位」、Android 来源标「已选应用」（按平台给来源标签，不按 `kind` 区分），`candidateGameId` 能认出它们属于已纳入的游戏并显示「已在清单」，不会重复纳入。手动定位仍然只在用户点「纳入清单」/「添加游戏」后才成为游戏；绑定是设备本地数据，不进 M3 同步。
4. **游戏中可自定义名称与图标。** 选中游戏卡上的按钮由「编辑区服 / 账号」改为「编辑游戏」：弹窗里可直接改游戏名称并「保存名称」（写一条 `game.name` 字段操作，走既有 LWW 日志；空名被拦；改名不动确认历史）；「更换图标…」从本机选图片（Windows 的 OpenFileDialog 图片过滤 / Android 的系统选择器，≤ 3MB），`setGameIconFromFile` 先用 `instantiateImageCodec(targetWidth: 256)` 真解码校验一次（不是图片就报错，不写坏图标），再把原始图片字节存到 `icons/games/<hash>.png` 并写 `game.icon_ref` 字段操作；「恢复自动图标」由 `restoreAutoGameIcon` 找该游戏第一条带 `icon_ref` 的 `game_links` 记录并把那个引用写回 `game.icon_ref`，没有绑定图标就写空值、显示默认占位图标。名称与图标在今日清单、窄屏切换条、左侧游戏卡、日历游戏头像与发现列表里统一走 `GameAvatar` / `iconFileFor`。
5. **删除 Android 截图识别与图标裁剪，保留全部应用选择。** 删除 `screenshot_dialog.dart`、`screenshot_match.dart`、`icon_crop.dart`；移除 ML Kit 中文 OCR 依赖（`build.gradle.kts`）、MainActivity 的 `recognizeText` / `pickImage`（含 OCR 选图缓存）与像素级裁剪代码；移除 Dart 侧 `OcrResult` / `OcrTextLine` / `pickImage` / `recognizeText` / `icon_crop` 及词典的宽松匹配辅助；`m2_1_test.dart` 删除 OCR / 裁剪 / 截图流程测试（剩 5 个），`m2_widget_test.dart` 的假平台同步精简。仍然保留：「添加游戏」里的「选择本机已安装的应用…」（列出全部有桌面入口的应用，可搜索，选后回填名称/图标并绑定包名）、Android 游戏发现（系统标为游戏或名称命中二游词典，含「云·」前缀归并）、Windows 路径识别。图标自定义改由本机图片 + `icons/games/` 完成，不再用截图裁剪。
6. **数据模型不变，仍 `user_version = 3`、无新表、无迁移。** 自定义名称与图标复用既有 `field_set_ops` 日志（`game.name` / `game.icon_ref`）；`game_links` 的 `label`、`icon_ref` 列在 M2 建表时已存在，本批只是开始写入值。`setGameIcon` 为新增的 LocalStore 小方法（额外同步 `games.icon_ref` 列）；`setGameIconIfEmpty` 保留。
7. **测试与验证（如实）。** `flutter analyze --no-pub` 无问题；`flutter test --no-pub` 50 个测试全过（core_test 19、widget_test 5、m2_data_test 13、m2_1_test 5、m2_2_test 4、m2_widget_test 3、m2_windows_live_test 1）。Windows 与 Android release 构建成功；APK 从 87,229,799 字节降到 55,083,437 字节，产物中已无 ML Kit / OCR / 裁剪相关条目与文案，新文案（保存名称、更换图标、恢复自动图标、手动定位、已选应用、今天启动过等）在三 ABI 的 libapp.so 与 Windows app.so 中可见；Windows Release 以真实库副本冒烟通过（未动真库）；用真实窗口枚举确认三个系统选择对话框。Android 端到端仍未在真机验证（无设备/模拟器），Windows 新界面也没有截图目检（CUA 无授权），由 widget 测试与真实对话框探针覆盖。

## 需求修订 M2-3（2026-12-27，用户真机试用 M2-2 后）

> 用户反馈原话要点：①「把主界面的补记功能改为点一下跳转日历界面，让用户自己去日历界面给前面的哪天补记，说明改为『哪天领完忘了记？点击跳转日历界面补记』」；②「发现本机游戏里这个添加游戏功能删掉，改为指引用户自己去点主页面右上角的添加游戏」。实现细节、验证与边界见 `docs/m2-3-delivery.md`。

1. **今日页补记入口只负责跳转日历。** 账号卡底部固定显示「哪天领完忘了记？点击跳转日历界面补记」，点一下切到日历页（默认本月并选中今天），由用户自己选日期补记；「没领完 / 补记」弹窗第三条改为「之前有哪天领完忘了记」、主按钮改为「去日历界面补记」，关闭弹窗后切到日历，不再直接写补记。删除「给昨天补记」弹窗与「昨天没来得及确认？补记」入口；原有「昨天已完成 / 昨日已补记 + 撤回补记 / 昨日已撤回补记」提示仍保留。补记仍只追加 `makeup_ops`、可撤回，日历涂色规则不变。
2. **「发现本机游戏」不再提供添加游戏入口，改为指引回主页面。** 去掉对话框底部的「手动输入游戏名」按钮，操作区只留「完成」；说明文字下新增指引：Windows「要手动添加游戏？请回到主页面，点右上角的『添加游戏』：可以手动输入名称，也可以指定程序或目录来识别。」Android「要手动添加游戏？请回到主页面，点右上角的『+』（添加游戏）：可以输入游戏名称，或从本机全部已安装应用里选择。」列表为空、选程序/目录失败等提示也改为指向主页面右上角「添加游戏」。选程序/目录识别、候选列表与「纳入清单」、记录本机游戏启动开关均不变。设置页「自动识别与启动记录」卡片里相邻的「手动输入游戏名」快捷按钮一并移除（`SettingsPage.onOpenManualAdd` 删除）：手动添加游戏统一只从主页面右上角「添加游戏」进入。
3. **版本号与范围。** 本批修订称 **M2-3**（实现提交 `c7d1ad4`，标签 `v1.5-m2-3-calendar-link`，DSH 手动快照 `20261227-112301-4414`）。数据库仍 `user_version = 3`、`schema_version = 3`，无新表、无迁移；未改 `LocalStore` / `AppController` / 平台层。M3 多设备同步、M4 通知/托盘/后台/自启、M5 双端正式打包仍未开始。
4. **验证（如实）。** `flutter analyze --no-pub` 无问题；`flutter test --no-pub` 50 个测试全过（重写「今日页补记入口只跳日历、在日历补记后可撤回」与「发现对话框无添加游戏入口、点主页面右上角添加」两个用例）；Windows 与 Android release 构建成功；产物字符串核对通过（新文案存在，给昨天补记、确认补记、昨天没来得及确认？补记、手动输入游戏名等旧文案不存在）；APK 55,083,437 字节，SHA-256 `2456A1F5…`；Windows `data/app.so` SHA-256 `12440506…`；Windows Release 用真实库副本冒烟通过（未动真库）。Android 的「+」指引文案没有真机目检；Windows 新界面没有截图目检（CUA 无授权），由 widget 测试覆盖。

## 需求修订 M2-4（2026-12-27，用户真机试用 M2-3 后）

> 用户反馈原话要点：①「这个发现本机游戏里的选游戏功能怎么还在？」②「第二张图你不觉得很重复吗？为什么又有昨日已补记又有两个跳转日历界面的补记功能，把昨日已补记（或者昨日已撤回补记）这个提醒删了，两个补记按钮只留一个，主界面干净一点，具体补记去日历页面管理就可以了」。实现细节、验证与边界见 `docs/m2-4-delivery.md`。

1. **今日页账号卡只剩一个补记入口。** 删除「没领完 / 补记」按钮与其说明弹窗（`_HowToDialog`），删除卡片底部 `_Footline` 里的全部昨日提示（「昨天已完成」「昨日已补记」+「撤回补记」「昨日已撤回补记」），只留绿色链接「哪天领完忘了记？点击跳转日历界面补记」→ 切到日历页（默认本月并选中今天）。补记与撤回补记只在日历页里操作；今天之前确认过又撤回时仍显示「今天之前确认过，现已撤回；重新确认即可。」。操作区只保留「每日奖励已领完」/「撤回」；状态胶囊与「今天启动过」不变。补记规则、日历涂色规则、数据模型均未改。
2. **「发现本机游戏」只负责发现与纳入。** 删除 Windows 的「没找到？手动选择程序或目录」整块（「选择程序…」「选择目录…」按钮、识别提示与 `_pick` / `_manual` / `_picking` / `_pickError`）；候选只来自扫描结果，操作只有每条的「纳入清单」/「已在清单」与底部「完成」。M2-2 留下的历史手动定位绑定（来源「手动定位」、已在清单）仍会显示；手动添加、指定程序或目录识别、Android 选择本机应用统一只在主页面右上角「添加游戏」弹窗里。空列表提示同步精简；设置页「关于」版本与说明文字改为 M2-4。
3. **版本号与范围。** 本批称 **M2-4**（实现提交 `9515747`，标签 `v1.6-m2-4-cleanup`，DSH 手动快照 `20261227-113708-b89b`）；`user_version = 3`、`schema_version = 3`，无新表、无迁移；未改 `LocalStore` / `AppController` / 平台层。M3 多设备同步、M4 通知/托盘/后台/自启、M5 双端正式打包仍未开始。
4. **验证与边界（如实）。** `flutter analyze --no-pub` 无问题；`flutter test --no-pub` 50 个全过（重写今日页唯一补记入口与发现对话框两个用例，断言精确到标签，避免把操作后的状态提示误判为入口）。Windows 与 Android release 构建成功；APK 55,066,929 字节 SHA-256 `F4AF5E96…`，Windows `data/app.so` 6,144,984 字节 SHA-256 `372A792C…`；产物字符串核对新文案齐全、旧文案 0 命中；aapt2 确认 `PACKAGE_USAGE_STATS`、`每日二游`、`MainActivity`；Windows Release 用真实库的只读在线备份副本冒烟通过（进程响应、正常退出、库 integrity ok / 仍 v3，未动真库）。Windows 新界面没有截图目检（CUA 无授权），Android 没有真机或模拟器，本轮仅编译与产物核对；今日页不再解释「没玩 / 没领完」等三种情形（随说明弹窗删除），昨日完成记录只在日历查看。用户当时开着的旧窗口需关闭重开才会用上这次的新构建。

## 实现记录 M3：多设备同步（2026-12-27 中午）

> 用户原话：「M2验收完毕，开始实现M3。注意非必要不要改动已有的功能」。实现细节、验证与边界见 `docs/m3-delivery.md`。

1. **范围与默认关闭。** 按第一版基线与 `docs/m1-delivery.md` 定下的同步方向，M3 只做「同一局域网（Wi‑Fi / 热点）内配对 + 双向增量合并」：每台设备都保存完整本地副本、离线照常可用；「设置 → 多设备同步」开关**默认关闭**，开启后才监听端口并向局域网广播；只接受用 6 位一次性配对码亲手配对过的设备。配对后每约 20 秒自动同步一轮（应用回到前台也会触发，Android/Windows 同一入口 `onAppResumed`），也可以「立即同步」或「立即同步全部」。**不提供**公开在线服务、账号或云端中转；不做跨网穿透/私有组网（TURN、加密组网仍只是以后可选的实验方向）。
2. **数据模型：`user_version` 3 → 4，未改任何同步表结构。** 只新增设备本地的 `sync_peers` 表（device_id、name、platform、address、token、paired_at、last_synced_at、last_result，**不参与同步**）；`settings` 多一个 `sync_enabled` 键（`'1'`/`'0'`，无该键即关）。参与同步的仍是 8 张表白名单：`games / servers / accounts / confirm_ops / makeup_ops / field_set_ops / delete_ops / launch_facts`；`game_links`、`settings`、`meta`、`sync_peers`、图标文件本身不进白名单（图标只在被未删除游戏 `icon_ref` 引用且对端缺文件时随引用搬运）。确认、补记、删除的业务写入路径没有改。
3. **合并规则沿用 M1 读模型，不另造一套。** 确认按 `confirmWinner`、补记按 `makeupWinner`、实体字段按 `currentFieldValue`，都以 `(clock, deviceId, opId)` 最大者胜；导入后用 `observeClock` 推进 Lamport 时钟并重新应用实体字段与 `delete_ops` 墓碑（删除优先：任何一端删过，对端旧改名/确认不会复活它）；`launch_facts` 按事件 ID 只追加取并集。同步落库是单个事务、白名单列清洗后 `INSERT OR IGNORE`，天然幂等；父行不存在的子行跳过。**这就是 M1 已定的"变更集 + 字段级 LWW + 确认/补记按 op 时钟取胜 + 删除墓碑"落地，没有改变冲突语义。**
4. **配对与传输。** 纯 `dart:io`（不引插件、不增第三方包）：HTTP 服务默认端口 47821，占用时顺延最多 10 个；`POST /api/v1/pair` 用 6 位配对码（5 分钟、一次性、错 5 次作废、常量时间比较、不能和自己配对）换取 32 字节 hex 共享 token；`/api/v1/sync`、`/api/v1/push` 每次带 `x-dg-device` + `x-dg-token`，校验失败 401；`/api/v1/info` 无认证只返回协议/设备信息/端口。`/sync` 送 `have`（各表 id+clock）与 `needIcons`，对端返回自己缺的行、自己需要的 id 与所需图标；`/push` 推回对端缺的行与图标；拉取循环最多 2 轮以补齐"新行引用了没拉过的图标"。图标引用限 `icons/games/<16位hex>.png`、PNG 头、≤3MB、不覆盖对端已有同名文件。UDP 47820 广播（3 秒一次、15 秒过期）只用于「搜索附近设备」填地址；广播失败会静默降级为「本机地址 + 配对码」手动填。Android 清单新增 `INTERNET` 与 `usesCleartextTraffic=true`（局域网 http 必需）。**明文 HTTP、不加密**，靠配对码+token 挡住未配对设备；界面规则卡与说明均提示只用可信 Wi‑Fi、不要连公共 Wi‑Fi、跨网络不可达。
5. **界面（既有页面尽量不动）。** 新增 `SyncPage`（设备改名、开关、本机地址、生成/重新生成配对码、已配对设备列表与「立即同步/解除配对/立即同步全部」、添加设备对话框含「搜索附近设备」+ 手动地址/6 位码、7 条规则说明）；「设置」页新增「多设备同步」摘要卡与「打开设备同步」；「关于」版本行改为 M3 并补一条说明；侧栏/设置底部离线说明由「所有记录只保存在这台设备上。」改为「记录优先存在本机；设备同步默认关闭。」；既有今日清单、日历、补记、发现、添加游戏、启动提示、自定义名称图标的行为未改。
6. **验证（如实）。** `flutter analyze --no-pub` 无问题；`flutter test --no-pub` **61 个全过**：原有 50 个保持通过（其中 `core_test.dart`、`m2_data_test.dart` 仅把迁移版本断言从 3 改为 4），新增 `m3_sync_test.dart` 9 个（真实回环 HTTP `SyncEngine` + 真实 SQLite：地址解析、v4 迁移、导入幂等与时钟推进、确认/撤回冲突收敛、同字段改名冲突、删除优先、图标校验、配对→双向同步→错误码/篡改 token 拒绝、并发改名收敛）与 `m3_widget_test.dart` 2 个（设置/同步页/添加设备对话框）。曾把 UDP 发现写成并行测试，单跑过、全量时与另一引擎争 47820 端口导致偶发失败，故未保留为自动化用例，改为一次性探针验证两引擎互见后删除。**没有在 Windows↔Android 真机之间实际配对同步过一次**（无 Android 设备/模拟器；Windows 无 CUA 截图授权）：Windows 只做 Release 副本+真实库在线备份的冒烟（启动、默认关闭时监听端口 0、正常退出、库 v3→v4 多出空 `sync_peers`、业务表行数不变、真库 sha256 未变）；Android 仅编译与 APK 产物检查。
7. **构建与存档。** Windows release 27.7 s、Android release 33.8 s（APK 56,608,185 字节，SHA-256 `8444830E…A614`；Windows `data/app.so` 6,652,888 字节，SHA-256 `1BF03603…44BC`）；两个平台 `app.so`/三 ABI `libapp.so` 均含 M3 新文案且旧 M2-4 文案 0 命中；aapt2 确认 `INTERNET`、`PACKAGE_USAGE_STATS`、`usesCleartextTraffic=true`、label 每日二游。实现提交 `2430a03`（`4b45374` 的 amend，补修同步页规则文案：关闭同步页并不停引擎 → 「关闭应用或关闭开关后停止」），tag `v1.7-m3-sync` 指向 `2430a03`；DSH 手动快照 `20261227-121530-15df`（旧中间快照 `20261227-121227-efb7` 已标 superseded）；桌面 APK `DailyGacha-M3-release.apk` 已更新为最终构建，桌面保留 `DailyGacha-M2-4-release.apk`。回滚提示：本地库已是 v4，回滚旧应用前先备份 `%APPDATA%\DailyGacha`。M4 通知/托盘/后台/自启、M5 双端正式打包仍未开始。

## 需求修订 M3-1（2026-12-27 中午，用户真机试用 M3 后）

> 用户反馈原话（三点）：「1.设备同步单独做一个页面出来，别放在设置里。 2.Windows端这个离线可用提醒可以收纳起来，左下角可以显示当前是否在线以及是否有设备连接 3.手机端在今日界面右上角那个+按钮删掉，添加游戏已经有单独的按钮了，右上角那个重复了，注意手机上发现本机游戏里的提示也要改，别忘了」。实现细节、验证与边界见 `docs/m3-1-delivery.md`。

1. **修订编号 M3-1，只动导航承载、状态展示与发现提示。** M3 的同步开关（默认关闭）、配对码/token、20 秒轮询、增量合并与冲突规则、局域网明文/无云端的边界都不变；今日确认/撤回、日历补记、发现、添加、启动提示、自定义名称图标也不变。
2. **设备同步独立成页。** 不再从「设置」进：主导航加一项「设备同步」（宽屏侧栏顺序 今日清单 / 日历 / 设备同步 / 设置；窄屏顶栏 今日 / 日历 / 同步 / 设置），由外壳的路由（`section == 3`）直接渲染 `SyncPage(embedded: true)`——`SyncPage` 不再套自己的 AppBar/返回箭头。设置页删掉「多设备同步」摘要卡与「打开设备同步」按钮（不再引用 `sync_page.dart`），底部说明与「关于」同步条目改指「设备同步」页，「关于」版本行改 M3-1；其余设置内容不动。
3. **Windows 左下角状态卡默认收起，只报在线与连接。** `_SideRail` 底部不再是常驻的「离线可用」便签，而是可点的状态卡：收起时只有状态圆点 + 「在线 / 离线」+ 一行状态 + 展开箭头；点一下才展开原来的「离线可用」与「记录优先存在本机；设备同步默认关闭。」原文，再点收起（展开状态不持久化）。状态取值：同步关闭 → 离线 / 设备同步未开启；开关已开但未监听（启动中或 `syncStartError`）→ 离线 / 正在开启同步… 或 同步服务启动失败；监听中无近期同步 → 在线 / 暂无设备连接；监听中有 N 台近期同步过的已配对设备 → 在线 / 已连接 N 台设备。**在线** = `syncEnabled && syncRunning`；不表示外网可达或对方在线。
4. **「已连接」定义为最近 45 秒内有真实同步往来的已配对设备数。** 新增 `syncActiveWindow = 45s`、`SyncEngine._peerActivity`（进程内，不落库）与 `activePeerIds`、`_markPeerActive()`，以及 `AppController.syncConnectedDeviceCount`；在成功完成一轮 `_syncWithPeer`（作为主动方）或通过认证处理完 `/api/v1/sync`、`/api/v1/push`（作为被拉取方）后记录；`stop()` 与 `removePeer()` 清掉；从无到有时 `onChanged()` 刷新界面。它不是长连接、不是“配对过就算”，自动同步约 20 秒一轮，所以对方退出应用后最迟约一分钟内回到「暂无设备连接」。只显示在 Windows 宽屏左下角；手机没有侧栏状态卡。
5. **手机端去掉今日页顶栏的「+」并改发现提示。** `_TopBar` 移除 `onAdd` 与右上角 `+` IconButton，只保留品牌与四个文字标签（内边距收紧保证一行）；「添加游戏」只保留在今日清单页自己的按钮（以及空清单时的「手动添加游戏」）。「发现本机游戏」对话框里的 Android 手动添加指引按入口分两种：「…请回到主页面，点页面里的「添加游戏」：可以输入游戏名称，或从本机全部已安装应用里选择。」与空清单的「…点「手动添加游戏」…」；Windows 提示原样。发现对话框仍只负责发现与纳入。
6. **数据模型零改动。** `user_version` 4、`schema_version` 4 不变，无新表无新列无迁移；新增的只是内存状态 45 秒窗口，数据库结构与 M3 完全一致。
7. **验证与边界（如实）。** `flutter analyze --no-pub` 无问题；`flutter test --no-pub` **65 个全过**（原有 61 个：50 个业务/数据测试、`m3_sync_test` 9 个其中配对测试补了 `activePeerIds` 断言、`m3_widget_test` 2 个只改导航路径；新增 `m3_1_widget_test.dart` 4 个：状态卡收起/展开、开启同步并与真实 `SyncEngine` 回环配对同步后显示「已连接 1 台设备」、手机 390×844 顶栏无「+」且「同步」进独立页、空清单提示指向手动添加）。首轮曾因 Flutter 测试绑定默认 `_MockHttpOverrides` 返回 400 挂 1 个，仅在测试的 `runAsync` 段临时关闭再还原 `HttpOverrides.global`，产品代码未改。Windows release 39.8 s、Android release 50.1 s（APK 56,509,905 字节，SHA-256 `2959A240…EAF7`；Windows `data/app.so` 6,636,504 字节，SHA-256 `0561F2B0…FD86`）；产物文案核对 M3-1 新文案必备缺 0、M2/M3 旧文案与旧手机提示 0 命中（Windows 仅含 Windows 发现提示、Android 三 ABI 仅含新手机提示）；aapt2 确认 INTERNET、PACKAGE_USAGE_STATS、usesCleartextTraffic=true、label 每日二游。Windows Release 副本以 APPDATA 隔离冒烟：真实库只读在线备份（159,744 字节、v4）、副本启动窗口响应、TCP 47821 与 UDP 47820 在监听（副本里用户已开启同步）、正常退出 0，运行后副本库业务表计数不变（10/11/12/40/10/5/8/1）、`sync_peers` 与真实库同；真实库 SHA-256 前后均为 `22276DF8…FBDBA0`。**边界**：Windows 无 CUA 截图授权、未截图目检新一轮界面；未在 Windows↔Android 真机重跑（本轮不改协议）；Android 仅构建与 APK 产物检查，无真机/模拟器；「已连接」是 45 秒窗口不是实时长连接。
8. **存档。** 实现提交 `3ddb5e4`（10 个文件，+413/−150），tag `v1.8-m3-1-nav-status`，DSH 手动快照 `20261227-124609-84a4`（tags `daily-gacha`、`v1.8-m3-1-nav-status`）；桌面 APK `DailyGacha-M3-1-release.apk`（56,509,905 字节，SHA-256 `2959A240818A29E1C76CA4F50A3224325CAC110F9B99C78861990787C262EAF7`），保留 `DailyGacha-M3-release.apk` 与更早版本。数据库仍 v4，回滚代码到 M3 无需迁移。M4 通知/托盘/后台/自启、M5 双端正式打包仍未开始。

## 实现记录 M4：每日提醒、托盘常驻与开机自启（2026-12-27 下午）

> 用户原话（m05634）：「M3验收完毕，开始实现M4。注意非必要不要改动已有的功能」。实现细节、验证与边界见 `docs/m4-delivery.md`。

1. **范围：把第一版基线的「通知」条款落地，外加 Windows 托盘常驻与开机自启。** 基线原话：主动通知属第一版但**默认关闭**；用户自行开启并设时间后每天按列表发汇总（Android 系统通知；Windows 托盘通知）；可设重复提醒；不开启时只在打开清单时查看。M4 按此做每日提醒（两端）、可选重复（不重复 / 15 / 30 / 60 分钟，只在当天内）、试发通知；Windows 另加托盘图标 / 关闭到托盘 / 单实例 / 可选登录后 `--tray` 开机自启；Android 用系统 AlarmManager 排程。**没改**确认、补记、日历、发现、添加、同步的既有行为；没引 Flutter 插件与第三方包；没加 Windows 服务、勿扰时段、云推送；提醒设置与自启开关仅本机，不进 M3 同步。
2. **数据模型零迁移，只多几个本机 `settings` 键。** `user_version` 仍 4、`schema_version` 仍 4，无新表、无新列、无同步表白名单变化。新增 `notify_enabled`（默认关）、`notify_minute`（默认 1260 = 21:00）、`notify_repeat_min`（0/15/30/60，默认 0）、`notify_last_slot`（Windows 已处理的槽位 `yyyy-MM-dd HH:mm`，用于去重与「错过不补发」）、`autostart_enabled`（默认关，Windows 开机自启的用户选择）。Android 原生另有 `SharedPreferences("dg_reminder")` 保存排程与当天文案快照；HKCU Run 的 `DailyGacha` 值才是自启的生效状态。
3. **提醒规则是纯函数，按本地自然日建槽。** 新增 `app/lib/core/reminder.dart`：`defaultReminderMinute = 21*60`、`reminderRepeatOptions = [0,15,30,60]`、`reminderBodyMaxChars = 200`；`latestReminderSlot(now, minute, repeat)` 取此刻已到点的最近槽位（不重复就是设定时刻本身），`nextReminderSlot(now, minute, repeat, {required bool todayPending})` 取下一个（今天还有未确认且在最后一个槽位前 → 今天下一个；否则明天设定时刻），重复只到 23:59 前、不跨天；`reminderSlotKey(slot)` 为 `yyyy-MM-dd HH:mm`。文案 `todayReminderContent`：标题 `每日二游 · 还有 N 个账号没确认`，正文按首页顺序每游戏一行 `游戏名：主账号、小号`，总长超 200 字符截断加 `…`；无未确认时 `pendingCount = 0`、正文空；`fallbackReminderContent` 为不暴露账号的兜底（标题 `每日二游 · 今日奖励别忘了确认`）。「未确认」只读 `AppController.reminderPending()`（按当前读模型与各游戏自己的日界），**绝不写库、不自动确认**。
4. **Windows：应用内 10 秒轮询 + 托盘气泡；关窗隐藏到托盘；真正退出只在托盘菜单。** `AppController` 提醒开启后每 10 秒 `_checkDueReminder`：取最近槽位，若 `notify_last_slot` 已是该槽位则跳过；若 `now - slot > 2 分钟` 说明当时没在跑 → 只记槽位不补发；否则先记槽位，若还有未确认账号则调 `showNotification` → runner `Shell_NotifyIconW(NIM_MODIFY)` + `NIF_INFO` 托盘气泡（10 秒）；全部完成则静默。`desktopCloseToTrayActive = 平台是 Windows 且（提醒开启 或 启动记录开启）`，值变化通过 MethodChannel `daily_gacha/desktop` 的 `setCloseToTray` 交给 runner；`WM_CLOSE` 时 `close_to_tray_ && !quitting_` 就 `ShowWindow(SW_HIDE)` 并继续运行，托盘右键菜单「退出每日二游」把 `quitting_ = true` 后真正退出。托盘左键 / 双击 / 点气泡显示并前置主窗口；tooltip `每日二游 Daily Gacha`。`main.cpp` 用 `CreateMutexW(L"Local\\DailyGacha.SingleInstance.v1")` 做单实例：第二个进程 `FindWindowW("FLUTTER_RUNNER_WIN32_WINDOW", "daily_gacha")` 后 `PostMessageW(WM_APP+102)` 让已有窗口从托盘恢复，自己退出 0。`--tray`（开机自启用）让首帧不 `Show()`、只驻留托盘；点托盘或再次启动 exe 即显示。
5. **Android：Dart 只算文案与排程，系统 AlarmManager / 广播负责到点。** 新增 `ReminderPlatform` 接口（不往 `PlatformServices` 加方法，既有测试假实现不用改）：Windows 实现 `usesInAppReminderTimer = true`、支持自启；Android 实现 `usesInAppReminderTimer = false`、支持权限申请、不支持自启。`AppController` 在变更时用微任务把 `buildReminderSchedule().toMap()` 推给原生（`signature` 相同则跳过；用户改设置时强制推），启动与 ticker 也会推，**即使关闭也推 `enabled=false` 让原生取消旧闹钟**。新增 `ReminderScheduler.kt`（`SharedPreferences("dg_reminder")` 存排程；通知渠道 `daily_reminder`（「每日提醒」，IMPORTANCE_HIGH）、通知 id 20260401、`BigTextStyle`、点击打开 MainActivity；`setExactAndAllowWhileIdle`，Android 12+ 无精确闹钟权限或 `SecurityException` 时降级 `setAndAllowWhileIdle`，可能推迟几分钟；到点 `onAlarm` 按 `today_pending && today_key == 今天` 选今日精准文案或兜底文案并发通知，再 `scheduleNext`；`openNotificationSettings` 跳系统通知设置）、`ReminderReceiver.kt`（到点收广播调 `onAlarm`）、`BootReceiver.kt`（`BOOT_COMPLETED` / `MY_PACKAGE_REPLACED` / `QUICKBOOT_POWERON` 后 `scheduleNext` 恢复闹钟）。`MainActivity.kt` 的 `daily_gacha/platform` 新增 `notificationPermissionGranted` / `requestNotificationPermission`（`POST_NOTIFICATIONS`，requestCode 19764，`onRequestPermissionsResult` 回传）/ `openNotificationSettings` / `showNotification` / `syncReminderSchedule`。Manifest 增 `POST_NOTIFICATIONS`、`RECEIVE_BOOT_COMPLETED`，注册 `ReminderReceiver`（exported=false）与 `BootReceiver`（exported=true）。开提醒开关时在 Android 上先查再请求权限，拒绝则只写提示、不假装已开启成功。
6. **界面：只在「设置」页新增卡片，不碰主导航与其它页。** 「每日提醒」卡：开关（`reminder-enabled-switch`）、说明（`reminder-explain`）、时间按钮（`reminder-time-button` → `_ReminderTimeDialog` 内 `reminder-hour-dropdown` / `reminder-minute-dropdown`）、重复四选一（`reminder-repeat-0/15/30/60`）、下次提醒预览（`reminder-next-text`，`今天 21:00` / `明天 21:00` 等）、试发（`reminder-test-button`，需先开开关，标题以「【测试】」开头，结果写 `reminder-notice`）、Android 权限行（已允许 / 未允许 / 检查中… + 「允许通知」按钮）、Windows 说明（提醒或启动记录开启时关窗才隐藏到托盘）。Windows 另显「开机自启」开关（`autostart-switch`，默认关；写 / 删 HKCU Run `DailyGacha` = `"<当前 exe>" --tray`，启动时若本地记录为开则按当前 exe 重写一次）。「关于」版本行改 M4 并补通知说明与尚未具备项（Windows 完全退出后的提醒与启动记录采集、勿扰时段、Android 真机到达率与省电策略未验证）。
7. **验证（如实）。** `flutter analyze --no-pub` → `No issues found! (ran in 3.8s)`；`flutter test --no-pub` → **80 个全过**：原有 65 个保持通过（未改既有测试），新增 `reminder_test.dart` 10 个（默认值 / 非法值规整、文案、槽位、ReminderSchedule）与 `m4_widget_test.dart` 5 个（Windows 设置页全流程；Windows 应用内计时到点、同槽位不重发、全完成静默；Android 权限请求与排程同步；Android 启动推排程；不支持平台禁用开关）。构建：Windows release 20.3 s、修复 `--tray` 后重建 8.8 s（墙钟 11.1 s），Android release 60.6 s（APK 56,936,253 字节，SHA-256 `ce04b9733dee3138513cb88d7c6eb8a69a429f011544975162773cf512f3bfe2`，与桌面 `DailyGacha-M4-release.apk` 一致，54.3 MB）；Windows `data/app.so` 6,734,808 字节 SHA-256 `ac93a731e53c2277711126d0550983a8a25327e2b7b54a50564f818e295bf7a9`、`daily_gacha.exe` 131,584 字节 SHA-256 `7f4a66f97a7b3f46744be9a2063b5bc46a5a3bc9f382965f5a72334cb83fc850`；Dart AOT 与 dex 必备 M4 文案缺 0、旧文案 0 命中；R8 mapping 证实 `ReminderReceiver` / `BootReceiver` 保留原名（`ReminderScheduler` 被压缩为短名）；aapt2 确认 `POST_NOTIFICATIONS`、`RECEIVE_BOOT_COMPLETED`、`INTERNET`、`PACKAGE_USAGE_STATS`、两个 receiver 与 `usesCleartextTraffic=true`。报告：`.tools/m4_artifact_report.txt`、`.tools/m4_smoke_report.txt`。
8. **Windows 副本冒烟抓到一个真 bug（`--tray` 失效）并已修复。** 用 `.tools/m4_smoke_prep.py` 只读备份真实库（159,744 字节，SHA-256 `5c89de87…3505`，v4，games 10 / servers 11 / accounts 12 / confirm_ops 40 / makeup_ops 10 / game_links 5 / launch_facts 9 / sync_peers 0）到 `.tools/smoke-m4/`，`APPDATA` 指向副本，不写真实库与真实注册表。一轮 A（提醒开，正常启动）通过：12 s 后副本 `notify_last_slot='2026-12-27 13:16'`；`WM_CLOSE` 后进程活着、窗口不可见；第二个实例退出码 0、原窗口恢复；强杀后副本库 integrity ok、计数不变。B（提醒 / 记录全关）`WM_CLOSE` 后正常退出 0。**C（`--tray`）首轮窗口可见（应隐藏）** → 读 `win32_window.cpp` 排除 `WS_VISIBLE`，发现 `main.cpp` 里 `set_dart_entrypoint_arguments(std::move(command_line_arguments))` 在 `--tray` 检测循环之前，move 后 vector 为空，`start_hidden` 永远 false。把检测循环移到 `std::move` 之前 → 重建 → 第二轮 C：9 秒后窗口 `visible=False`、进程活着且到点检测仍写入 `notify_last_slot`；第二实例退出码 0 后窗口可见；强杀后库 integrity ok。修复后重跑 `.tools/m4_artifact_check.py`（exe 哈希更新为 `7f4a66f9…`）。冒烟前后真实库 SHA-256 不变。
9. **边界（如实）。** Windows 提醒只在进程活着（窗口或托盘）时有效，托盘退出 / 被杀后不提醒也不采集启动；Windows「通知」是 10 秒托盘气泡，不是 Action Center Toast，专注助手 / 系统通知设置可能压制，**未人眼确认气泡实际弹出**（只验证到到点检测执行并写 `notify_last_slot`、窗口隐藏 / 唤回 / 托盘退出消息路径）；错过超过 2 分钟的槽位不补发；重复只在当天内；提醒是各设备本地设置、不参与 M3 同步。Android 仅编译 + APK 产物检查（类 / 权限 / Receiver / R8 mapping），**无真机 / 模拟器**：AlarmManager 到点、通知栏显示、Android 13+ 权限弹窗、重启恢复、厂商省电策略均未实测；Android 侧排程是最近一次 Dart 推来的快照，跨天且长期没开应用会退回不点名账号的兜底文案；非精确闹钟可能被系统推迟。开机自启的 `reg add` / `reg delete` 未在真实 HKCU 写入端到端验证（冒烟不开自启）；Windows CUA 仍无授权，无截图目检。**回滚注意**：开过开机自启的话旧版（≤ M3-1）不认 `--tray`，回滚前先在 M4 设置里关掉或手动删 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run\DailyGacha`。
10. **存档。** 实现提交 `395d030`（19 个文件，+2098/−16；`395d0300d1eb4967bf92df89888013923da4fb85`），tag `v1.9-m4-reminders`，DSH 手动快照 `20261227-131921-7a6e`（tags `daily-gacha`、`v1.9-m4-reminders`）；桌面 APK `DailyGacha-M4-release.apk`（56,936,253 字节，SHA-256 `ce04b9733dee3138513cb88d7c6eb8a69a429f011544975162773cf512f3bfe2`），保留旧版 APK。数据库仍 v4，回滚到 M3-1 无需迁移。M5 双端正式打包与发布仍未开始。

## 实现记录 M5：双端正式打包与发布（2026-12-27 下午）

> 用户原话（m06343）：「M4验收完毕，开始实现M5。注意非必要不要改动已有的功能」。实现细节、验证与边界见 `docs/m5-delivery.md`。

1. **范围：只做原计划最后一项 M5「双端正式打包与发布」，不改业务功能。** 确认、撤回、日历补记、发现、添加游戏、启动提示、自定义名称图标、设备同步、提醒/托盘/开机自启全部原样；数据库仍 `user_version` 4 / `schema_version` 4，无迁移；M3 同步协议/端口不变；不引第三方 Flutter 插件。新增的只有：品牌图标、版本号、Android 发布签名与四种 APK、Windows 安装程序与绿色包、发布说明与哈希清单。
2. **品牌图标：一套母版派生两端。** 新增 `tools/make_brand_icons.py`（Pillow，字体用 Flutter 自带 Material Icons）；母版 `docs/assets/app_icon_1024.png` 为墨绿 `#24644D` 圆角底 + 奶油色铃铛 + 琥珀色圆徽章里的深绿勾（与 App 内 logo 同源）。Windows `app_icon.ico` 重生成 7 个尺寸（16–256，28,283 字节），用于 exe/tray/安装程序；Android 5 个密度的 `ic_launcher.png`（48–192）换新，新增 5 个密度 `ic_launcher_foreground.png`（108–432，按 66dp 安全圆缩放）+ `mipmap-anydpi-v26/ic_launcher.xml` + `values/colors.xml`（背景 #24644D）。已目检母版、圆形自适应预览与从构建 exe 抽出的 32×32 图标。
3. **版本号、标题与文件信息。** `app/pubspec.yaml` `1.0.0+1` → `2.0.0+2`；Windows 文件 VersionInfo 为 `2.0.0+2`，ProductName/FileDescription/CompanyName 改 `Daily Gacha`、LegalCopyright `Daily Gacha`；安装程序自身版本资源 2.0.0。`app/windows/runner/main.cpp` 新增 `constexpr wchar_t kAppTitle[] = L"\u6BCF\u65E5\u4E8C\u6E38"`（源码保持纯 ASCII），主窗口标题改为「每日二游」；单实例互斥量仍 `Local\DailyGacha.SingleInstance.v1`，检测到已有实例先按新标题 `FindWindowW`，找不到再回退旧标题 `daily_gacha`（旧 M4 窗口还能被唤回）。Android `versionName 2.0.0`，`versionCode`：universal=2、arm64-v8a=2002、armeabi-v7a=1002、x86_64=4002（split-per-abi 规则）；包名、label「每日二游」不变。「关于」版本行改「M5 正式版 2.0.0」并加一条打包说明。
4. **Android 专属发布签名（自管密钥，自签名，不走商店）。** 用 JDK keytool 生成 `.tools\keys\daily-gacha-release.jks`（PKCS12、RSA 4096、alias `daily-gacha`、10000 天；随机 48 位 hex 密码只写 `key.properties`，未打印）；工作副本 `app\android\key.properties`。两者都被 git 忽略、不入库不入包。`app/android/app/build.gradle.kts` 读 `rootProject.file("key.properties")`：存在则创建 `signingConfigs.release` 并用它签 release，不存在回退 debug（`flutter run --release` 仍可用）。证书 SHA-256 `E7:FD:56:39:BE:98:7F:CB:EA:39:07:8D:D6:7B:1A:E8:4E:77:FE:5D:4B:CF:A3:4E:F9:DA:75:B2:55:D1:05:A1`。**提示：私钥丢失将无法为已装用户签名升级，请备份 `.tools\keys`。**
5. **Android 四种 APK（dist\apk\）。** `flutter build apk --release --no-pub --split-per-abi` 得 arm64-v8a 19,653,934 字节（SHA-256 `a0a5a2bc…c6b9b`）、armeabi-v7a 17,365,672（`7b1424e9…f595`）、x86_64 20,954,493（`a2f87037…73af`）；再 `flutter build apk --release --no-pub` 得 universal 56,999,725（`9b95a70d…c208`，三 ABI 全带）。四包 `apksigner verify` 均 Verifies、v2 scheme true、同一发布证书；`zipalign -c -P 16 4` 均通过；aapt2 badging 核实包名/版本名与 versionCode/label/targetSdk 36/application-icon 指向自适应 `res/BW.xml`。**签名变更注意**：M2–M4 旧 APK 是调试签名，不能直接覆盖安装 M5，需先卸载旧版（会清本地记录）；M5 起同一把 key 才可覆盖升级。universal versionCode=2 小于各拆分包——先装 universal 再换拆分版是升级，反之可能被拒。
6. **Windows 安装程序 + 绿色包。** 从官网 GitHub release 下载 Inno Setup 6.7.4 并静默装到 `.tools\innosetup`，简体中文语言文件取自官方 issrc 仓库。新增 `installer\windows\daily_gacha.iss`（UTF-8 BOM）：AppId `{BEFBDE45-3736-43F6-BE1A-BABDBF0A5961}`、AppVersion 2.0.0、VersionInfoVersion 2.0.0.2、`PrivilegesRequired=lowest`（无需管理员）、默认 `{autopf}\Daily Gacha`、开始菜单「每日二游」、可选桌面快捷方式（默认不勾）、`CloseApplications=yes`、中文向导、`SetupIconFile` 用新 ico。编译命令 `ISCC.exe "/DBuildDir=E:\engineering\dist\DailyGacha-2.0.0-win-x64" installer\windows\daily_gacha.iss` → 产物 `dist\DailyGacha-2.0.0-win-x64-setup.exe` 11,488,175 字节（SHA-256 `32d42c30…cc8d`，FileVersion/ProductVersion 2.0.0，ProductName「每日二游」，FileDescription「每日二游 安装程序」）。绿色目录 `dist\DailyGacha-2.0.0-win-x64\`（13 文件；`daily_gacha.exe` 125,952 字节 SHA-256 `85b8ee2a…49c4`；`data\app.so` 6,734,808 字节 SHA-256 `51a5e15a…4da4`）压成 `dist\DailyGacha-2.0.0-win-x64-portable.zip` 13,131,472 字节（SHA-256 `73e38809…3615`）。另写 `dist\SHA256SUMS.txt`（6 个分发文件）与 `dist\RELEASE-NOTES.md`（面向安装者）；6 个分发文件各复制一份到桌面同名。`dist/` 加入 `.gitignore`（约 163 MB 二进制留在本地，不入 git）。
7. **数据与兼容。** 安装版/绿色版共用 `%APPDATA%\DailyGacha`；安装/卸载只删程序文件不删记录。Windows 插装直接覆盖使用即可（先退出旧进程）。M3/M4 的库与设置原样可用。M5 绿色目录/安装目录 `data\app.so` 与 `.tools\m5_src` 构建副本一致。
8. **验证（如实）。** `flutter analyze --no-pub` → No issues found (3.0s)；`flutter test --no-pub` → 00:12 +80: All tests passed（80 个既有测试未改）。Windows release 构建：原 `app` 目录链接失败 `LNK1104: 无法打开文件“E:\engineering\app\build\windows\x64\runner\Release\daily_gacha.exe”`——用户旧进程 pid 27760 占着旧 Release 输出；**未杀用户进程**，robocopy 到 `.tools\m5_src\app`（不含 build，清 flutter_build 与 windows\flutter\ephemeral）后构建成功 42.9s（日志 `.tools\m5_build_win.txt`）；原 `app\build\...\Release` 仍是旧 M4，M5 Windows 产物在 `.tools\m5_src\app\build\windows\x64\runner\Release` 并已复制到 dist。Android 分架构 49.1s（`.tools\m5_build_apk_split.txt`）、通用 12.4s（`.tools\m5_build_apk_universal.txt`）。**安装/卸载实测**：静默装到 `.tools\m5_install_test` exit 0（日志 `.tools\m5_install_log.txt` 末「Installation process succeeded / Need to restart Windows? No」），安装后 15 文件 33.73MB、exe/app.so 哈希与绿色目录一致、开始菜单快捷方式 `每日二游.lnk` 与 HKCU Uninstall 项（DisplayName 每日二游 / DisplayVersion 2.0.0 / Publisher Daily Gacha / InstallLocation 临时目录）存在；静默卸载 exit 0 后安装目录、快捷方式、注册表项均消失。**真实库未动**：真实 DB 被旧进程锁着（直接取哈希报 E485），用 `file:…?mode=ro` 只读 URI + SQLite 在线备份 `.tools\m5_realdb_before.db` / `after.db`（159,744 字节），前后 SHA-256 均 `8af8bc26…1fdc`。**绿色包**解压 `.tools\m5_portable_test` 13 个文件逐个哈希与 dist 一致。**Windows 启动冒烟**：旧进程占着正式互斥名，无法直接启动交付 exe（会唤回旧窗口退出）；把绿色目录副本放 `.tools\m5_smoke_app`，仅把副本 exe 里唯一一处 UTF-16 互斥名尾部 `v1`→`sm`（字节偏移 57120/57122 两字节不同，交付 exe 未动 sha 仍 `85b8ee2a…49c4`），以 `APPDATA=.tools\m5_smoke_appdata` 启动：pid 1316，窗口 `每日二游`、Responding=True；`CloseMainWindow()`（WM_CLOSE）退出码 0；新建库 139,264 字节、integrity ok、user_version 4、13 张表、全空 settings 空。
9. **边界（如实）。** 无 Windows CUA 授权——没有截图目检新界面/安装向导；安装向导用静默模式，未点过 GUI；**无 Android 真机/模拟器**（`adb devices` 为空）——四 APK 只做了构建产物检查（签名、对齐、清单、图标资源、版本号），未实装；未验证 M4→M5 Android 覆盖安装失败提示（按签名规则推断需先卸载）；未实测自适应图标在真实桌面的裁切（仅圆形预览）；Windows exe 未做 Authenticode 代码签名，SmartScreen 可能提示未知发布者；未直接启动交付 exe 的正式互斥名路径（见上，用 2 字节改名副本冒烟）；旧版 M4 exe 后启动时只认旧标题 `daily_gacha`，找不到 M5 窗口，可能起第二个窗口——升级后请只从新位置启动、别再用旧目录 exe/旧快捷方式；`dist/` 与 `.tools/keys` 不入 git，克隆后需自备密钥重建；回滚 `git checkout v1.9-m4-reminders -- app/ installer/ tools/ docs/assets/` 可回代码，数据库仍 v4 无需迁移。
10. **存档。** 实现提交 `__IMPL_COMMIT__`（`feat(app): M5 正式打包发布 — 品牌图标、发布签名、分架构/通用 APK、Windows 安装程序与绿色包`），tag `v2.0.0-m5-release`；DSH 手动快照 `__SNAPSHOT_ID__`（tags `daily-gacha`、`v2.0.0-m5-release`）。文档提交见后；分发物见 `dist\SHA256SUMS.txt` / `docs\m5-delivery.md` 第 2、9 节。M0–M5 原计划全部完成；未承诺方向：Android 真机端到端验收、跨网加密私有组网、Windows 服务级后台、勿扰时段、自动更新、更多平台与商店上架。
