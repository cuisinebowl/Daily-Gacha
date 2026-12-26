import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'core/calendar.dart';
import 'core/vectors.dart';
import 'data/local_store.dart';
import 'discovery/game_dictionary.dart';
import 'platform/platform_models.dart';
import 'platform/platform_services.dart';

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
///
/// M2：通过注入的 [PlatformServices] 发现本机游戏、提取图标，并采集游戏启动事实。
/// 启动记录只说明「这个游戏在这台设备上启动过」，不会自动把任何账号标成已领完。
class AppController extends ChangeNotifier {
  final LocalStore store;
  final DateTime Function() _now;

  /// 与系统打交道的边界（Windows / Android / 测试用的假实现）。
  final PlatformServices platform;

  /// 应用数据目录（用来复制图标）。测试里可以不传，此时图标不会被复制。
  final String? dataDir;

  Timer? _ticker;
  Timer? _launchTimer;
  Future<int>? _inflightLaunchCollect;
  String? lastMessage;

  // ---------- 发现（M2） ----------
  bool _scanning = false;
  DiscoveryScan? lastScan;
  String? discoveryError;

  /// Android：「使用情况访问」当前是否已授权；其它平台为 null。
  bool? usageAccessGranted;

  /// 最近一次采集启动记录时遇到的错误（正常时为 null）。
  String? launchError;

  AppController({
    required this.store,
    DateTime Function()? now,
    PlatformServices? platform,
    this.dataDir,
  })  : _now = now ?? DateTime.now,
        platform = platform ?? const NoopPlatformServices();

  /// 每分钟重算一次「今天是哪一天」，跨过各游戏重置时刻时界面自动换日。
  void startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners());
    if (trackingEnabled) {
      _ensureLaunchTimer();
      unawaited(collectLaunchesNow());
    }
    if (platform.isAndroid) unawaited(refreshUsageAccess());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _launchTimer?.cancel();
    super.dispose();
  }

  DateTime get now => _now();

  // ---------- M2：自动发现 ----------

  bool get scanning => _scanning;

  /// 扫描本机游戏候选。失败把错误写进 [discoveryError]，不抛出。
  Future<void> scanDiscovery() async {
    if (_scanning) return;
    _scanning = true;
    discoveryError = null;
    notifyListeners();
    try {
      lastScan = await platform.scanInstalled();
    } catch (e) {
      lastScan = null;
      discoveryError = e is StateError ? e.message.toString() : '$e';
    } finally {
      _scanning = false;
      notifyListeners();
    }
  }

  /// 候选是否已经挂到清单里。返回所属游戏 id；未纳入或游戏已移除时返回 null。
  String? candidateGameId(DiscoveryCandidate c) {
    final link = store.linkFor(c.platform, c.key);
    if (link == null) return null;
    final alive = store.games().any((g) => g.id == link.gameId);
    return alive ? link.gameId : null;
  }

  /// 用户点「纳入清单」：新建游戏（或挂到同名游戏上）、写本机绑定、复制图标。
  Future<({String gameId, bool created})> adoptCandidate(DiscoveryCandidate c) async {
    final before = candidateGameId(c);
    final rel = _storeIcon(c.key, c.iconPng);
    final r = store.linkGame(
      name: c.name,
      platform: c.platform,
      kind: c.kind,
      key: c.key,
      label: c.detail,
      dictionaryId: c.dictionaryId,
      iconRef: rel,
    );
    for (final extra in c.extraKeys) {
      if (extra == c.key) continue;
      store.attachLink(
        gameId: r.gameId,
        platform: c.platform,
        kind: c.kind,
        key: extra,
        label: c.detail,
        dictionaryId: c.dictionaryId,
      );
    }
    lastMessage = before != null ? '「${c.name}」已在清单中' : '已把「${c.name}」纳入清单';
    notifyListeners();
    return r;
  }

  /// 手动选择程序/目录后，让平台层识别它属于哪款游戏；认不出返回 null。
  Future<DiscoveryCandidate?> inspectManualPath(String path) async {
    try {
      return await platform.inspectManualPath(path);
    } catch (_) {
      return null;
    }
  }

  Future<String?> pickProgram() => platform.pickProgram();
  Future<String?> pickDirectory() => platform.pickDirectory();

  /// 某款游戏图标在磁盘上的绝对路径；没有图标或文件不存在时为 null。
  String? iconFileFor(String gameId) {
    final dir = dataDir;
    final ref = store.gameIconRef(gameId);
    if (dir == null || ref == null || ref.isEmpty) return null;
    final f = File('$dir/$ref');
    return f.existsSync() ? f.path : null;
  }

  /// 把候选的图标（绝对路径的 PNG，或 `b64:` 内嵌的 PNG）复制进应用数据目录。
  /// 成功返回相对路径，失败（无目录、无图标、读/写失败）返回 null，不影响纳入。
  String? _storeIcon(String key, String? iconSource) {
    final dir = dataDir;
    if (dir == null || iconSource == null || iconSource.isEmpty) return null;
    try {
      List<int> bytes;
      if (iconSource.startsWith('b64:')) {
        bytes = base64Decode(iconSource.substring(4));
      } else {
        final f = File(iconSource);
        if (!f.existsSync()) return null;
        bytes = f.readAsBytesSync();
      }
      if (bytes.isEmpty || bytes.length > 3 * 1024 * 1024) return null;
      final rel = 'icons/games/${_fnv1a64Hex(key)}.png';
      final out = File('$dir/$rel');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes, flush: true);
      return rel;
    } catch (_) {
      return null;
    }
  }

  // ---------- M2：启动记录 ----------

  bool get trackingEnabled => store.setting('tracking_enabled') == '1';

  /// 当前平台是否支持采集启动记录。
  bool get launchTrackingSupported => platform.supportsLaunchMonitoring;

  void _ensureLaunchTimer() {
    if (!platform.supportsLaunchMonitoring) return;
    if (_launchTimer != null) return;
    final period = platform.isWindows ? const Duration(seconds: 5) : const Duration(seconds: 20);
    _launchTimer = Timer.periodic(period, (_) => unawaited(collectLaunchesNow()));
  }

  /// 用户打开/关闭「记录本机游戏启动」。默认关闭；
  /// Android 上开启时若还没授权，会跳到系统「使用情况访问」页面让用户亲手打开。
  Future<void> setTrackingEnabled(bool enabled) async {
    store.setSetting('tracking_enabled', enabled ? '1' : '0');
    if (enabled) {
      if (platform.isAndroid) {
        await refreshUsageAccess();
        if (usageAccessGranted != true) {
          await platform.openUsageAccessSettings();
        }
      }
      _ensureLaunchTimer();
      unawaited(collectLaunchesNow());
    } else {
      _launchTimer?.cancel();
      _launchTimer = null;
    }
    notifyListeners();
  }

  /// 重新检查 Android 的「使用情况访问」授权状态。
  Future<void> refreshUsageAccess() async {
    if (!platform.isAndroid) {
      usageAccessGranted = null;
      return;
    }
    usageAccessGranted = await platform.hasUsageAccess();
    notifyListeners();
  }

  /// 从后台回到前台时调用：重新看权限，并立刻补采一次（Android 靠这里接上期间的启动）。
  Future<void> onAppResumed() async {
    if (platform.isAndroid) await refreshUsageAccess();
    if (trackingEnabled) await collectLaunchesNow();
  }

  /// 立刻采集一次启动事实，返回本次新增的条数。未开启跟踪、平台不支持或正在采集时：
  /// - 正在采集：返回同一个正在进行的 Future 的结果（不重复采集）；
  /// - 未开启/不支持：返回 0。
  Future<int> collectLaunchesNow() {
    if (!trackingEnabled || !platform.supportsLaunchMonitoring) return Future<int>.value(0);
    final inflight = _inflightLaunchCollect;
    if (inflight != null) return inflight;
    late final Future<int> f;
    f = _runCollect().whenComplete(() {
      if (identical(_inflightLaunchCollect, f)) _inflightLaunchCollect = null;
    });
    _inflightLaunchCollect = f;
    return f;
  }

  Future<int> _runCollect() async {
    final hadError = launchError;
    try {
      final added = await _collectOnce();
      launchError = null;
      if (added > 0 || hadError != null) notifyListeners();
      return added;
    } catch (e) {
      launchError = '$e';
      if (hadError != launchError) notifyListeners();
      return 0;
    }
  }

  Future<int> _collectOnce() async {
    final localNow = _now();
    final nowUtc = localNow.toUtc();
    final device = store.device;
    var added = 0;

    if (platform.isWindows) {
      final links = <String, GameLinkRow>{
        for (final l in store.gameLinks())
          if (l.platform == 'windows') l.key: l,
      };
      if (links.isEmpty) return 0;
      final processes = await platform.snapshotProcesses();
      for (final p in processes) {
        final path = p.exePath;
        if (path == null || path.isEmpty) continue;
        final link = links[normalizeWinPath(path)];
        if (link == null) continue;
        final created = p.createdAt?.toUtc();
        // 同一个进程（pid + 创建时间）只算一次启动；反复轮询不会重复记录。
        final fact = LaunchFact(
          eventId: 'win:$device:${p.pid}:${created?.millisecondsSinceEpoch ?? ''}',
          gameId: link.gameId,
          sourceDeviceId: device,
          startedAt: created ?? nowUtc,
          collectedAt: nowUtc,
          source: 'windows-process',
        );
        if (store.addLaunchFact(fact)) added++;
      }
      return added;
    }

    if (platform.isAndroid) {
      final granted = await platform.hasUsageAccess();
      final changed = usageAccessGranted != granted;
      usageAccessGranted = granted;
      if (changed) notifyListeners();
      if (!granted) return 0;

      final links = <String, GameLinkRow>{
        for (final l in store.gameLinks())
          if (l.platform == 'android') l.key: l,
      };
      final cursorRaw = int.tryParse(store.setting('android_usage_cursor_ms'));
      final midnight = DateTime(localNow.year, localNow.month, localNow.day);
      var since = cursorRaw != null ? DateTime.fromMillisecondsSinceEpoch(cursorRaw) : midnight;
      final until = DateTime.fromMillisecondsSinceEpoch(localNow.millisecondsSinceEpoch + 1);
      if (since.isAfter(until)) since = until; // 设备时间被往回调过：不重复扫，从现在继续。

      if (links.isNotEmpty) {
        final events = await platform.usageLaunches(since: since, until: until);
        for (final ev in events) {
          final link = links[ev.packageName];
          if (link == null) continue;
          final fact = LaunchFact(
            eventId: 'android:$device:${ev.packageName}:${ev.timestampMillis}',
            gameId: link.gameId,
            sourceDeviceId: device,
            startedAt: DateTime.fromMillisecondsSinceEpoch(ev.timestampMillis, isUtc: true),
            collectedAt: nowUtc,
            source: 'android-usage',
          );
          if (store.addLaunchFact(fact)) added++;
        }
      }
      // 游标只往前走；即使暂时没有绑定任何 Android 游戏也推进，避免之后第一次绑定时灌入大量旧事件。
      store.setSetting('android_usage_cursor_ms', '${until.millisecondsSinceEpoch}');
      return added;
    }

    return 0;
  }

  /// 整个首页的自然日期，仅用于标题。
  String get naturalDateLabel => formatNaturalDate(now);

  List<GameRow> get games => store.games();
  bool get isEmpty => games.isEmpty;

  /// 某款游戏的下一次刷新时刻（用于每款游戏旁的预览）。
  String nextResetLabelForGame(GameRow game) => formatResetDateTime(nextResetAfter(now, game.resetMinute), now: now);

  /// 这款游戏当前的「今天」。每款游戏只按自己保存的刷新时间换日；
  /// 同一游戏的所有区服、账号共用这一个日界。
  DateTime serviceDayFor(GameRow game) => serviceDayAt(now, game.resetMinute);

  String dayKeyFor(GameRow game) => dayKey(serviceDayFor(game));

  AccountDayView viewFor(GameRow game, AccountRow account) {
    final reset = game.resetMinute;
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
        if (viewFor(game, a).done) done++;
      }
    }
    return (done: done, total: total);
  }

  /// 用户亲手标记「每日奖励已领完」。日期按点击这一刻的生效重置时间计算。
  void markDone(GameRow game, ServerRow server, AccountRow account) {
    final d = dayKeyFor(game);
    store.confirm(account.id, d);
    lastMessage = '已将「${account.name}」标记为今日已领完（$d）';
    notifyListeners();
  }

  /// 撤回误勾：追加一条「未确认」操作；不会删除历史。
  void withdraw(GameRow game, ServerRow server, AccountRow account) {
    final d = dayKeyFor(game);
    store.withdraw(account.id, d);
    lastMessage = '已撤回「${account.name}」的今日确认';
    notifyListeners();
  }

  /// 给上一个已结束的每日窗口补记；原未完成记录仍然保留。
  void makeUp(GameRow game, ServerRow server, AccountRow account) {
    final today = serviceDayFor(game);
    final y = dayKey(DateTime(today.year, today.month, today.day - 1));
    store.makeUp(account.id, y);
    lastMessage = '已为「${account.name}」补记 $y：奖励已领完（原记录保留）';
    notifyListeners();
  }

  void withdrawMakeup(GameRow game, ServerRow server, AccountRow account) {
    final today = serviceDayFor(game);
    final y = dayKey(DateTime(today.year, today.month, today.day - 1));
    store.withdrawMakeup(account.id, y);
    lastMessage = '已撤回「${account.name}」$y 的补记';
    notifyListeners();
  }

  String addGame(String name, {int resetMinute = defaultResetMinute, bool withDefaultSetup = true}) {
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

  void setGameReset(GameRow game, int minute) {
    final clean = parseResetMinute(minute);
    store.setGameReset(game.id, clean);
    lastMessage = '「${game.name}」的每日刷新时间已设为 ${formatMinute(clean)}；只影响之后的操作，不改写已有记录';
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

/// FNV-1a 64-bit 的十六进制表示：给图标文件起一个稳定、不易冲突的名字。
String _fnv1a64Hex(String s) {
  var hash = 0xcbf29ce484222325;
  for (final b in utf8.encode(s)) {
    hash ^= b;
    hash *= 0x100000001b3;
  }
  return (hash & 0x7fffffffffffffff).toRadixString(16).padLeft(16, '0');
}
