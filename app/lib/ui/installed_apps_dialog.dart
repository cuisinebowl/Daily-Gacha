import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../platform/platform_models.dart';
import 'dialogs.dart';
import 'theme.dart';

Uint8List? _decodeIcon(String? iconPng) {
  if (iconPng == null || !iconPng.startsWith('b64:')) return null;
  try {
    return base64Decode(iconPng.substring(4));
  } catch (_) {
    return null;
  }
}

/// Android「选择本机已安装的应用」：列出全部带桌面入口的应用（不只是系统标成「游戏」的），
/// 方便那些只被识别成普通应用、或者字典里没有的二游也能一键纳入清单。
class InstalledAppsDialog extends StatefulWidget {
  final AppController controller;
  const InstalledAppsDialog({super.key, required this.controller});

  @override
  State<InstalledAppsDialog> createState() => _InstalledAppsDialogState();
}

class _InstalledAppsDialogState extends State<InstalledAppsDialog> {
  Future<List<InstalledApp>>? _future;
  final _query = TextEditingController();
  bool _onlyGames = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = widget.controller.listInstalledApps();
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxW = (MediaQuery.sizeOf(context).width - 96).clamp(260.0, 520.0);
    final maxH = (MediaQuery.sizeOf(context).height - 150).clamp(300.0, 620.0);
    return AlertDialog(
      title: const Text('选择本机已安装的应用'),
      content: SizedBox(
        width: maxW,
        height: maxH,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('这里列出手机里全部带桌面图标的已安装应用。有些二游不会被系统标成「游戏」，从这里找到它点一下就能加进清单。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 10),
          TextField(
            controller: _query,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, size: 19), hintText: '搜索应用名称', isDense: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: const Text('只看系统标记为游戏的'),
              selected: _onlyGames,
              onSelected: (v) => setState(() => _onlyGames = v),
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: FutureBuilder<List<InstalledApp>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done && !snap.hasData) {
                  return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(height: 10),
                    Text('正在读取已安装的应用…', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                  ]));
                }
                if (snap.hasError) {
                  return Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.error_outline_rounded, color: AppColors.muted, size: 28),
                      const SizedBox(height: 8),
                      Text('读取已安装应用失败：${snap.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: _reload, child: const Text('重试')),
                    ]),
                  );
                }
                final all = List<InstalledApp>.from(snap.data ?? const <InstalledApp>[]);
                all.sort((a, b) {
                  if (a.isGame != b.isGame) return a.isGame ? -1 : 1;
                  return a.label.toLowerCase().compareTo(b.label.toLowerCase());
                });
                final q = _query.text.trim().toLowerCase();
                final list = all.where((a) {
                  if (_onlyGames && !a.isGame) return false;
                  if (q.isEmpty) return true;
                  return a.label.toLowerCase().contains(q) || a.packageName.toLowerCase().contains(q);
                }).toList();
                if (all.isEmpty) {
                  return const Center(child: Text('没有读到带桌面入口的应用。', style: TextStyle(fontSize: 13, color: AppColors.muted)));
                }
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('共 ${all.length} 个应用${q.isEmpty ? '' : '，匹配 ${list.length} 个'}；系统标成游戏的排前面。', style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? const Center(child: Text('没有匹配的应用，换个关键词试试。', style: TextStyle(fontSize: 13, color: AppColors.muted)))
                        : ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.line),
                            itemBuilder: (context, i) {
                              final app = list[i];
                              final icon = _decodeIcon(app.iconPng);
                              return ListTile(
                                key: ValueKey('installed-app-${app.packageName}'),
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                leading: Container(
                                  width: 36,
                                  height: 36,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(10)),
                                  child: icon == null
                                      ? const Icon(Icons.android_rounded, size: 19, color: AppColors.green)
                                      : Image.memory(icon, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.android_rounded, size: 19, color: AppColors.green)),
                                ),
                                title: Text(app.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                subtitle: Text(app.packageName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                                trailing: app.isGame ? const Pill(text: '游戏', foreground: AppColors.green, background: AppColors.greenSoft) : const Pill(text: '应用', foreground: AppColors.muted, background: AppColors.bg),
                                onTap: () => Navigator.of(context).pop(app),
                              );
                            },
                          ),
                  ),
                ]);
              },
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
      ],
    );
  }
}
