import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'core/calendar.dart';
import 'core/vectors.dart';
import 'data/local_store.dart';

/// 单个账号今天在主界面要显示的状态。
class AccountDayView {
  final AccountRow account;
  final String serviceDay;
  final int resetMinute;
  final ConfirmOp? confirmation;
  final bool launchesToday;
  final MakeupOp? yesterdaysMakeup;
  final ConfirmOp? yesterdaysConfirmation;

  AccountDayView({
    required this.account,
    required this.serviceDay,
    required this.resetMinute,
    required this.confirmation,
    required this.launchesToday,
    required this.yesterdaysMakeup,
    required this.yesterdaysConfirmation,
  });

  /// 只有用户亲手确认才算已领完。
  bool get done => confirmation?.completed == true;
  bool get withdrawn => confirmation != null && !confirmation!.completed;
  bool get madeUp => yesterdaysMakeup?.makeup == true;

  String get statusLabel {
    if (done) return '今日已领完';
    if (launchesToday) return '今天有启动 · 尚未确认';
    return '尚未确认';
  }
}

/// 把纯数据和系统时钟接到界面状态。所有「完成」只来自用户操作。
class AppController extends ChangeNotifier {
  final LocalStore store;
  final DateTime Function() _now;
  Timer? _ticker;
  String? lastMessage;

  AppController({required this.store, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  /// 每分钟重算一次「今天是哪一天」，跨过各游戏重置时刻时界面自动换日。
  void startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  DateTime get now => _now();
  int get globalResetMinute => store.globalResetMinute;
  String get defaultResetLabel => formatMinute(store.globalResetMinute);

  /// 整个首页的自然日期，仅用于标题。
  String get naturalDateLabel => formatNaturalDate(now);

  List<GameRow> get games => store.games();
  bool get isEmpty => games.isEmpty;

  int effectiveResetFor(GameRow game, ServerRow server) =>
      store.effectiveResetMinute(gameReset: game.ownResetMinute, serverReset: server.ownResetMinute);

  /// 某个账号所属的那个「今天」。
  DateTime serviceDayFor(GameRow game, ServerRow server) =>
      serviceDayAt(now, effectiveResetFor(game, server));

  String dayKeyFor(GameRow game, ServerRow server) => dayKey(serviceDayFor(game, server));

  AccountDayView viewFor(GameRow game, ServerRow server, AccountRow account) {
    final reset = effectiveResetFor(game, server);
    final day = serviceDayAt(now, reset);
    final todayKey = dayKey(day);
    final yKey = dayKey(DateTime(day.year, day.month, day.day - 1));
    return AccountDayView(
      account: account,
      serviceDay: todayKey,
      resetMinute: reset,
      confirmation: store.confirmWinner(account.id, todayKey),
      launchesToday: store.hasLaunchInWindow(game.id, day, reset),
      yesterdaysMakeup: store.makeupWinner(account.id, yKey),
      yesterdaysConfirmation: store.confirmWinner(account.id, yKey),
    );
  }

  ({int done, int total}) summaryFor(GameRow game) {
    var done = 0;
    var total = 0;
    for (final s in game.servers) {
      for (final a in s.accounts) {
        total++;
        if (viewFor(game, s, a).done) done++;
      }
    }
    return (done: done, total: total);
  }

  /// 用户亲手标记「每日奖励已领完」。日期按点击这一刻的生效重置时间计算。
  void markDone(GameRow game, ServerRow server, AccountRow account) {
    final d = dayKeyFor(game, server);
    store.confirm(account.id, d);
    lastMessage = '已将「${account.name}」标记为今日已领完（$d）';
    notifyListeners();
  }

  /// 撤回误勾：追加一条「未确认」操作；不会删除历史。
  void withdraw(GameRow game, ServerRow server, AccountRow account) {
    final d = dayKeyFor(game, server);
    store.withdraw(account.id, d);
    lastMessage = '已撤回「${account.name}」的今日确认';
    notifyListeners();
  }

  /// 给上一个已结束的每日窗口补记；原未完成记录仍然保留。
  void makeUp(GameRow game, ServerRow server, AccountRow account) {
    final today = serviceDayFor(game, server);
    final y = dayKey(DateTime(today.year, today.month, today.day - 1));
    store.makeUp(account.id, y);
    lastMessage = '已为「${account.name}」补记 $y：奖励已领完（原记录保留）';
    notifyListeners();
  }

  void withdrawMakeup(GameRow game, ServerRow server, AccountRow account) {
    final today = serviceDayFor(game, server);
    final y = dayKey(DateTime(today.year, today.month, today.day - 1));
    store.withdrawMakeup(account.id, y);
    lastMessage = '已撤回「${account.name}」$y 的补记';
    notifyListeners();
  }

  String addGame(String name, {int? resetMinute, bool withDefaultSetup = true}) {
    final id = store.addGame(name, resetMinute: resetMinute, withDefaultSetup: withDefaultSetup);
    lastMessage = '已添加「${name.trim()}」';
    notifyListeners();
    return id;
  }

  void addServerAndAccount(String gameId, String serverName, String accountName) {
    store.addServerAndAccount(gameId, serverName, accountName);
    notifyListeners();
  }

  void addServer(GameRow game, String name) {
    store.addServer(game.id, name);
    notifyListeners();
  }

  void addAccount(ServerRow server, String name) {
    store.addAccount(server.id, name);
    notifyListeners();
  }

  void renameGame(GameRow game, String name) {
    store.renameGame(game.id, name);
    notifyListeners();
  }

  void renameServer(ServerRow server, String name) {
    store.renameServer(server.id, name);
    notifyListeners();
  }

  void renameAccount(AccountRow account, String name) {
    store.renameAccount(account.id, name);
    notifyListeners();
  }

  void setGameReset(GameRow game, int? minute) {
    store.setGameReset(game.id, minute);
    notifyListeners();
  }

  void setServerReset(ServerRow server, int? minute) {
    store.setServerReset(server.id, minute);
    notifyListeners();
  }

  void setGlobalReset(int minute) {
    store.globalResetMinute = minute;
    lastMessage = '默认重置时间已改为 ${formatMinute(minute)}；只影响之后的操作，不改写已有记录';
    notifyListeners();
  }

  void deleteGame(GameRow game) {
    store.deleteGame(game.id);
    lastMessage = '已从清单移除「${game.name}」（历史记录保留）';
    notifyListeners();
  }

  void deleteServer(ServerRow server) {
    store.deleteServer(server.id);
    notifyListeners();
  }

  void deleteAccount(AccountRow account) {
    store.deleteAccount(account.id);
    notifyListeners();
  }

  void clearMessage() {
    lastMessage = null;
  }
}

const List<String> _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

String formatNaturalDate(DateTime dt) =>
    '${dt.month} 月 ${dt.day} 日 · 星期${_weekdays[dt.weekday - 1]}';

String formatShortDay(String key) {
  final d = parseDayKey(key);
  if (d == null) return key;
  return '${d.month} 月 ${d.day} 日';
}

/// 显示在设置页的预览：下一个重置时刻。
DateTime nextResetAfter(DateTime now, int resetMinute) {
  final todayStart = DateTime(now.year, now.month, now.day, resetMinute ~/ 60, resetMinute % 60);
  return now.isBefore(todayStart) ? todayStart : DateTime(now.year, now.month, now.day + 1, resetMinute ~/ 60, resetMinute % 60);
}

int clampInt(int v, int lo, int hi) => math.min(hi, math.max(lo, v));
