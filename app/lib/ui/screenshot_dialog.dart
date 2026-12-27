import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../data/icon_crop.dart';
import '../discovery/screenshot_match.dart';
import '../platform/platform_models.dart';
import 'theme.dart';

/// 截图识别对话框交回给「添加游戏」的结果。
class ScreenshotPickResult {
  /// 识别或用户手填的游戏名称（不为空）。
  final String name;

  /// 从截图里裁出来的方形 PNG；没有裁剪成功时为 null。
  final Uint8List? iconPng;

  const ScreenshotPickResult({required this.name, this.iconPng});
}

/// Android 截图识别：选一张游戏截图 → 离线 OCR 读文字 → 从内置字典里找游戏名 →
/// 用文字位置把图标裁出来。识别不到也可以手填名称。
class ScreenshotMatchDialog extends StatefulWidget {
  final AppController controller;
  const ScreenshotMatchDialog({super.key, required this.controller});

  @override
  State<ScreenshotMatchDialog> createState() => _ScreenshotMatchDialogState();
}

class _ScreenshotMatchDialogState extends State<ScreenshotMatchDialog> {
  final _name = TextEditingController();
  String? _path;
  int _w = 0;
  int _h = 0;
  bool _busy = false;
  String? _error;
  String? _ocrNote;
  List<ScreenshotMatch> _matches = const [];
  int? _matchIndex;
  ui.Rect? _crop;
  Uint8List? _iconPng;
  bool _iconBusy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _chooseScreenshot() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final path = await widget.controller.pickScreenshot();
      if (!mounted) return;
      if (path == null) {
        setState(() => _busy = false);
        return;
      }
      final size = await imageSizeOf(path);
      if (!mounted) return;
      if (size == null) {
        setState(() {
          _busy = false;
          _error = '读不出这张图片，换一张截图试试。';
        });
        return;
      }
      OcrResult? ocr;
      String? ocrNote;
      try {
        ocr = await widget.controller.recognizeScreenshot(path);
      } on StateError catch (e) {
        ocrNote = e.message;
      } catch (_) {
        ocrNote = '文字识别没成功，可以手动填写游戏名，图标仍可以从截图里裁。';
      }
      if (!mounted) return;
      final matches = ocr == null ? <ScreenshotMatch>[] : matchScreenshotLines(ocr);
      setState(() {
        _busy = false;
        _path = path;
        _w = size.width;
        _h = size.height;
        _matches = matches;
        _ocrNote = ocrNote;
        _matchIndex = matches.isEmpty ? null : 0;
        _iconPng = null;
        _name.text = matches.isEmpty ? '' : matches.first.entry.name;
        _crop = matches.isEmpty ? defaultIconCrop(size.width, size.height) : defaultIconCropForLine(matches.first.line, size.width, size.height);
      });
      await _updateIcon();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '读取截图失败：$e';
        });
      }
    }
  }

  void _selectMatch(int index) {
    if (index < 0 || index >= _matches.length) return;
    final m = _matches[index];
    setState(() {
      _matchIndex = index;
      _name.text = m.entry.name;
      _crop = defaultIconCropForLine(m.line, _w, _h);
      _iconPng = null;
    });
    _updateIcon();
  }

  Future<void> _updateIcon() async {
    final path = _path;
    final crop = _crop;
    if (path == null || crop == null) return;
    setState(() => _iconBusy = true);
    final bytes = await cropImageRectToPng(path, crop);
    if (!mounted) return;
    setState(() {
      _iconBusy = false;
      _iconPng = bytes;
    });
  }

  Future<void> _confirm() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '先填一个游戏名称（可以照截图里的字手动输入）');
      return;
    }
    if (_iconPng == null && _path != null && _crop != null) await _updateIcon();
    if (!mounted) return;
    Navigator.of(context).pop(ScreenshotPickResult(name: name, iconPng: _iconPng));
  }

  @override
  Widget build(BuildContext context) {
    final maxW = (MediaQuery.sizeOf(context).width - 96).clamp(260.0, 520.0);
    final maxH = (MediaQuery.sizeOf(context).height - 150).clamp(280.0, 620.0);
    return AlertDialog(
      title: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.image_search_rounded, size: 20, color: AppColors.green),
        ),
        const SizedBox(width: 10),
        const Expanded(child: Text('从截图识别游戏')),
      ]),
      content: SizedBox(
        width: maxW,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('选一张游戏截图（桌面图标、主界面或启动画面都可以）。识别全部在本机离线完成，截图不会上传。', style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.55)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _chooseScreenshot,
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(_busy ? '正在读取并识别…' : (_path == null ? '选择截图…' : '换一张截图…')),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(fontSize: 12.5, color: AppColors.red, height: 1.45)),
              ],
              if (_path != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 150,
                    color: AppColors.bg,
                    alignment: Alignment.center,
                    child: Image.file(File(_path!), fit: BoxFit.contain, errorBuilder: (_, _, _) => const Text('图片预览失败', style: TextStyle(fontSize: 12, color: AppColors.muted))),
                  ),
                ),
                const SizedBox(height: 8),
                if (_ocrNote != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(10)),
                    child: Text(_ocrNote!, style: const TextStyle(fontSize: 12, color: AppColors.amber, height: 1.5)),
                  )
                else if (_matches.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(10)),
                    child: const Text('截图里没有认出内置字典里的二游。可以在下面手动填写游戏名，图标仍会从上方的文字位置裁一个方形。', style: TextStyle(fontSize: 12, color: AppColors.amber, height: 1.5)),
                  )
                else ...[
                  const Text('识别到的游戏（点一个改用它的名称和图标位置）：', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (var i = 0; i < _matches.length; i++)
                      ChoiceChip(
                        label: Text(_matches[i].entry.name),
                        selected: _matchIndex == i,
                        onSelected: (_) => _selectMatch(i),
                        tooltip: '截图里读到「${_matches[i].text}」',
                      ),
                  ]),
                ],
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                maxLength: 40,
                decoration: const InputDecoration(labelText: '游戏名称（识别结果，可修改）', hintText: '例如 原神', counterText: ''),
                onChanged: (_) {
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 10),
              Row(children: [
                Container(
                  width: 64,
                  height: 64,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(16)),
                  child: _iconBusy
                      ? const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                      : (_iconPng == null
                          ? const Icon(Icons.sports_esports_rounded, size: 30, color: AppColors.green)
                          : Image.memory(_iconPng!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.sports_esports_rounded, size: 30, color: AppColors.green))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('图标预览', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(
                      _path == null
                          ? '选择截图后，会自动从文字上方裁一块方形图标。'
                          : (_iconPng == null && !_iconBusy ? '这次没能裁出图标；仍然可以用识别到的名称添加游戏。' : '图标是从截图里裁的方形区域；名称和图标之后都可以改。'),
                      style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45),
                    ),
                  ]),
                ),
              ]),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _confirm,
          child: const Text('使用这个结果'),
        ),
      ],
    );
  }
}
