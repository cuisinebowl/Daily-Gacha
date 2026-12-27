import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../platform/platform_models.dart';
import 'theme.dart';

/// 「发现本机游戏」对话框。
///
/// 流程：打开即扫描 → 列出候选 → 每款由用户点「纳入清单」才算加入；
/// 认不出时可以手动选择程序或目录来识别。这里不提供添加游戏的入口：要手动添加时，
/// 按对话框里的指引回主页面点右上角的「添加游戏」。不会自动把任何游戏写进清单。
class DiscoveryDialog extends StatefulWidget {
  final AppController controller;
  const DiscoveryDialog({super.key, required this.controller});

  @override
  State<DiscoveryDialog> createState() => _DiscoveryDialogState();
}

class _DiscoveryDialogState extends State<DiscoveryDialog> {
  final List<DiscoveryCandidate> _manual = [];
  bool _picking = false;
  String? _pickError;
  String? _adoptError;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.scanDiscovery());
    });
  }

  Future<void> _adopt(DiscoveryCandidate cand) async {
    try {
      await c.adoptCandidate(cand);
      if (mounted) setState(() => _adoptError = null);
    } catch (e) {
      if (mounted) setState(() => _adoptError = '没能纳入「${cand.name}」：$e');
    }
  }

  Future<void> _pick({required bool program}) async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _pickError = null;
    });
    try {
      final path = program ? await c.pickProgram() : await c.pickDirectory();
      if (path == null) return; // 用户取消了选择
      final cand = await c.inspectManualPath(path);
      if (!mounted) return;
      if (cand == null) {
        setState(() => _pickError = '没能从「$path」里认出可运行的游戏程序。请改选游戏主程序（.exe）；也可以回主页面点右上角的「添加游戏」手动添加。');
      } else {
        setState(() {
          _manual.removeWhere((x) => x.key == cand.key);
          _manual.insert(0, cand);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _pickError = '选择或识别时出了点问题，请再试一次；也可以回主页面点右上角的「添加游戏」手动添加。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = screen.width < 700 ? (screen.width - 128).clamp(200.0, 600.0).toDouble() : 600.0;
    final maxHeight = (screen.height * 0.72).clamp(280.0, 580.0).toDouble();
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final scan = c.lastScan;
        final seen = <String>{};
        final all = <DiscoveryCandidate>[];
        for (final x in [..._manual, ...?scan?.candidates]) {
          if (seen.add(x.key)) all.add(x);
        }
        final adoptedCount = all.where((x) => c.candidateGameId(x) != null).length;
        return AlertDialog(
          title: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(11)),
              child: const Icon(Icons.travel_explore_rounded, size: 20, color: AppColors.green),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('发现本机游戏')),
          ]),
          content: SizedBox(
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    c.platform.isAndroid
                        ? '从本机已安装的应用里找出游戏（系统标记为游戏的条目）。是否加入由你决定：只有点「纳入清单」的游戏才会出现在今日清单。'
                        : '扫描本机已安装的游戏（注册表卸载项、Steam 库和常见安装目录）。是否加入由你决定：只有点「纳入清单」的游戏才会出现在今日清单。',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
                  ),
                  const SizedBox(height: 8),
                  _manualAddGuide(),
                  const SizedBox(height: 12),
                  _trackingCard(),
                  const SizedBox(height: 12),
                  if (c.scanning)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: Row(children: [
                        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.green)),
                        SizedBox(width: 10),
                        Text('正在查看本机安装了哪些游戏…', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ]),
                    )
                  else if (c.discoveryError != null)
                    _notice('扫描没有完成：${c.discoveryError}', color: AppColors.red, action: TextButton(onPressed: () => c.scanDiscovery(), child: const Text('重试')))
                  else ...[
                    Row(children: [
                      Expanded(
                        child: Text(
                          scan == null || scan.sourcesChecked == 0
                              ? '还没有扫描结果'
                              : '检查了 ${scan.sourcesChecked} 个来源，找到 ${scan.candidates.length} 个候选${adoptedCount > 0 ? '，其中 $adoptedCount 个已在清单' : ''}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => c.scanDiscovery(),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('重新扫描'),
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      ),
                    ]),
                    if (all.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 6),
                        child: Text(
                          c.platform.isAndroid
                              ? '没有找到本机已安装的游戏。只要应用在系统里被标记为游戏，下次扫描会再列出来；急着添加的话，回主页面点右上角的「添加游戏」。'
                              : '没有识别到本机已安装的常见二游。下面可以手动选择程序或目录来识别；认不出也没关系，回主页面点右上角的「添加游戏」手动添加即可。',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.65),
                        ),
                      ),
                    for (final cand in all) ...[
                      _candidateTile(cand),
                      const SizedBox(height: 8),
                    ],
                    if (scan != null) for (final w in scan.warnings) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('· $w', style: const TextStyle(fontSize: 11.5, color: AppColors.amber, height: 1.5))),
                  ],
                  if (_adoptError != null)
                    Padding(padding: const EdgeInsets.only(top: 2), child: Text(_adoptError!, style: const TextStyle(fontSize: 12, color: AppColors.red))),
                  if (c.platform.isWindows && !c.platform.isAndroid) ...[
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    const Text('没找到？手动选择程序或目录', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    const Text('选游戏主程序（.exe）或游戏安装目录。我们会尽量用文件名、程序信息和所在目录识别游戏名；识别出的游戏也只在你点「纳入清单」后加入。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.55)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton.icon(
                        onPressed: _picking ? null : () => _pick(program: true),
                        icon: const Icon(Icons.folder_open_rounded, size: 17),
                        label: const Text('选择程序…'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _picking ? null : () => _pick(program: false),
                        icon: const Icon(Icons.drive_folder_upload_rounded, size: 17),
                        label: const Text('选择目录…'),
                      ),
                    ]),
                    if (_picking)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Row(children: [
                          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.green)),
                          SizedBox(width: 8),
                          Text('正在识别…', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        ]),
                      ),
                    if (_pickError != null)
                      Padding(padding: const EdgeInsets.only(top: 8), child: Text(_pickError!, style: const TextStyle(fontSize: 12, color: AppColors.red, height: 1.5))),
                  ],
                ]),
              ),
            ),
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('完成')),
          ],
        );
      },
    );
  }

  /// 提醒用户：这里只负责发现与纳入；要手动添加游戏，回主页面点右上角的「添加游戏」。
  Widget _manualAddGuide() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.info_outline_rounded, size: 17, color: AppColors.green)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            c.platform.isAndroid
                ? '要手动添加游戏？请回到主页面，点右上角的「+」（添加游戏）：可以输入游戏名称，或从本机全部已安装应用里选择。'
                : '要手动添加游戏？请回到主页面，点右上角的「添加游戏」：可以手动输入名称，也可以指定程序或目录来识别。',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55),
          ),
        ),
      ]),
    );
  }

  Widget _trackingCard() {
    final supported = c.platform.supportsLaunchMonitoring;
    final enabled = c.trackingEnabled;
    final granted = c.usageAccessGranted;
    final String explain;
    if (!supported) {
      explain = '当前平台暂不支持自动记录游戏启动。';
    } else if (c.platform.isAndroid) {
      explain = '开启后从系统「使用情况访问」读取游戏切到前台的时间，只保存在本机。还没授权时会跳到系统页面，由你亲手打开。';
    } else {
      explain = '开启后每 ${c.platform.isWindows ? 5 : 20} 秒查看一次已纳入的游戏是否在运行，只保存在本机。它只说明「今天启动过」，不会替你确认领完。';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.monitor_heart_outlined, size: 19, color: AppColors.green)),
        const SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('记录本机游戏启动（默认关闭）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(explain, style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.55)),
            if (supported && c.platform.isAndroid && enabled && granted != true) ...[
              const SizedBox(height: 4),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, runSpacing: 2, children: [
                const Text('尚未授予「使用情况访问」', style: TextStyle(fontSize: 12, color: AppColors.amber, fontWeight: FontWeight.w600)),
                TextButton(
                  onPressed: () => c.setTrackingEnabled(true),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 30)),
                  child: const Text('去授权'),
                ),
              ]),
            ],
            if (c.launchError != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('最近一次采集没成功：${c.launchError}', style: const TextStyle(fontSize: 11.5, color: AppColors.red, height: 1.45)),
              ),
          ]),
        ),
        Switch(
          value: enabled && supported,
          onChanged: supported ? (v) => c.setTrackingEnabled(v) : null,
        ),
      ]),
    );
  }

  Widget _candidateTile(DiscoveryCandidate cand) {
    final linkedId = c.candidateGameId(cand);
    final adopted = linkedId != null;
    final iconPath = cand.iconPng != null && !cand.iconPng!.startsWith('b64:') && File(cand.iconPng!).existsSync() ? cand.iconPng : null;
    final info = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 40,
        height: 40,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(11)),
        child: iconPath != null
            ? Image.file(File(iconPath), fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.sports_esports_rounded, size: 21, color: AppColors.green))
            : const Icon(Icons.sports_esports_rounded, size: 21, color: AppColors.green),
      ),
      const SizedBox(width: 11),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(cand.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink)),
            _pill(cand.source),
            if (cand.recognized) _pill('已识别', tone: _PillTone.green),
          ]),
          const SizedBox(height: 4),
          Text(cand.detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.4)),
        ]),
      ),
    ]);
    final action = adopted
        ? Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.check_circle_rounded, size: 17, color: AppColors.green),
            const SizedBox(width: 5),
            Text('已在清单', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
          ])
        : FilledButton(
            onPressed: () => _adopt(cand),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14), visualDensity: VisualDensity.compact),
            child: const Text('纳入清单'),
          );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth < 400) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [info, const SizedBox(height: 8), Align(alignment: Alignment.centerRight, child: action)]);
        }
        return Row(children: [Expanded(child: info), const SizedBox(width: 10), action]);
      }),
    );
  }

  Widget _notice(String text, {required Color color, Widget? action}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, color: color, height: 1.5))),
        ?action,
      ]),
    );
  }
}

enum _PillTone { neutral, green }

Widget _pill(String text, {_PillTone tone = _PillTone.neutral}) {
  final isGreen = tone == _PillTone.green;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: isGreen ? AppColors.greenSoft : AppColors.bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: isGreen ? AppColors.green.withValues(alpha: 0.35) : AppColors.line)),
    child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isGreen ? AppColors.green : AppColors.muted)),
  );
}
