import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../core/reminder.dart';
import 'dialogs.dart';
import 'theme.dart';

/// 设计上的诚实边界：这一页只写已经做到的事，绝不承诺还没做的。
class AboutDialog extends StatelessWidget {
  final AppController controller;
  const AboutDialog({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('关于这一版'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('当前版本 · M5 正式版 2.0.0（在 M4 的基础上新增：正式应用图标 —— 墨绿底、奶油色铃铛与琥珀色勾徽章；Android 发布包用专属发布密钥签名，提供按 CPU 架构拆分的安装包与通用安装包；Windows 提供安装程序与绿色压缩包。M4 每日提醒/托盘/开机自启、M3 设备同步与 M2-x 功能保持不变）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
            const SizedBox(height: 8),
            const Text('这是一个自用工具：手动或自动发现游戏，添加区服与账号，每天亲手确认一次「每日奖励已领完」。不需要登录；平时完全离线可用。设备同步默认关闭，只有你手动开启并配对后才会在局域网内直连合并。', style: TextStyle(fontSize: 13.5, height: 1.65)),
            const SizedBox(height: 14),
            const _AboutItem(icon: Icons.check_circle_outline, text: '已具备：手动添加游戏/区服/账号；每日确认、撤回；补记并保留原记录；每款游戏单独设置每日刷新时间；本地 SQLite 落盘。日历页按月查看每天：全部完成涂绿、有遗漏涂红，补记后也算全部完成；点任意一天可以查看、补记或撤回补记。今日页只保留一个补记入口「哪天领完忘了记？点击跳转日历界面补记」，点一下到日历，由你自己选哪天补记；主界面不再重复显示昨日补记提醒。在「编辑游戏」里可以自定义游戏名和图标。'),
            const _AboutItem(icon: Icons.travel_explore_rounded, text: '已具备（Windows）：扫描注册表卸载项、Steam 库与常见安装目录，自动发现常见二游；添加游戏时可以粘贴路径，或用「浏览程序…」选 .exe、「浏览目录…」选目录来精准识别名称、图标和启动记录。Android：自动列出系统标为游戏的应用；添加游戏时也可以从本机全部已安装应用里选（带上应用名和图标）。手动定位过或选过的游戏会留在「发现本机游戏」里。所有候选都由你点「纳入清单」才加入。'),
            const _AboutItem(icon: Icons.monitor_heart_outlined, text: '已具备（默认关闭、仅本机）：Windows 每 5 秒查看已纳入的游戏是否在运行；Android 用系统「使用情况访问」读取游戏切到前台的时间。启动提示挂在游戏名旁（「今天启动过」），不是账号状态，也永远不会替你确认领完，不读游戏存档。'),
            const _AboutItem(icon: Icons.notifications_active_outlined, text: '已具备（M4，默认关闭）：在「设置 → 每日提醒」打开开关并设时间后，每天按当时还没确认的账号发一条汇总通知（Windows 托盘气泡 / Android 系统通知）；可选不重复或每 15 / 30 / 60 分钟重复（只在当天内），可以试发。Android 13+ 需要允许通知；没有精确闹钟权限时系统可能推迟几分钟；若排程跨天且应用长期没运行，会用不点名账号的兜底提醒。提醒只读清单，不会替你确认。'),
            const _AboutItem(icon: Icons.schedule_outlined, text: '尚未具备：云端/跨网络同步（M3 只做局域网直连）、Windows 完全退出后的提醒与启动记录采集、勿扰时段。Android 真机上的通知到达率与厂商省电策略尚未验证。'),
            const _AboutItem(icon: Icons.sync_rounded, text: '已具备（M3，默认关闭）：在主导航的「设备同步」页开启后，同一 Wi-Fi / 热点下的设备用 6 位一次性配对码互相配对；每约 20 秒自动双向同步，也可手动「立即同步」。同步游戏、区服、账号、每日确认与撤回、补记、删除记录、游戏启动记录和游戏图标；本机的路径/包名绑定、启动跟踪开关与设备设置不同步。同一账号同一天的确认/撤回、同字段的修改按操作时钟最大者胜出；启动记录取并集；删除优先。只在应用打开且开关开启时进行，局域网明文传输（未加密，不要连公共 Wi-Fi），不做跨网络穿透。'),
            const _AboutItem(icon: Icons.verified_outlined, text: 'M5 正式版：统一了 Windows 与 Android 的品牌图标。Windows 安装程序为当前用户安装（不需要管理员），可选是否创建桌面快捷方式，卸载不会删除 %APPDATA%\\DailyGacha 里的记录；绿色压缩包解压即用。Android 安装包用发布密钥签名，未做应用商店上架，侧载安装即可。'),
            const SizedBox(height: 10),
            const Text('数据位置', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Windows：%APPDATA%\\DailyGacha\\daily_gacha.db\nAndroid：应用私有目录（卸载应用会一并删除）', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6)),
          ]),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('知道了'))],
    );
  }
}

class _AboutItem extends StatelessWidget {
  final IconData icon;
  final String text;
  const _AboutItem({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 16, color: AppColors.green)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6))),
      ]),
    );
  }
}

/// 设置页：每游戏刷新时间的入口说明、自动识别与启动记录、本机数据、诚实的边界说明。
class SettingsPage extends StatelessWidget {
  final AppController controller;

  /// 打开「发现本机游戏」对话框（由首页传入）。
  final Future<void> Function()? onOpenDiscovery;

  const SettingsPage({super.key, required this.controller, this.onOpenDiscovery});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final totalAccounts = c.games.fold<int>(0, (n, g) => n + g.servers.fold<int>(0, (m, s) => m + s.accounts.length));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 44),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PageHeader(icon: Icons.tune_rounded, title: '设置', subtitle: '本机数据、自动识别与边界说明；每日刷新时间在每款游戏上单独设置。'),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(16)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.schedule_outlined, color: AppColors.green, size: 21),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '每款游戏的每日刷新时间在「今日清单」里对应游戏的名称旁设置（新游戏默认 04:00）。点「每日 04:00 刷新」即可修改；每款游戏各自保存、互不影响。',
                    style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            _reminderCard(context, c),
            const SizedBox(height: 16),
            _trackingCard(context, c),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('本机数据', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Row(children: [
                  for (final (label, value) in [('游戏', '${c.games.length}'), ('账号', '$totalAccounts'), ('确认操作', '保留式追加')])
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          const SizedBox(height: 4),
                          Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                ]),
                const SizedBox(height: 12),
                const Text('记录优先保存在这台设备上，平时不联网、不上传。多设备同步默认关闭：只有你在「设备同步」页开启并用配对码亲手添加设备后，才会在局域网内与这些设备直接交换记录，不经过云端。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.65)),
              ]),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('这份工具相信你亲手点的确认', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.green)),
                const SizedBox(height: 6),
                const Text('不读游戏存档，不猜你领没领。游戏启动记录只作提示，不等于账号领完；「每日奖励已领完」永远来自你亲手点的操作。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.65)),
                const SizedBox(height: 12),
                OutlinedButton.icon(onPressed: () => showDialog<void>(context: context, builder: (_) => AboutDialog(controller: c)), icon: const Icon(Icons.info_outline_rounded, size: 17), label: const Text('关于这一版')),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _pickReminderTime(BuildContext context, AppController c) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => _ReminderTimeDialog(initialMinute: c.reminderMinute),
    );
    if (picked != null) await c.setReminderMinute(picked);
  }

  Widget _reminderCard(BuildContext context, AppController c) {
    final supported = c.reminderSupported;
    final enabled = c.reminderEnabled;
    final next = enabled ? c.nextReminderPreview() : null;
    final pendingCount = c.reminderPending().length;
    final String explain;
    if (!supported) {
      explain = '当前平台暂不支持系统通知。';
    } else if (!enabled) {
      explain = '已关闭（默认）。打开后每天在你设的时间发一条汇总通知；不打开就不会打扰你。';
    } else if (c.platform.isAndroid) {
      explain = '已开启。到点由系统闹钟发通知；待确认名单只保存在这台设备上。';
    } else {
      explain = '已开启。应用打开或藏在托盘时计时，到点从托盘弹通知；完全退出应用后不会再提醒。';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.notifications_active_outlined, size: 21, color: AppColors.green),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('每日提醒', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text(
                '默认关闭。开启后每天汇总当时还没确认的账号；只提醒，不会替你确认。',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(explain, key: const Key('reminder-explain'), style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6)),
          ),
          const SizedBox(width: 8),
          Switch(
            key: const Key('reminder-enabled-switch'),
            value: enabled && supported,
            onChanged: supported ? (v) => unawaited(c.setReminderEnabled(v)) : null,
          ),
        ]),
        if (supported) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton.icon(
              key: const Key('reminder-time-button'),
              onPressed: () => _pickReminderTime(context, c),
              icon: const Icon(Icons.schedule_outlined, size: 16),
              label: Text('提醒时间：每天 ${formatReminderMinute(c.reminderMinute)}'),
            ),
            OutlinedButton.icon(
              key: const Key('reminder-test-button'),
              onPressed: enabled ? () => unawaited(c.sendTestNotification()) : null,
              icon: const Icon(Icons.notifications_active_outlined, size: 16),
              label: const Text('试发一条通知'),
            ),
          ]),
          const SizedBox(height: 12),
          const Text('重复提醒', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final rep in reminderRepeatOptions)
              ChoiceChip(
                key: Key('reminder-repeat-$rep'),
                label: Text(formatReminderRepeat(rep)),
                selected: c.reminderRepeatMinutes == rep,
                onSelected: (_) => unawaited(c.setReminderRepeatMinutes(rep)),
              ),
          ]),
          const SizedBox(height: 6),
          Text(
            enabled
                ? (next == null
                    ? '下次提醒：今天没有待确认的账号，已排到明天。'
                    : '下次提醒：${formatReminderWhen(next, c.now)}${pendingCount > 0 ? ' · 今天还有 $pendingCount 个账号没确认' : ''}')
                : '打开开关后会显示下一次提醒时间。',
            key: const Key('reminder-next-text'),
            style: const TextStyle(fontSize: 12.5, color: AppColors.green, fontWeight: FontWeight.w600, height: 1.5),
          ),
          if (c.reminderNotice != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(c.reminderNotice!, key: const Key('reminder-notice'), style: const TextStyle(fontSize: 12.5, color: AppColors.red, height: 1.55)),
            ),
          if (c.platform.isAndroid) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(
                c.notificationPermissionGranted == true
                    ? '系统通知权限：已允许'
                    : (c.notificationPermissionGranted == false ? '系统通知权限：未允许（到点可能不提醒）' : '系统通知权限：检查中…'),
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              if (c.notificationPermissionGranted != true)
                TextButton(onPressed: () => unawaited(c.requestReminderPermission()), child: const Text('允许通知')),
              TextButton(onPressed: () => unawaited(c.openReminderNotificationSettings()), child: const Text('去系统设置')),
            ]),
          ],
          if (c.platform.isWindows) ...[
            const SizedBox(height: 8),
            const Text(
              'Windows：打开「每日提醒」或「记录本机游戏启动」后，点窗口关闭按钮会隐藏到托盘继续运行（托盘图标左键打开，右键可退出）。这两项都关闭时，关闭窗口就退出应用。',
              style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
            ),
            if (c.autostartSupported) ...[
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('开机自启', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    SizedBox(height: 3),
                    Text(
                      '登录 Windows 后在托盘静默启动（只写当前用户的开机启动项，可在本页随时关闭）。',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55),
                    ),
                  ]),
                ),
                const SizedBox(width: 8),
                Switch(
                  key: const Key('autostart-switch'),
                  value: c.autostartEnabled,
                  onChanged: (v) => unawaited(c.setAutoStartEnabled(v)),
                ),
              ]),
            ],
          ],
        ],
      ]),
    );
  }

  Widget _trackingCard(BuildContext context, AppController c) {
    final supported = c.launchTrackingSupported;
    final enabled = c.trackingEnabled;
    final granted = c.usageAccessGranted;
    final String explain;
    if (!supported) {
      explain = '当前平台暂不支持自动记录游戏启动。';
    } else if (c.platform.isAndroid) {
      if (!enabled) {
        explain = '已关闭。开启后会用系统「使用情况访问」读取游戏切到前台的时间，只保存在本机；首先需要你在系统页面授权。';
      } else if (granted == true) {
        explain = '已开启 · 使用情况访问已授权。只在本机读取已纳入游戏切到前台的时间；它只提示游戏级的「今天启动过」，不会替你确认领完。';
      } else {
        explain = '已开启 · 还没获得「使用情况访问」授权，暂时采集不到启动。请点下面的「去授权」，在系统页面里找到「每日二游」并打开。';
      }
    } else if (c.platform.isWindows) {
      explain = enabled
          ? '已开启：每 5 秒查看一次已纳入的游戏是否在运行（只在本应用打开时），记录只保存在本机。'
          : '已关闭。开启后只在本机查看已纳入的游戏是否在运行，用来提示游戏级的「今天启动过」；不会替你确认领完。';
    } else {
      explain = '已关闭。';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.travel_explore_rounded, size: 21, color: AppColors.green),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('自动识别与启动记录', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text(
                '先由本机数据找出候选，再由你决定是否纳入。启动记录默认关闭，只作提示，不是完成确认。',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('记录本机游戏启动', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(explain, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6)),
              if (c.launchError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('最近一次采集没成功：${c.launchError}', style: const TextStyle(fontSize: 12, color: AppColors.red, height: 1.5)),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          Switch(
            value: enabled && supported,
            onChanged: supported ? (v) => c.setTrackingEnabled(v) : null,
          ),
        ]),
        if (supported && c.platform.isAndroid && enabled && granted != true)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: OutlinedButton.icon(
              onPressed: () => c.setTrackingEnabled(true),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('去系统页面授权「使用情况访问」'),
            ),
          ),
        const SizedBox(height: 14),
        const Divider(height: 1),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (onOpenDiscovery != null)
            FilledButton.icon(
              onPressed: onOpenDiscovery,
              icon: const Icon(Icons.travel_explore_rounded, size: 18),
              label: const Text('发现本机游戏'),
            ),
        ]),
        const SizedBox(height: 8),
        Text(
          c.platform.isAndroid
              ? '发现方式：系统里已安装、被标记为游戏的应用；「添加游戏」里还可以从全部已安装应用里选，手动选过的应用会留在发现列表里。启动记录只读取已纳入游戏的「切到前台」事件；只在本应用打开时整理。'
              : '发现方式：注册表卸载项、Steam 库与常见安装目录；也可以在「添加游戏」里粘贴路径或手动选择程序、目录来精准识别。启动记录只对比已纳入的游戏程序全路径；只在本应用打开时查看。',
          style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
        ),
      ]),
    );
  }
}

/// 提醒时间选择：用两个下拉框选小时/分钟（24 小时制，精确到 1 分钟），避免依赖本地化的系统时间选择器。
class _ReminderTimeDialog extends StatefulWidget {
  final int initialMinute;
  const _ReminderTimeDialog({required this.initialMinute});

  @override
  State<_ReminderTimeDialog> createState() => _ReminderTimeDialogState();
}

class _ReminderTimeDialogState extends State<_ReminderTimeDialog> {
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    final m = normalizeReminderMinute(widget.initialMinute) ?? defaultReminderMinute;
    _hour = m ~/ 60;
    _minute = m % 60;
  }

  Widget _dropdown({required Key key, required int value, required int count, required ValueChanged<int> onChanged}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(10)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          key: key,
          value: value,
          isExpanded: true,
          items: [for (var i = 0; i < count; i++) DropdownMenuItem<int>(value: i, child: Text(i.toString().padLeft(2, '0')))],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('提醒时间'),
      content: SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('每天到点后，按那时还没确认的账号发一条汇总通知。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _dropdown(key: const Key('reminder-hour-dropdown'), value: _hour, count: 24, onChanged: (v) => setState(() => _hour = v))),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text(':', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            Expanded(child: _dropdown(key: const Key('reminder-minute-dropdown'), value: _minute, count: 60, onChanged: (v) => setState(() => _minute = v))),
          ]),
          const SizedBox(height: 12),
          Text('每天 ${formatReminderMinute(_hour * 60 + _minute)} 提醒', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.of(context).pop(_hour * 60 + _minute), child: const Text('保存')),
      ],
    );
  }
}
