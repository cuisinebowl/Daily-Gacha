import 'package:material_ui/material_ui.dart';

import '../core/calendar.dart';
import 'theme.dart';

/// 应用内弹窗：名称、刷新时间、删除确认都用同一套表单风格。
class TextPromptDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String? initialValue;
  final String confirmLabel;
  final int? maxLength;
  const TextPromptDialog({super.key, required this.title, required this.hint, this.initialValue, this.confirmLabel = '保存', this.maxLength});

  @override
  State<TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<TextPromptDialog> {
  late final TextEditingController _c = TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _c.text.trim();
    if (v.isEmpty) {
      setState(() => _error = '请填写名称');
      return;
    }
    if (widget.maxLength != null && v.length > widget.maxLength!) {
      setState(() => _error = '最多 ${widget.maxLength} 个字');
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: _c,
            autofocus: true,
            maxLength: widget.maxLength,
            decoration: InputDecoration(hintText: widget.hint, errorText: _error, counterText: ''),
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 6),
          const Text('之后可以随时改名或移除。', style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

Future<String?> promptText(BuildContext context, {required String title, required String hint, String? initialValue, String confirmLabel = '保存', int? maxLength}) {
  return showDialog<String>(
    context: context,
    builder: (_) => TextPromptDialog(title: title, hint: hint, initialValue: initialValue, confirmLabel: confirmLabel, maxLength: maxLength),
  );
}

Future<bool> confirmDialog(BuildContext context, {required String title, required String message, String confirmLabel = '确定', bool destructive = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 400, child: Text(message, style: const TextStyle(fontSize: 14, height: 1.6))),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: AppColors.red) : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// 每款游戏自己的每日刷新时间：常用时间一点即选，也可以填任意 HH:mm。
/// 不提供「留空继承全局」——从这一版起每款游戏都保存自己的时间。
class GameResetDialog extends StatefulWidget {
  final String gameName;
  final int initialMinute;
  final DateTime? now;
  const GameResetDialog({super.key, required this.gameName, required this.initialMinute, this.now});

  @override
  State<GameResetDialog> createState() => _GameResetDialogState();
}

class _GameResetDialogState extends State<GameResetDialog> {
  static const _presets = [0, 240, 300, 720, 1260];
  late final TextEditingController _c = TextEditingController(text: formatMinute(widget.initialMinute));
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _pickPreset(int m) {
    setState(() {
      _c.text = formatMinute(m);
      _error = null;
    });
  }

  void _submit() {
    final parsed = tryParseHhmm(_c.text);
    if (parsed == null) {
      setState(() => _error = '请输入 00:00–23:59，例如 04:00');
      return;
    }
    Navigator.of(context).pop<int>(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final parsed = tryParseHhmm(_c.text);
    final now = widget.now ?? DateTime.now();
    return AlertDialog(
      title: Text('「${widget.gameName}」的每日刷新时间'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('每天过了这个时刻，这款游戏的每日奖励就刷新到新的一天。只影响这一款游戏。', style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6)),
          const SizedBox(height: 14),
          const Text('常用时间', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in _presets)
              ChoiceChip(
                label: Text(m == parsed ? '${formatMinute(m)}（当前）' : formatMinute(m)),
                selected: m == parsed,
                onSelected: (_) => _pickPreset(m),
                selectedColor: AppColors.greenSoft,
                backgroundColor: Colors.white.withValues(alpha: 0.6),
                side: BorderSide(color: m == parsed ? AppColors.green : AppColors.line),
                labelStyle: TextStyle(fontSize: 13, color: m == parsed ? AppColors.green : AppColors.ink, fontWeight: m == parsed ? FontWeight.w700 : FontWeight.w500),
              ),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            decoration: InputDecoration(labelText: '自定义时间（24 小时制 HH:mm）', hintText: '例如 06:00', errorText: _error),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 10),
          Text(
            parsed == null ? '输入合法的 HH:mm 后，这里会预览下一次刷新。' : '下一次刷新：${formatResetDateTime(nextResetAfter(now, parsed), now: now)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green),
          ),
          const SizedBox(height: 8),
          const Text('修改只影响之后的操作；已经确认或补记的日期不会改写。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

Future<int?> promptGameResetMinute(BuildContext context, {required String gameName, required int initialMinute, DateTime? now}) {
  return showDialog<int>(
    context: context,
    builder: (_) => GameResetDialog(gameName: gameName, initialMinute: initialMinute, now: now),
  );
}

/// 页面共用的页头：图标 + 标题 + 副标题。
class PageHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> trailing;
  const PageHeader({super.key, required this.icon, required this.title, required this.subtitle, this.trailing = const []});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: AppColors.green, size: 24),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: AppColors.ink)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 13.5, color: AppColors.muted, height: 1.45)),
        ]),
      ),
      ...trailing,
    ]);
  }
}

/// 小号状态胶囊。
class Pill extends StatelessWidget {
  final String text;
  final Color foreground;
  final Color background;
  final IconData? icon;
  const Pill({super.key, required this.text, required this.foreground, required this.background, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: icon == null ? 9 : 8, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: foreground), const SizedBox(width: 4)],
        Text(text, style: TextStyle(color: foreground, fontSize: 12, fontWeight: FontWeight.w600, height: 1.25)),
      ]),
    );
  }
}
