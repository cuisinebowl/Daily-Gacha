import 'package:material_ui/material_ui.dart';

import '../core/calendar.dart';
import 'theme.dart';

/// 应用内弹窗：名称、重置时间、删除确认都用同一个表单。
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

/// 编辑重置时间：空 = 继承；只有合法的 HH:mm 才保存。
class ResetTimeDialog extends StatefulWidget {
  final String scopeLabel;
  final int? currentValue;
  final int inheritedMinute;
  final String inheritedFromLabel;
  const ResetTimeDialog({super.key, required this.scopeLabel, required this.currentValue, required this.inheritedMinute, required this.inheritedFromLabel});

  @override
  State<ResetTimeDialog> createState() => _ResetTimeDialogState();
}

class _ResetTimeDialogState extends State<ResetTimeDialog> {
  late final TextEditingController _c = TextEditingController(text: widget.currentValue == null ? '' : formatMinute(widget.currentValue!));
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _c.text.trim();
    if (raw.isEmpty) {
      Navigator.of(context).pop<({int? minute})>((minute: null));
      return;
    }
    final parsed = tryParseHhmm(raw);
    if (parsed == null) {
      setState(() => _error = '请输入 00:00–23:59，例如 04:00；留空表示继承');
      return;
    }
    Navigator.of(context).pop<({int? minute})>((minute: parsed));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.scopeLabel}的重置时间'),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('每日重置时刻按 24 小时制填写。过了这一刻，就算作新的一天。', style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            decoration: InputDecoration(hintText: '例如 04:00', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text('留空 = 继承${widget.inheritedFromLabel}（${formatMinute(widget.inheritedMinute)}）', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 8),
          const Text('修改只影响之后的操作；已经确认或补记的日期不会改写。', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

Future<({int? minute})?> promptResetMinute(BuildContext context, {required String scopeLabel, required int? currentValue, required int inheritedMinute, required String inheritedFromLabel}) {
  return showDialog<({int? minute})>(
    context: context,
    builder: (_) => ResetTimeDialog(scopeLabel: scopeLabel, currentValue: currentValue, inheritedMinute: inheritedMinute, inheritedFromLabel: inheritedFromLabel),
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
