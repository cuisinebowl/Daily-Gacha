import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../core/calendar.dart';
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
        width: 470,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('当前版本 · M1 离线清单', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
            const SizedBox(height: 8),
            const Text('这是一个单机自用工具：手动添加游戏、区服、账号，每天亲手确认一次「每日奖励已领完」。不需要登录，不联网。', style: TextStyle(fontSize: 13.5, height: 1.65)),
            const SizedBox(height: 14),
            const _AboutItem(icon: Icons.check_circle_outline, text: '已具备：手动添加游戏/区服/账号；每日确认、撤回；补记昨日并保留原记录；全局/游戏/区服三级重置时间；本地 SQLite 落盘。'),
            const _AboutItem(icon: Icons.schedule_outlined, text: '尚未具备：自动发现本机游戏目录、自动抓取启动记录、系统通知/托盘、离线待办的后台运行。'),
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

/// 设置页：默认重置时间、记录统计（只读、诚实的边界说明）。
class SettingsPage extends StatelessWidget {
  final AppController controller;
  const SettingsPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final totalAccounts = c.games.fold<int>(0, (n, g) => n + g.servers.fold<int>(0, (m, s) => m + s.accounts.length));
    final reset = c.globalResetMinute;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 44),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PageHeader(icon: Icons.tune_rounded, title: '设置', subtitle: '第一版只保留每天会用到的开关，其余保持默认值。'),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('每日重置时间', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('过了这个时刻，每日清单就算新的一天。默认 04:00，适合大多数二游的日服务器。', style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6)),
                const SizedBox(height: 14),
                Row(children: [
                  const Text('下一次重置：', style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
                  Text(formatResetDateTime(nextResetAfter(c.now, reset)), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in const [0, 240, 300, 720, 1260])
                    ChoiceChip(
                      label: Text(m == reset ? '${formatMinute(m)}（当前）' : formatMinute(m)),
                      selected: m == reset,
                      onSelected: (_) => c.setGlobalReset(m),
                      selectedColor: AppColors.greenSoft,
                      backgroundColor: Colors.white.withValues(alpha: 0.6),
                      side: BorderSide(color: m == reset ? AppColors.green : AppColors.line),
                      labelStyle: TextStyle(fontSize: 13, color: m == reset ? AppColors.green : AppColors.ink, fontWeight: m == reset ? FontWeight.w700 : FontWeight.w500),
                    ),
                ]),
                const SizedBox(height: 10),
                const Text('修改只影响之后的确认与补记，不会改写已有记录。也可以在某款游戏或某个区服单独设置更早/更晚的重置时间；区服优先于游戏，游戏优先于这里的默认值。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.65)),
              ]),
            ),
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
}
