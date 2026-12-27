import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../core/calendar.dart';
import '../data/local_store.dart';
import '../discovery/game_dictionary.dart';
import '../platform/platform_models.dart';
import 'calendar_page.dart';
import 'dialogs.dart';
import 'discovery_dialog.dart';
import 'game_bits.dart';
import 'installed_apps_dialog.dart';
import 'settings_page.dart';
import 'theme.dart';

/// 打开某款游戏的每日刷新时间对话框；只写回这一款游戏。
Future<void> _editGameReset(BuildContext context, AppController controller, GameRow game) async {
  final picked = await promptGameResetMinute(context, gameName: game.name, initialMinute: game.resetMinute, now: controller.now);
  if (picked != null) controller.setGameReset(game, picked);
}

/// 游戏名称旁的刷新时间胶囊：显示这款游戏自己的时间，点一下即可修改。
class _ResetTimeButton extends StatelessWidget {
  final int minute;
  final String tooltip;
  final VoidCallback onPressed;
  const _ResetTimeButton({required this.minute, required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.schedule_outlined, size: 16),
        label: Text('每日 ${formatMinute(minute)} 刷新'),
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: AppColors.green,
          side: BorderSide(color: AppColors.green.withValues(alpha: 0.55)),
          textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// 应用外壳：左侧导航 + 中间内容 + 右侧账号明细。
/// 宽度不足 980 时把右侧面板折叠到下方（Android 手机竖屏走这条路径）。
class HomePage extends StatefulWidget {
  final AppController controller;
  const HomePage({super.key, required this.controller});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _section = 0; // 0 = 今日, 1 = 设置, 2 = 日历
  String? _selectedGameId;
  String? _lastMessage;
  final _scaffoldKey = GlobalKey<ScaffoldMessengerState>();

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.startTicker();
    _selectedGameId = c.games.isEmpty ? null : c.games.first.id;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从游戏或系统「使用情况访问」页面切回来：重新看授权状态，并补采期间的启动。
    if (state == AppLifecycleState.resumed) unawaited(c.onAppResumed());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _showMessageIfAny() {
    final msg = c.lastMessage;
    if (msg != null && msg != _lastMessage) {
      _lastMessage = msg;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final m = _scaffoldKey.currentState;
        m?.hideCurrentSnackBar();
        m?.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));
        c.clearMessage();
      });
    }
  }

  Future<void> _addGameDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _GameSetupDialog(controller: c, gameId: null, onCreated: (id) {
        if (mounted) {
          setState(() {
            _selectedGameId = id;
            _section = 0;
          });
        }
      }),
    );
  }

  /// 打开「发现本机游戏」；若用户在里面选择改为手动输入，就接上原来的手动添加对话框。
  Future<void> _openDiscoveryDialog() async {
    final wantManual = await showDialog<bool>(context: context, builder: (_) => DiscoveryDialog(controller: c));
    if (wantManual == true && mounted) await _addGameDialog();
  }

  void _openGameEditor(GameRow game) {
    showDialog<void>(context: context, builder: (_) => _GameSetupDialog(controller: c, gameId: game.id));
  }

  Future<void> _deleteSelected(GameRow game) async {
    final ok = await confirmDialog(
      context,
      title: '从清单移除「${game.name}」？',
      message: '游戏、区服与账号会从每日清单里消失。已经写下的确认和补记历史会保留在本地数据中。',
      confirmLabel: '移除',
      destructive: true,
    );
    if (ok && mounted) {
      c.deleteGame(game);
      setState(() => _selectedGameId = c.games.isEmpty ? null : c.games.first.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    _showMessageIfAny();
    final games = c.games;
    final selected = games.where((g) => g.id == _selectedGameId).firstOrNull ?? games.firstOrNull;
    return ScaffoldMessenger(
      key: _scaffoldKey,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1020;
            if (!wide) {
              return Column(children: [
                _TopBar(section: _section, onSelect: (i) => setState(() => _section = i), onAdd: _addGameDialog),
                const Divider(height: 1),
                Expanded(
                  child: _section == 2
                      ? CalendarPage(controller: c, embedded: true)
                      : (_section == 0
                          ? (selected == null
                              ? _EmptyState(onDiscover: _openDiscoveryDialog, onManual: _addGameDialog)
                              : _MobileToday(controller: c, selectedId: selected.id, onSelect: (id) => setState(() => _selectedGameId = id), onAdd: _addGameDialog, onDiscover: _openDiscoveryDialog))
                          : SettingsPage(controller: c, onOpenDiscovery: _openDiscoveryDialog, onOpenManualAdd: _addGameDialog)),
                ),
              ]);
            }
            return Row(children: [
              _SideRail(section: _section, onSelect: (i) => setState(() => _section = i)),
              Expanded(
                child: _section == 2
                    ? CalendarPage(controller: c)
                    : (_section == 0
                    ? _TodayScreen(
                        controller: c,
                        selectedId: selected?.id,
                        onSelect: (id) => setState(() => _selectedGameId = id),
                        onAdd: _addGameDialog,
                        onDiscover: _openDiscoveryDialog,
                        onEdit: selected == null ? null : () => _openGameEditor(selected),
                        onDelete: selected == null ? null : () => _deleteSelected(selected),
                      )
                    : SettingsPage(controller: c, onOpenDiscovery: _openDiscoveryDialog, onOpenManualAdd: _addGameDialog)),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

/// 桌面左侧导航栏。
class _SideRail extends StatelessWidget {
  final int section;
  final ValueChanged<int> onSelect;
  const _SideRail({required this.section, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 208,
      color: AppColors.surface,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(22, 26, 22, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _BrandMark(size: 38),
            SizedBox(height: 12),
            Text('每日二游', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
            Text('Daily Gacha', style: TextStyle(fontSize: 12, color: AppColors.muted, letterSpacing: 0.6)),
          ]),
        ),
        _navItem(0, Icons.checklist_rounded, '今日清单'),
        _navItem(2, Icons.calendar_month_rounded, '日历'),
        _navItem(1, Icons.tune_rounded, '设置'),
        const Spacer(),
        Container(
          margin: const EdgeInsets.all(18),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(14)),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Icon(Icons.wifi_off_rounded, size: 15, color: AppColors.green), SizedBox(width: 6), Text('离线可用', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green))]),
            SizedBox(height: 6),
            Text('所有记录只保存在这台设备上。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
          ]),
        ),
      ]),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final active = section == index;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: active ? AppColors.greenSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onSelect(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(children: [
              Icon(icon, size: 20, color: active ? AppColors.green : AppColors.muted),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(fontSize: 14.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? AppColors.green : AppColors.ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  final double size;
  const _BrandMark({this.size = 40});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: AppColors.green, borderRadius: BorderRadius.circular(size * 0.32)),
      child: Icon(Icons.notifications_none_rounded, size: size * 0.55, color: const Color(0xFFF7F2E4)),
    );
  }
}

/// 窄屏顶栏。
class _TopBar extends StatelessWidget {
  final int section;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  const _TopBar({required this.section, required this.onSelect, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(children: [
        const _BrandMark(size: 34),
        const SizedBox(width: 10),
        const Text('每日二游', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const Spacer(),
        TextButton(onPressed: () => onSelect(0), child: Text('今日', style: TextStyle(fontWeight: section == 0 ? FontWeight.w800 : FontWeight.w500))),
        TextButton(onPressed: () => onSelect(2), child: Text('日历', style: TextStyle(fontWeight: section == 2 ? FontWeight.w800 : FontWeight.w500))),
        TextButton(onPressed: () => onSelect(1), child: Text('设置', style: TextStyle(fontWeight: section == 1 ? FontWeight.w800 : FontWeight.w500))),
        if (section == 0) IconButton(onPressed: onAdd, tooltip: '添加游戏', icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.green)),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onDiscover;
  final VoidCallback onManual;
  const _EmptyState({required this.onDiscover, required this.onManual});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(26)),
              child: const Icon(Icons.playlist_add_check_circle_outlined, size: 42, color: AppColors.green),
            ),
            const SizedBox(height: 22),
            const Text('今天要玩的，还没列上来', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Text('添加一款在玩的游戏，或先让工具找找这台设备上装了哪些。\n之后每天只要做一次确认：每日奖励领完了吗？', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.7)),
            const SizedBox(height: 22),
            Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
              FilledButton.icon(onPressed: onDiscover, icon: const Icon(Icons.travel_explore_rounded, size: 19), label: const Text('发现本机游戏')),
              OutlinedButton.icon(onPressed: onManual, icon: const Icon(Icons.add_rounded, size: 19), label: const Text('手动添加游戏')),
            ]),
            const SizedBox(height: 14),
            const Text('发现只列出候选，由你点「纳入清单」才会加入；找不到也可以直接手动添加。', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6)),
          ]),
        ),
      ),
    );
  }
}

/// 桌面主区：标题 + 游戏今日总览 + 选中游戏的账号列表。
class _TodayScreen extends StatelessWidget {
  final AppController controller;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onDiscover;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool embedded;
  const _TodayScreen({
    required this.controller,
    required this.selectedId,
    required this.onSelect,
    required this.onAdd,
    required this.onDiscover,
    this.onEdit,
    this.onDelete,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final games = c.games;
    final selected = games.where((g) => g.id == selectedId).firstOrNull;
    return Column(children: [
      Container(
        padding: EdgeInsets.fromLTRB(embedded ? 20 : 32, embedded ? 18 : 28, 24, 18),
        color: AppColors.bg,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('今日清单', style: TextStyle(fontSize: embedded ? 24 : 29, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                const SizedBox(height: 5),
                Text('${c.naturalDateLabel} · 各游戏按自己的时间刷新', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              ]),
            ),
            if (!embedded) ...[
              const SizedBox(width: 12),
              OutlinedButton.icon(onPressed: onDiscover, icon: const Icon(Icons.travel_explore_rounded, size: 18), label: const Text('发现本机游戏')),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add_rounded, size: 19), label: const Text('添加游戏')),
            ],
          ]),
          if (embedded)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add_rounded, size: 19), label: const Text('添加游戏')),
                OutlinedButton.icon(onPressed: onDiscover, icon: const Icon(Icons.travel_explore_rounded, size: 18), label: const Text('发现本机游戏')),
              ]),
            ),
        ]),
      ),
      if (selected == null)
        Expanded(child: _EmptyState(onDiscover: onDiscover, onManual: onAdd))
      else
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(embedded ? 16 : 32, 8, embedded ? 16 : 32, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: embedded
                    ? Column(children: [
                        _GameChips(controller: c, games: games, selectedId: selected.id, onSelect: onSelect),
                        const SizedBox(height: 14),
                        _GameCard(controller: c, game: selected, onEdit: onEdit, onDelete: onDelete, compact: true),
                      ])
                    : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(
                          width: 316,
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            _GameChips(controller: c, games: games, selectedId: selected.id, onSelect: onSelect, vertical: true),
                            if (onEdit != null) ...[
                              const SizedBox(height: 12),
                              _SelectedGameCard(controller: c, game: selected, onEdit: onEdit!, onDelete: onDelete),
                            ],
                          ]),
                        ),
                        const SizedBox(width: 26),
                        Expanded(child: _GameCard(controller: c, game: selected, onEdit: onEdit, onDelete: onDelete)),
                      ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// 手机版今日页：先选游戏，再在下方展示该游戏。
class _MobileToday extends StatelessWidget {
  final AppController controller;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onDiscover;
  const _MobileToday({required this.controller, required this.selectedId, required this.onSelect, required this.onAdd, required this.onDiscover});

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_HomePageState>();
    return _TodayScreen(
      controller: controller,
      selectedId: selectedId,
      onSelect: onSelect,
      onAdd: onAdd,
      onDiscover: onDiscover,
      onEdit: () {
        final g = controller.games.where((g) => g.id == selectedId).firstOrNull;
        if (g != null) state?._openGameEditor(g);
      },
      onDelete: () {
        final g = controller.games.where((g) => g.id == selectedId).firstOrNull;
        if (g != null) state?._deleteSelected(g);
      },
      embedded: true,
    );
  }
}

class _GameChips extends StatelessWidget {
  final AppController controller;
  final List<GameRow> games;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final bool vertical;
  const _GameChips({required this.controller, required this.games, required this.selectedId, required this.onSelect, this.vertical = false});

  @override
  Widget build(BuildContext context) {
    if (vertical) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text('我的游戏', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.4)),
        ),
        for (final g in games) Padding(padding: const EdgeInsets.only(bottom: 8), child: _tile(context, g)),
      ]);
    }
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: games.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => _chip(games[i]),
      ),
    );
  }

  Widget _tile(BuildContext context, GameRow g) {
    final active = g.id == selectedId;
    final s = controller.summaryFor(g);
    return Material(
      color: active ? AppColors.surface : AppColors.surface.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onSelect(g.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? AppColors.green : AppColors.line, width: active ? 1.4 : 1),
          ),
          child: Row(children: [
            Container(width: 4, height: 30, decoration: BoxDecoration(color: active ? AppColors.green : AppColors.line, borderRadius: BorderRadius.circular(4))),
            const SizedBox(width: 10),
            GameAvatar(controller: controller, game: g, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                const SizedBox(height: 2),
                Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('每日 ${formatMinute(g.resetMinute)} 刷新', style: TextStyle(fontSize: 11.5, color: active ? AppColors.green : AppColors.muted)),
                  // 启动提示只挂在游戏上，不挂在任何账号上。
                  if (controller.launchedOn(g, controller.dayKeyFor(g))) const LaunchHint(dense: true),
                ]),
              ]),
            ),
            const SizedBox(width: 6),
            Text('${s.done}/${s.total}', style: TextStyle(fontSize: 12.5, color: s.total > 0 && s.done == s.total ? AppColors.green : AppColors.muted, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }

  Widget _chip(GameRow g) {
    final active = g.id == selectedId;
    return Material(
      color: active ? AppColors.green : AppColors.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onSelect(g.id),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            GameAvatar(controller: controller, game: g, size: 28),
            const SizedBox(width: 7),
            Text(g.name, style: TextStyle(fontSize: 14, color: active ? Colors.white : AppColors.ink, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
            if (controller.launchedOn(g, controller.dayKeyFor(g))) ...[
              const SizedBox(width: 6),
              const LaunchHint(dense: true),
            ],
          ]),
        ),
      ),
    );
  }
}

/// 左栏下半：选中游戏的摘要与设置入口。
class _SelectedGameCard extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  const _SelectedGameCard({required this.controller, required this.game, required this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final s = controller.summaryFor(game);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          GameAvatar(controller: controller, game: game, size: 40),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(game.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              if (controller.launchedOn(game, controller.dayKeyFor(game)))
                const Padding(padding: EdgeInsets.only(top: 4), child: LaunchHint()),
            ]),
          ),
          if (s.total > 0 && s.done == s.total) const Pill(text: '今日完成', foreground: AppColors.green, background: AppColors.greenSoft),
        ]),
        const SizedBox(height: 8),
        Text(s.total == 0 ? '还没有区服或账号' : '今日已确认 ${s.done} / ${s.total} 个账号', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _ResetTimeButton(
            minute: game.resetMinute,
            tooltip: '修改「${game.name}」的每日刷新时间',
            onPressed: () => _editGameReset(context, controller, game),
          ),
          Text('下次刷新：${controller.nextResetLabelForGame(game)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.tune_rounded, size: 16), label: const Text('编辑游戏')),
          if (onDelete != null) ...[
            const SizedBox(width: 6),
            IconButton(onPressed: onDelete, tooltip: '移除游戏', icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.muted)),
          ],
        ]),
      ]),
    );
  }
}

/// 选中游戏的详情：区服 → 账号，每个账号一张可确认的卡。
class _GameCard extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool compact;
  const _GameCard({required this.controller, required this.game, this.onEdit, this.onDelete, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (compact)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GameAvatar(controller: c, game: game, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(game.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                  if (c.launchedOn(game, c.dayKeyFor(game)))
                    const Padding(padding: EdgeInsets.only(top: 4), child: LaunchHint()),
                ]),
              ),
              if (onEdit != null) OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.tune_rounded, size: 16), label: const Text('管理')),
              if (onDelete != null) IconButton(onPressed: onDelete, tooltip: '移除游戏', icon: const Icon(Icons.delete_outline_rounded, color: AppColors.muted)),
            ]),
            const SizedBox(height: 6),
            Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _ResetTimeButton(
                minute: game.resetMinute,
                tooltip: '修改「${game.name}」的每日刷新时间',
                onPressed: () => _editGameReset(context, c, game),
              ),
              Text('下次刷新：${c.nextResetLabelForGame(game)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ]),
        ),
      if (game.servers.isEmpty)
        _SetupPrompt(game: game, onEdit: onEdit)
      else
        for (final server in game.servers) ...[
          _ServerBlock(controller: c, game: game, server: server, onEdit: onEdit),
          const SizedBox(height: 18),
        ],
    ]);
  }
}

class _SetupPrompt extends StatelessWidget {
  final GameRow game;
  final VoidCallback? onEdit;
  const _SetupPrompt({required this.game, this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.account_tree_outlined, color: AppColors.green, size: 26),
        const SizedBox(height: 12),
        Text('给「${game.name}」加上区服和账号', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('每日奖励按账号记录。先建一个区服（只有一个区服也可以），再把要玩的账号加进去。', style: TextStyle(fontSize: 13.5, color: AppColors.muted, height: 1.6)),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: onEdit, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('设置区服和账号')),
      ]),
    );
  }
}

class _ServerBlock extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final ServerRow server;
  final VoidCallback? onEdit;
  const _ServerBlock({required this.controller, required this.game, required this.server, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final dayLabel = c.dayKeyFor(game);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Row(children: [
          const Icon(Icons.dns_outlined, size: 17, color: AppColors.muted),
          const SizedBox(width: 7),
          Expanded(child: Text(server.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          Text(formatShortDay(dayLabel), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      ),
      const SizedBox(height: 8),
      if (server.accounts.isEmpty)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
          child: Row(children: [
            const Expanded(child: Text('这个区服还没有账号', style: TextStyle(fontSize: 13.5, color: AppColors.muted))),
            TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.person_add_alt_1_outlined, size: 17), label: const Text('添加账号')),
          ]),
        )
      else
        for (final account in server.accounts) ...[
          _AccountCard(controller: c, game: game, server: server, account: account),
          const SizedBox(height: 10),
        ],
    ]);
  }
}

/// 单个账号今天的卡片：唯一的大动作是确认「每日奖励已领完」。
class _AccountCard extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final ServerRow server;
  final AccountRow account;
  const _AccountCard({required this.controller, required this.game, required this.server, required this.account});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final v = c.viewFor(game, account);
    final done = v.done;
    // 账号级状态只表达「有没有亲手确认/补记」；启动提示是游戏级的，不在这里出现。
    const Color accent = AppColors.muted;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: done ? const Color(0xFFF2F8F3) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: done ? const Color(0xFFB8D5C2) : AppColors.line, width: done ? 1.4 : 1),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: done ? AppColors.green : AppColors.greenSoft, shape: BoxShape.circle),
            child: done ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : Text(account.name.isEmpty ? '?' : account.name.characters.first, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.green)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(account.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          Pill(
            text: v.statusLabel,
            foreground: done ? AppColors.green : accent,
            background: done ? AppColors.greenSoft : AppColors.bg,
            icon: done ? Icons.check_circle_rounded : null,
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          if (!done)
            FilledButton.icon(
              onPressed: () => c.markDone(game, server, account),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('每日奖励已领完'),
            )
          else
            OutlinedButton.icon(
              onPressed: () => c.withdraw(game, server, account),
              icon: const Icon(Icons.undo_rounded, size: 17),
              label: const Text('撤回'),
            ),
          if (!done) ...[
            const SizedBox(width: 6),
            TextButton(
              onPressed: () => showDialog<void>(context: context, builder: (_) => _HowToDialog(controller: c, game: game, server: server, account: account)),
              child: const Text('没领完 / 补记'),
            ),
          ],
        ]),
        if (!done && v.withdrawn) ...[
          const SizedBox(height: 2),
          const Text('今天之前确认过，现已撤回；重新确认即可。', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
        const SizedBox(height: 8),
        _Footline(controller: c, game: game, server: server, account: account, view: v),
      ]),
    );
  }
}

/// 卡片底部：昨日补记的可发现入口 + 按生效规则算出的小字。
class _Footline extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final ServerRow server;
  final AccountRow account;
  final AccountDayView view;
  const _Footline({required this.controller, required this.game, required this.server, required this.account, required this.view});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final v = view;
    final yesterdayDone = v.yesterdaysConfirmation?.completed == true;
    final madeUp = v.madeUp;
    return Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (madeUp)
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Pill(text: '昨日已补记', foreground: AppColors.green, background: AppColors.greenSoft, icon: Icons.history_rounded),
          const SizedBox(width: 4),
          InkWell(
            onTap: () => c.withdrawMakeup(game, server, account),
            borderRadius: BorderRadius.circular(6),
            child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4), child: Text('撤回补记', style: TextStyle(fontSize: 12, color: AppColors.muted, decoration: TextDecoration.underline))),
          ),
        ])
      else if (v.yesterdaysMakeup != null)
        const Pill(text: '昨日已撤回补记', foreground: AppColors.muted, background: AppColors.bg)
      else if (!yesterdayDone)
        InkWell(
          onTap: () => showDialog<void>(context: context, builder: (_) => _MakeupDialog(controller: c, game: game, server: server, account: account)),
          borderRadius: BorderRadius.circular(6),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Text('昨天没来得及确认？补记', style: TextStyle(fontSize: 12.5, color: AppColors.green, fontWeight: FontWeight.w600)),
          ),
        )
      else
        const Text('昨天已完成', style: TextStyle(fontSize: 12, color: AppColors.muted)),
    ]);
  }
}

/// 解释三种情况：没玩、玩了没领完、昨天忘了确认（补记）。
/// 这三种都不写「已完成」；只有点「每日奖励已领完」才会写确认。
class _HowToDialog extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final ServerRow server;
  final AccountRow account;
  const _HowToDialog({required this.controller, required this.game, required this.server, required this.account});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final today = c.dayKeyFor(game);
    return AlertDialog(
      title: const Text('今天还没确认？'),
      content: SizedBox(
        width: 430,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('账号：${account.name}　·　记录日期：$today', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 14),
          const _OptionRow(icon: Icons.done_all_rounded, title: '每天领完了', text: '直接关闭本窗口，点卡片上的「每日奖励已领完」。'),
          const Divider(height: 20),
          const _OptionRow(icon: Icons.radio_button_unchecked_rounded, title: '今天没玩，或玩了但每日奖励没领完', text: '什么都不用点，保持「尚未确认」就是真实的未完成状态。'),
          const Divider(height: 20),
          const _OptionRow(icon: Icons.history_rounded, title: '今天已经领完，但昨天忘了确认', text: '点下面的按钮给昨天补记。昨天的「未完成」记录会原样保留，同时记为已补记。'),
          if (today != c.dayKeyFor(game)) const SizedBox(height: 8),
          const SizedBox(height: 10),
          const Text('第一版不自动判断有没有领奖：游戏启动过只说明打开过，不能代表某个账号领完奖励。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('知道了')),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            c.makeUp(game, server, account);
          },
          icon: const Icon(Icons.history_rounded, size: 17),
          label: const Text('给昨天补记'),
        ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _OptionRow({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 19, color: AppColors.green)),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55)),
        ]),
      ),
    ]);
  }
}

/// 补记昨天的二次确认：写清会记录哪一天、原记录保留。
class _MakeupDialog extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final ServerRow server;
  final AccountRow account;
  const _MakeupDialog({required this.controller, required this.game, required this.server, required this.account});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final today = c.serviceDayFor(game);
    final y = dayKey(DateTime(today.year, today.month, today.day - 1));
    final yDone = c.store.confirmWinner(account.id, y)?.completed == true;
    return AlertDialog(
      title: const Text('给昨天补记'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('账号：${account.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Text('将给 ${formatShortDay(y)}（$y）补记「每日奖励已领完」。', style: const TextStyle(fontSize: 14, height: 1.6)),
          const SizedBox(height: 8),
          Text(
            yDone ? '这一天此前已经确认过，不需要再补记。' : '昨天原本的记录（未完成 / 未确认）会原样保留；补记是一条单独的记录，可以撤回。不会改动今天的状态。',
            style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text('只支持补记上一个已结束的每日窗口；更早的日期不在第一版范围内。', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(
          onPressed: yDone
              ? null
              : () {
                  Navigator.of(context).pop();
                  c.makeUp(game, server, account);
                },
          child: const Text('确认补记'),
        ),
      ],
    );
  }
}

/// 添加游戏时的一步式设置：只填游戏名、区服名、账号名，就能开始用。
class _GameSetupDialog extends StatefulWidget {
  final AppController controller;
  final String? gameId; // null = 新建
  final ValueChanged<String>? onCreated;
  const _GameSetupDialog({required this.controller, this.gameId, this.onCreated});

  @override
  State<_GameSetupDialog> createState() => _GameSetupDialogState();
}

class _GameSetupDialogState extends State<_GameSetupDialog> {
  late final String? _gameId = widget.gameId;
  final _gameName = TextEditingController();
  final _editName = TextEditingController();
  final _serverName = TextEditingController();
  final _accountName = TextEditingController(text: '主账号');
  final _pathController = TextEditingController();
  int _newGameResetMinute = defaultResetMinute;
  String? _error;

  // ---- 新建游戏时的识别辅助（都可选） ----
  DiscoveryCandidate? _candidate; // Windows 路径识别出的程序 / 目录
  bool _inspecting = false;
  String? _pathHint;
  InstalledApp? _app; // Android 从已安装应用里选的应用
  Uint8List? _iconBytes; // 图标预览
  String? _iconSource; // 预览图标的来源说明
  bool _editIconBusy = false;
  String? _editMsg; // 编辑已有游戏时的提示（改名 / 换图标）
  bool _editError = false;

  ButtonStyle get _smallOutlined => OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontFamily: 'Microsoft YaHei', fontSize: 12.5, fontWeight: FontWeight.w600),
      );

  @override
  void initState() {
    super.initState();
    final current = widget.controller.games.where((g) => g.id == _gameId).firstOrNull;
    if (current != null) _editName.text = current.name;
    // 改名、改刷新时间、加减区服后，弹窗里的内容也跟着刷新，不再显示旧值。
    widget.controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _gameName.dispose();
    _editName.dispose();
    _serverName.dispose();
    _accountName.dispose();
    _pathController.dispose();
    super.dispose();
  }

  GameRow? get _game => widget.controller.games.where((g) => g.id == _gameId).firstOrNull;

  void _setIconPreview(String? source, Uint8List? bytes) {
    _iconSource = bytes == null ? null : source;
    _iconBytes = bytes;
  }

  /// Windows：识别输入框里的程序或目录路径，识别出候选就顺手填好名称和图标。
  Future<void> _inspectPath() async {
    final raw = _pathController.text.trim();
    if (raw.isEmpty) {
      setState(() => _pathHint = '先粘贴或选择一个程序 / 安装目录的路径');
      return;
    }
    setState(() {
      _inspecting = true;
      _pathHint = null;
      _error = null;
    });
    final r = await widget.controller.inspectManualPath(raw);
    if (!mounted) return;
    Uint8List? bytes;
    if (r != null && r.iconPng != null) {
      // 图标文件很小；同步读出来，避免为了预览再等一轮真实文件 IO。
      try {
        final f = File(r.iconPng!);
        if (f.existsSync()) bytes = f.readAsBytesSync();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _inspecting = false;
      if (r == null) {
        _candidate = null;
        _pathHint = '没能从这个路径认出游戏。可以照常手动填写名称添加；只是不会绑定启动记录。';
        _setIconPreview(null, null);
      } else {
        _candidate = r;
        _app = null;
        _gameName.text = r.name;
        _pathHint = '${r.recognized ? '已识别为「${r.name}」' : '已从程序信息读到名称「${r.name}」'}：${r.detail}';
        _setIconPreview('图标来自这个程序', bytes);
      }
    });
  }

  Future<void> _browseProgram() async {
    final p = await widget.controller.pickProgram();
    if (p == null || !mounted) return;
    _pathController.text = p;
    await _inspectPath();
  }

  Future<void> _browseDirectory() async {
    final p = await widget.controller.pickDirectory();
    if (p == null || !mounted) return;
    _pathController.text = p;
    await _inspectPath();
  }

  /// Android：从全部已安装应用里挑一个（不管系统有没有把它标成「游戏」）。
  Future<void> _pickInstalledApp() async {
    final app = await showDialog<InstalledApp>(context: context, builder: (_) => InstalledAppsDialog(controller: widget.controller));
    if (app == null || !mounted) return;
    Uint8List? bytes;
    if (app.iconPng != null && app.iconPng!.startsWith('b64:')) {
      try {
        bytes = base64Decode(app.iconPng!.substring(4));
      } catch (_) {}
    }
    setState(() {
      _app = app;
      _candidate = null;
      _pathHint = null;
      _pathController.clear();
      _gameName.text = matchDictionaryByName(app.label)?.name ?? app.label;
      _error = null;
      _setIconPreview('图标来自已安装应用', bytes);
    });
  }

  /// 编辑已有游戏：保存新名字。只改游戏名，不动区服、账号和确认历史。
  void _saveEditName() {
    final gid = _gameId;
    if (gid == null) return;
    final latest = widget.controller.games.where((g) => g.id == gid).firstOrNull;
    if (latest == null) return;
    final name = _editName.text.trim();
    if (name.isEmpty) {
      setState(() {
        _editMsg = '游戏名称不能为空';
        _editError = true;
      });
      return;
    }
    if (name == latest.name) {
      setState(() {
        _editMsg = '名称没有变化';
        _editError = false;
      });
      return;
    }
    try {
      widget.controller.renameGame(latest, name);
      if (!mounted) return;
      setState(() {
        _editMsg = '已把游戏名称改为「$name」';
        _editError = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _editMsg = '改名失败：$e';
          _editError = true;
        });
      }
    }
  }

  /// 编辑已有游戏：从本地选一张图片作为新图标（PNG / JPG 都行，会缩到 256 宽存下来）。
  Future<void> _changeGameIcon() async {
    if (_editIconBusy) return;
    final gid = _gameId;
    if (gid == null) return;
    setState(() {
      _editIconBusy = true;
      _editMsg = null;
      _editError = false;
    });
    try {
      final path = await widget.controller.pickImage();
      if (!mounted) return;
      if (path == null) {
        setState(() {
          _editIconBusy = false;
          _editMsg = '没有选到图片';
          _editError = false;
        });
        return;
      }
      final err = await widget.controller.setGameIconFromFile(gid, path);
      if (!mounted) return;
      setState(() {
        _editIconBusy = false;
        _editMsg = err ?? '已更换游戏图标';
        _editError = err != null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _editIconBusy = false;
          _editMsg = '没能打开图片选择器，请再试一次';
          _editError = true;
        });
      }
    }
  }

  /// 编辑已有游戏：丢掉自定义图标，回到绑定记录里的自动识别图标（没有就用默认图标）。
  void _restoreAutoIcon() {
    final gid = _gameId;
    if (gid == null) return;
    widget.controller.restoreAutoGameIcon(gid);
    setState(() {
      _editMsg = '已恢复自动识别的图标（没有可用的绑定图标时显示默认图标）';
      _editError = false;
    });
  }

  Future<void> _saveNewGame() async {
    final c = widget.controller;
    final gname = _gameName.text.trim();
    if (gname.isEmpty) {
      setState(() => _error = '先填一个游戏名称');
      return;
    }
    try {
      final sn = _serverName.text.trim();
      final an = _accountName.text.trim();
      final r = await c.addGameWithAttachments(
        name: gname,
        resetMinute: _newGameResetMinute,
        serverName: sn,
        accountName: an.isEmpty ? '主账号' : an,
        candidate: _candidate,
        app: _app,
      );
      widget.onCreated?.call(r.gameId);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = '保存失败：$e');
    }
  }

  Widget _buildNewGameHelpers(AppController c) {
    final android = c.platform.isAndroid;
    final windows = c.platform.isWindows;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (android) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _pickInstalledApp,
            icon: const Icon(Icons.apps_rounded, size: 18),
            label: Text(_app == null ? '选择本机已安装的应用…' : '已选应用：${_app!.label}（点此重选）'),
          ),
        ),
        const SizedBox(height: 5),
        const Text('想添加云游戏、或者系统没把它标成「游戏」的应用？这里列出本机全部已安装应用，按名字搜一下就能选它，并带上它的名字和图标。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
      ],
      if (windows) ...[
        const Text('用本机程序精准识别（可选）', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: _pathController,
          decoration: const InputDecoration(labelText: '游戏程序或安装目录的完整路径', hintText: r'例如 E:\Games\某游戏\game.exe'),
          onSubmitted: (_) {
            if (!_inspecting) _inspectPath();
          },
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(onPressed: _browseProgram, icon: const Icon(Icons.terminal_rounded, size: 17), label: const Text('浏览程序…'), style: _smallOutlined),
          OutlinedButton.icon(onPressed: _browseDirectory, icon: const Icon(Icons.folder_open_rounded, size: 17), label: const Text('浏览目录…'), style: _smallOutlined),
          TextButton.icon(onPressed: _inspecting ? null : _inspectPath, icon: const Icon(Icons.travel_explore_rounded, size: 17), label: Text(_inspecting ? '识别中…' : '识别这个路径')),
        ]),
        const SizedBox(height: 4),
        const Text('指定 .exe 或安装目录后，会读出游戏名和图标并绑定启动记录；认不出也可以照常手动添加。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
        if (_pathHint != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: _candidate != null ? AppColors.greenSoft : AppColors.amberSoft, borderRadius: BorderRadius.circular(9)),
            child: Text(_pathHint!, style: TextStyle(fontSize: 12, color: _candidate != null ? AppColors.green : AppColors.amber, height: 1.45)),
          ),
        ],
      ],
      if ((android || windows) && _iconBytes != null) ...[
        const SizedBox(height: 10),
        Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 44,
              height: 44,
              color: AppColors.greenSoft,
              child: Image.memory(_iconBytes!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.sports_esports_rounded, size: 22, color: AppColors.green)),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text('已带上游戏图标${_iconSource == null ? '' : '（$_iconSource）'}', style: const TextStyle(fontSize: 12, color: AppColors.muted))),
        ]),
      ],
    ]);
  }

  void _addServerAndAccount() {
    final c = widget.controller;
    final gid = _gameId;
    if (gid == null) return;
    final sn = _serverName.text.trim();
    if (sn.isEmpty) {
      setState(() => _error = '请先填区服名称');
      return;
    }
    try {
      c.addServerAndAccount(gid, sn, _accountName.text.trim());
      _serverName.clear();
      _accountName.text = '主账号';
      setState(() => _error = null);
    } catch (e) {
      setState(() => _error = '保存失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final editing = _game;
    final servers = editing?.servers ?? const <ServerRow>[];
    return AlertDialog(
      title: Text(editing == null ? '添加游戏' : '编辑「${editing.name}」'),
      content: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (editing == null) ...[
              const Text('先建立游戏，再添加一个区服和账号（稍后都可以再改）。', style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.55)),
              const SizedBox(height: 12),
              TextField(controller: _gameName, autofocus: true, maxLength: 40, decoration: const InputDecoration(labelText: '游戏名称', hintText: '例如 原神', counterText: '')),
              const SizedBox(height: 4),
              Row(children: [
                const Expanded(child: Text('每日刷新时间（之后可改）', style: TextStyle(fontSize: 12.5, color: AppColors.muted))),
                _ResetTimeButton(
                  minute: _newGameResetMinute,
                  tooltip: '设置新游戏的每日刷新时间',
                  onPressed: () async {
                    final picked = await promptGameResetMinute(
                      context,
                      gameName: _gameName.text.trim().isEmpty ? '新游戏' : _gameName.text.trim(),
                      initialMinute: _newGameResetMinute,
                      now: c.now,
                    );
                    if (picked != null && mounted) setState(() => _newGameResetMinute = picked);
                  },
                ),
              ]),
              if (c.platform.isAndroid || c.platform.isWindows) ...[
                const SizedBox(height: 12),
                _buildNewGameHelpers(c),
              ],
              const SizedBox(height: 12),
            ] else ...[
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GameAvatar(controller: c, game: editing, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _editName,
                          maxLength: 40,
                          decoration: const InputDecoration(labelText: '游戏名称', counterText: ''),
                          onSubmitted: (_) => _saveEditName(),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(onPressed: _saveEditName, style: _smallOutlined, child: const Text('保存名称')),
                    ]),
                    const SizedBox(height: 4),
                    Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      OutlinedButton.icon(
                        onPressed: _editIconBusy ? null : _changeGameIcon,
                        icon: const Icon(Icons.image_outlined, size: 17),
                        label: Text(_editIconBusy ? '处理中…' : '更换图标…'),
                        style: _smallOutlined,
                      ),
                      TextButton.icon(
                        onPressed: _editIconBusy ? null : _restoreAutoIcon,
                        icon: const Icon(Icons.restart_alt_rounded, size: 17),
                        label: const Text('恢复自动图标'),
                      ),
                    ]),
                    if (_editMsg != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(_editMsg!, style: TextStyle(fontSize: 12, color: _editError ? AppColors.red : AppColors.muted, height: 1.45)),
                      ),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                const Expanded(child: Text('每日刷新时间（同一游戏的所有区服共用）', style: TextStyle(fontSize: 12.5, color: AppColors.muted))),
                _ResetTimeButton(
                  minute: editing.resetMinute,
                  tooltip: '修改「${editing.name}」的每日刷新时间',
                  onPressed: () async {
                    final latest = _game;
                    if (latest == null) return;
                    await _editGameReset(context, c, latest);
                  },
                ),
              ]),
              const SizedBox(height: 8),
              const Text('改名和换图标只改游戏本身，不会动到确认历史。一个游戏可以有多个区服，每个区服可以有多个账号；每日刷新时间也是每款游戏自己的，点上面的时钟就能改。', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55)),
              const SizedBox(height: 10),
              for (final s in servers) ...[
                _EditableEntityRow(controller: c, kind: _EntityKind.server, server: s),
                for (final a in s.accounts) Padding(padding: const EdgeInsets.only(left: 18), child: _EditableEntityRow(controller: c, kind: _EntityKind.account, account: a)),
                Padding(
                  padding: const EdgeInsets.only(left: 18, bottom: 8),
                  child: TextButton.icon(
                    onPressed: () async {
                      final v = await promptText(context, title: '给「${s.name}」添加账号', hint: '账号名称，例如 小号 / 日服号', maxLength: 24);
                      if (v == null || !context.mounted) return;
                      c.addAccount(s, v);
                    },
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                    label: const Text('添加账号'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
            ],
            const Divider(height: 24),
            const Text('新增区服和账号', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: _serverName, maxLength: 24, decoration: const InputDecoration(labelText: '区服名称', hintText: '例如 国服 / 天空岛', counterText: ''))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _accountName, maxLength: 24, decoration: const InputDecoration(labelText: '账号名称（可选）', hintText: '主账号', counterText: ''))),
            ]),
            const SizedBox(height: 6),
            const Text('填好区服名后点「添加」。只加一个区服一个主账号也完全可以。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 13)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('关闭')),
        if (editing == null)
          FilledButton(onPressed: _saveNewGame, child: const Text('添加游戏'))
        else
          FilledButton(onPressed: _addServerAndAccount, child: const Text('添加区服 / 账号')),
      ],
    );
  }
}

enum _EntityKind { server, account }

/// 编辑弹窗里已有的区服 / 账号：改名、删除。刷新时间只在游戏这一级设置。
class _EditableEntityRow extends StatelessWidget {
  final AppController controller;
  final _EntityKind kind;
  final ServerRow? server;
  final AccountRow? account;
  const _EditableEntityRow({required this.controller, required this.kind, this.server, this.account});

  String get _name => kind == _EntityKind.server ? server!.name : account!.name;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final IconData icon = kind == _EntityKind.server ? Icons.dns_outlined : Icons.person_outline_rounded;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 2, 4, 2),
      decoration: BoxDecoration(border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(10), color: Colors.white.withValues(alpha: 0.55)),
      child: Row(children: [
        Icon(icon, size: 17, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(child: Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
        IconButton(
          tooltip: '改名',
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            final v = await promptText(context, title: '修改名称', hint: '名称', initialValue: _name, maxLength: 40);
            if (v == null || !context.mounted) return;
            if (kind == _EntityKind.account) c.renameAccount(account!, v);
            if (kind == _EntityKind.server) c.renameServer(server!, v);
          },
          icon: const Icon(Icons.edit_outlined, size: 17),
        ),
        IconButton(
          tooltip: '删除',
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            final extra = kind == _EntityKind.server ? '这个区服下的账号也会从清单移除，历史确认记录保留。' : '该账号会从每日清单移除，历史确认记录保留。';
            final ok = await confirmDialog(context, title: '移除「$_name」？', message: extra, confirmLabel: '移除', destructive: true);
            if (!ok || !context.mounted) return;
            if (kind == _EntityKind.account) c.deleteAccount(account!);
            if (kind == _EntityKind.server) c.deleteServer(server!);
          },
          icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.muted),
        ),
      ]),
    );
  }
}
