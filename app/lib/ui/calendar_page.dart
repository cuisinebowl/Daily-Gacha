import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../core/calendar.dart';
import '../data/local_store.dart';
import 'dialogs.dart';
import 'game_bits.dart';
import 'theme.dart';

/// 日历页：按自然月查看每一天，按每款游戏自己的日界线统计。
///
/// 颜色规则（都只看「账号是否算完成」，补记也算完成）：
/// - 绿色：这一天所有需要记录的账号都已完成；
/// - 红色：这一天至少还有一个账号没有完成；
/// - 不涂色：未来、这一天还没有账号，或没有记录。
/// 过去没完成的日子点开后可以补记；原记录保留，补记是单独一条可以撤回。

const List<String> _weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

const Color _redSoft = Color(0xFFF7E3DE);
const Color _redInk = Color(0xFF9E3B32);

String _weekdayOf(DateTime d) => '星期${_weekdayNames[d.weekday - 1]}';

String _fullDateLabel(DateTime d) => '${d.year} 年 ${d.month} 月 ${d.day} 日 · ${_weekdayOf(d)}';

class CalendarPage extends StatefulWidget {
  final AppController controller;
  final bool embedded;
  const CalendarPage({super.key, required this.controller, this.embedded = false});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime _month;
  late String _selectedDay;

  AppController get c => widget.controller;

  /// 当前所有游戏里最新的「今天」；比它更晚的日期对每一款游戏都是未来。
  String get _latestCurrentKey {
    var latest = '';
    for (final g in c.games) {
      final k = c.dayKeyFor(g);
      if (k.compareTo(latest) > 0) latest = k;
    }
    return latest.isEmpty ? dayKey(c.now) : latest;
  }

  void _init() {
    final keys = c.games.map(c.dayKeyFor).toList()..sort();
    final base = keys.isEmpty ? c.now : (parseDayKey(keys.last) ?? c.now);
    _selectedDay = dayKey(base);
    _month = DateTime(base.year, base.month, 1);
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _jumpToToday() {
    setState(_init);
  }

  void _shiftYear(int delta) {
    setState(() => _month = DateTime(_month.year + delta, _month.month, 1));
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta, 1));
  }

  @override
  Widget build(BuildContext context) {
    final births = c.accountBirthTimes();
    final latestKey = _latestCurrentKey;
    final selectedMonth = parseDayKey(_selectedDay) ?? c.now;
    return LayoutBuilder(builder: (context, constraints) {
      final sideBySide = constraints.maxWidth >= 900;
      final pad = widget.embedded ? 16.0 : 32.0;
      final monthCard = _monthCard(births: births, latestKey: latestKey);
      final dayPanel = _DayPanel(controller: c, day: _selectedDay, births: births);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(pad, widget.embedded ? 16 : 26, pad, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('日历', style: TextStyle(fontSize: widget.embedded ? 24 : 29, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                    const SizedBox(height: 5),
                    const Text('按每款游戏自己的刷新时间划分每一天；绿色是全部完成，红色是有遗漏。', style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5)),
                  ]),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _jumpToToday,
                  icon: const Icon(Icons.today_rounded, size: 18),
                  label: const Text('回到今天'),
                ),
              ]),
              const SizedBox(height: 16),
              if (sideBySide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 420, child: monthCard),
                  const SizedBox(width: 20),
                  Expanded(child: dayPanel),
                ])
              else ...[
                monthCard,
                const SizedBox(height: 16),
                dayPanel,
              ],
              if (_month.year != selectedMonth.year || _month.month != selectedMonth.month)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('正在查看 ${_month.year} 年 ${_month.month} 月；下方选中的是 ${selectedMonth.month} 月 ${selectedMonth.day} 日。', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
            ]),
          ),
        ),
      );
    });
  }

  Widget _monthCard({required Map<String, DateTime?> births, required String latestKey}) {
    final first = DateTime(_month.year, _month.month, 1);
    final leading = first.weekday - 1; // 周一开头
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final naturalToday = dayKey(c.now);
    var greenDays = 0;
    var redDays = 0;
    final cells = <Widget>[];
    for (var i = 0; i < 7; i++) {
      cells.add(Center(child: Text(_weekdayNames[i], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted))));
    }
    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var d = 1; d <= daysInMonth; d++) {
      final key = dayKey(DateTime(_month.year, _month.month, d));
      final s = c.calendarSummaryFor(key, births: births);
      final future = key.compareTo(latestKey) > 0;
      final selected = key == _selectedDay;
      final isToday = key == naturalToday;
      Color fill = Colors.transparent;
      Color fg = future ? AppColors.muted.withValues(alpha: 0.4) : AppColors.ink;
      var bold = false;
      if (!future && s.hasTracked) {
        if (s.allDone) {
          fill = AppColors.green;
          fg = Colors.white;
          greenDays++;
          bold = true;
        } else {
          fill = _redInk;
          fg = Colors.white;
          redDays++;
          bold = true;
        }
      }
      final Color ringColor;
      if (selected) {
        ringColor = AppColors.ink;
      } else if (isToday) {
        ringColor = fill == Colors.transparent ? AppColors.green : Colors.white;
      } else {
        ringColor = Colors.transparent;
      }
      cells.add(Padding(
        padding: const EdgeInsets.all(2.5),
        child: Material(
          key: ValueKey('cal-cell-$key'),
          color: fill,
          shape: CircleBorder(side: BorderSide(color: ringColor, width: 2)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('cal-day-$key'),
            customBorder: const CircleBorder(),
            onTap: future ? null : () => setState(() => _selectedDay = key),
            child: Center(
              child: Text(
                '$d',
                style: TextStyle(fontSize: 13.5, fontWeight: (bold || selected || isToday) ? FontWeight.w800 : FontWeight.w500, color: fg),
              ),
            ),
          ),
        ),
      ));
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('${_month.year} 年 ${_month.month} 月', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
          ),
          IconButton(tooltip: '上一年', visualDensity: VisualDensity.compact, onPressed: () => _shiftYear(-1), icon: const Icon(Icons.keyboard_double_arrow_left_rounded, size: 20)),
          IconButton(tooltip: '上个月', visualDensity: VisualDensity.compact, onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left_rounded, size: 22)),
          IconButton(tooltip: '下个月', visualDensity: VisualDensity.compact, onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right_rounded, size: 22)),
          IconButton(tooltip: '下一年', visualDensity: VisualDensity.compact, onPressed: () => _shiftYear(1), icon: const Icon(Icons.keyboard_double_arrow_right_rounded, size: 20)),
        ]),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.0,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          children: cells,
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _legend(color: AppColors.green, label: '全部完成'),
          _legend(color: _redInk, label: '有遗漏'),
          _legend(color: Colors.transparent, label: '未开始 / 无记录', outlined: true),
        ]),
        const SizedBox(height: 8),
        Text(
          greenDays + redDays == 0 ? '这个月还没有可统计的日子（加入账号后才会开始记录）。' : '本月：$greenDays 天全部完成 · $redDays 天有遗漏',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ]),
    );
  }

  Widget _legend({required Color color, required String label, bool outlined = false}) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: outlined ? Border.all(color: AppColors.line) : null),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
    ]);
  }
}

/// 点选某一天后的明细与操作。
class _DayPanel extends StatelessWidget {
  final AppController controller;
  final String day;
  final Map<String, DateTime?> births;
  const _DayPanel({required this.controller, required this.day, required this.births});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final date = parseDayKey(day) ?? c.now;
    var totalEligible = 0;
    var totalDone = 0;
    final sections = <Widget>[];
    for (final g in c.games) {
      final currentKey = c.dayKeyFor(g);
      if (day.compareTo(currentKey) > 0) continue; // 对这款游戏来说还没到这一天
      final isCurrent = day == currentKey;
      var gEligible = 0;
      var gDone = 0;
      final serverBlocks = <Widget>[];
      for (final s in g.servers) {
        final rows = <Widget>[];
        for (final a in s.accounts) {
          if (!c.accountCountsForDay(g, a, day, births: births)) continue;
          gEligible++;
          final v = c.viewFor(g, a, day: day);
          if (v.done) gDone++;
          rows.add(_DayAccountRow(key: ValueKey('cal-account-${g.id}-${a.id}-$day'), controller: c, game: g, server: s, account: a, view: v, day: day, current: isCurrent));
        }
        if (rows.isNotEmpty) {
          serverBlocks.add(Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 4),
                child: Row(children: [
                  const Icon(Icons.dns_outlined, size: 13, color: AppColors.muted),
                  const SizedBox(width: 5),
                  Text(s.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
                ]),
              ),
              ...rows,
            ]),
          ));
        }
      }
      if (gEligible == 0) continue;
      totalEligible += gEligible;
      totalDone += gDone;
      sections.add(Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            GameAvatar(controller: c, game: g, size: 28),
            const SizedBox(width: 8),
            Expanded(child: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800))),
            Text('$gDone / $gEligible', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: gDone == gEligible ? AppColors.green : _redInk)),
            const SizedBox(width: 6),
            Text('每日 ${formatMinute(g.resetMinute)} 刷新', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
          ...serverBlocks,
        ]),
      ));
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(_fullDateLabel(date), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          if (totalEligible == 0)
            const Pill(text: '没有需要记录的账号', foreground: AppColors.muted, background: AppColors.bg)
          else if (totalDone == totalEligible)
            const Pill(text: '全部完成', foreground: AppColors.green, background: AppColors.greenSoft, icon: Icons.check_circle_rounded)
          else
            Pill(text: '有遗漏 · 还差 ${totalEligible - totalDone} 个', foreground: _redInk, background: _redSoft),
        ]),
        const SizedBox(height: 4),
        const Text('按各游戏自己的刷新时间划分这一天；在这里改动只影响所选的那一天。', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
        const SizedBox(height: 12),
        if (sections.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 14),
            alignment: Alignment.center,
            child: const Text('这一天还没有需要记录的账号。\n加入账号之后，没完成的日子会以红色标出来；之后补记完成，日期会变成绿色。', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.65)),
          )
        else
          ...sections,
        if (totalEligible > 0) ...[
          const SizedBox(height: 2),
          const Text('过去的日子未完成时可以补记「已领完」：原记录保留，补记是一条可以撤回的记录；补记后这一天会算作全部完成。', style: TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.55)),
        ],
      ]),
    );
  }
}

class _DayAccountRow extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final ServerRow server;
  final AccountRow account;
  final AccountDayView view;
  final String day;
  final bool current;
  const _DayAccountRow({super.key, required this.controller, required this.game, required this.server, required this.account, required this.view, required this.day, required this.current});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final v = view;
    final done = v.done;
    final String stateLabel;
    if (current) {
      stateLabel = v.statusLabel;
    } else if (v.fixedByMakeup && v.confirmedDone) {
      stateLabel = '已确认 + 已补记';
    } else if (v.fixedByMakeup) {
      stateLabel = '已补记';
    } else {
      stateLabel = '已领完';
    }
    final fg = done ? AppColors.green : (v.withdrawn ? AppColors.muted : _redInk);
    return Container(
      key: ValueKey('cal-row-${account.id}-$day'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: done ? const Color(0xFFF2F8F3) : _redSoft.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: done ? const Color(0xFFB8D5C2) : AppColors.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: done ? AppColors.green : (v.withdrawn ? AppColors.muted : _redSoft), shape: BoxShape.circle),
            child: done
                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                : Text(account.name.isEmpty ? '?' : account.name.characters.first, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: v.withdrawn ? Colors.white : _redInk)),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(account.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
          const SizedBox(width: 6),
          Pill(text: stateLabel, foreground: fg, background: done ? AppColors.greenSoft : (v.withdrawn ? AppColors.bg : _redSoft), icon: done ? Icons.check_circle_rounded : null),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Text(
              done
                  ? (v.fixedByMakeup ? '通过补记记为已领完，可撤回补记。' : (current ? '今天亲手确认过领完。' : '这一天亲手确认过领完。'))
                  : (current ? '还没确认：玩了但没领完、没玩，都算在这一格。' : '这一天没有完成记录，可以在右边补记。'),
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.4),
            ),
          ),
          const SizedBox(width: 6),
          if (!done)
            FilledButton.icon(
              onPressed: () => current ? c.markDone(game, server, account) : c.markDoneOn(game, server, account, day),
              icon: Icon(current ? Icons.check_rounded : Icons.history_rounded, size: 15),
              label: Text(current ? '每日奖励已领完' : '补记已领完'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact, textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, fontFamily: 'Microsoft YaHei')),
            )
          else
            OutlinedButton.icon(
              onPressed: () => c.undoDoneOn(game, server, account, day),
              icon: const Icon(Icons.undo_rounded, size: 14),
              label: Text(v.fixedByMakeup ? '撤回补记' : (current ? '撤回' : '撤回确认')),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 10), visualDensity: VisualDensity.compact, textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, fontFamily: 'Microsoft YaHei')),
            ),
        ]),
        if (!current && v.withdrawn)
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Text('这一天确认过，现已撤回。', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
          ),
      ]),
    );
  }
}
