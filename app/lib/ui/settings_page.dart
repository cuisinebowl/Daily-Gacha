import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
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
            const Text('当前版本 · M2-2 自动识别与启动记录（含 M2-1：日历、游戏级启动提示；M2-2：路径识别、手动定位留档、自定义名称与图标）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
            const SizedBox(height: 8),
            const Text('这是一个单机自用工具：手动或自动发现游戏，添加区服与账号，每天亲手确认一次「每日奖励已领完」。不需要登录，不联网。', style: TextStyle(fontSize: 13.5, height: 1.65)),
            const SizedBox(height: 14),
            const _AboutItem(icon: Icons.check_circle_outline, text: '已具备：手动添加游戏/区服/账号；每日确认、撤回；补记并保留原记录；每款游戏单独设置每日刷新时间；本地 SQLite 落盘。日历页按月查看每天：全部完成涂绿、有遗漏涂红，补记后也算全部完成；点任意一天可以查看并补记。在「编辑游戏」里可以自定义游戏名和图标。'),
            const _AboutItem(icon: Icons.travel_explore_rounded, text: '已具备（Windows）：扫描注册表卸载项、Steam 库与常见安装目录，自动发现常见二游；添加游戏时可以粘贴路径，或用「浏览程序…」选 .exe、「浏览目录…」选目录来精准识别名称、图标和启动记录。Android：自动列出系统标为游戏的应用；添加游戏时也可以从本机全部已安装应用里选（带上应用名和图标）。手动定位过或选过的游戏会留在「发现本机游戏」里。所有候选都由你点「纳入清单」才加入。'),
            const _AboutItem(icon: Icons.monitor_heart_outlined, text: '已具备（默认关闭、仅本机）：Windows 每 5 秒查看已纳入的游戏是否在运行；Android 用系统「使用情况访问」读取游戏切到前台的时间。启动提示挂在游戏名旁（「今天启动过」），不是账号状态，也永远不会替你确认领完，不读游戏存档。'),
            const _AboutItem(icon: Icons.schedule_outlined, text: '尚未具备：系统通知/托盘、应用关闭后的后台提醒与启动记录。启动记录只在本应用打开时采集。'),
            const _AboutItem(icon: Icons.sync_disabled_rounded, text: '尚未具备：多设备同步（计划用导出文件 + Tailscale 手动交换，最后写入胜出、补记保留原记录；目前还没有导出/导入）。'),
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

  /// 从发现对话框切到「手动输入游戏名」（由首页传入）。
  final VoidCallback? onOpenManualAdd;

  const SettingsPage({super.key, required this.controller, this.onOpenDiscovery, this.onOpenManualAdd});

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
                const Text('这台设备的记录独立保存在本机，不联网、不上传。多设备同步还没做：后面会以手动确认的方式交换记录，不会偷偷自动合并；现在请不要在两台设备上同时录入后再指望它们自动对齐。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.65)),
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
          if (onOpenManualAdd != null)
            TextButton.icon(
              onPressed: onOpenManualAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('手动输入游戏名'),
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
