import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'core/calendar.dart';
import 'core/reminder.dart';
import 'core/vectors.dart';
import 'data/local_store.dart';
import 'discovery/game_dictionary.dart';
import 'platform/platform_models.dart';
import 'platform/platform_services.dart';
import 'platform/reminder_platform.dart';
import 'sync/sync_engine.dart';
import 'sync/sync_models.dart';
import 'sync/sync_repository.dart';

/// 单个账号今天在主界面要显示的状态。
class AccountDayView {
  final AccountRow account;
  /// 这一屏对应的游戏日（`YYYY-MM-DD`），不传日期时就是今天。
  final String serviceDay;
  final int resetMinute;
  final ConfirmOp? confirmation;
  final bool launchesToday;
  final MakeupOp? yesterdaysMakeup;
  final ConfirmOp? yesterdaysConfirmation;

  /// 直接落在 [serviceDay] 这一天上的补记（从日历给过去某天补记时出现）。
  final MakeupOp? makeupForDay;

  AccountDayView({
    required this.account,
    required this.serviceDay,
    required this.resetMinute,
    required this.confirmation,
    required this.launchesToday,
    required this.yesterdaysMakeup,
    required this.yesterdaysConfirmation,
    this.makeupForDay,
  });

  /// 只有用户亲手确认（或亲手补记）才算已领完；启动记录从不参与判断。
  bool get confirmedDone => confirmation?.completed == true;
  bool get fixedByMakeup => makeupForDay?.makeup == true;
  bool get done => confirmedDone || fixedByMakeup;
  bool get withdrawn => confirmation != null && !confirmation!.completed;
  bool get madeUp => yesterdaysMakeup?.makeup == true;

  String get statusLabel {
    if (fixedByMakeup && !confirmedDone) return '已补记';
    if (done) return '今日已领完';
    return '尚未确认';
  }
}

/// 某一天（每个游戏按自己的日界）的整体完成情况，用于日历着色。
class CalendarDaySummary {
  /// 这一天已经存在的账号数（在这天结束前创建）；没有则不计入。
  final int eligible;
  final int done;

  const CalendarDaySummary({required this.eligible, required this.done});

  bool get hasTracked => eligible > 0;
  bool get allDone => eligible > 0 && done == eligible;
  bool get hasMissed => eligible > 0 && done < eligible;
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

  // ---------- 每日提醒（M4） ----------
  Timer? _reminderTimer;
  bool _reminderCheckRunning = false;
  bool _reminderSyncQueued = false;
  String? _lastScheduleSignature;
  bool? _notificationPermission;
  bool _autoStartRegistered = false;
  bool? _lastCloseToTraySent;

  /// 设置页「每日提醒」卡片上显示的一句状态/失败原因（成功提示或试发结果）。
  String? reminderNotice;

  // ---------- 多设备同步（M3） ----------
  SyncEngine? _syncEngine;
  Future<void>? _syncStarting;
  bool _disposed = false;

  /// 开启同步失败时给界面看的最后一句话（成功或关闭后清空）。
  String? syncStartError;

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
    if (syncEnabled) unawaited(_startSyncIfNeeded());
    if (platform.isAndroid) unawaited(refreshNotificationPermission());
    if (platform.isAndroid) unawaited(_pushReminderSchedule(force: true));
    if (platform.isWindows) unawaited(_applyDesktopShellOptions());
    _ensureReminderTimer();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _launchTimer?.cancel();
    _reminderTimer?.cancel();
    final engine = _syncEngine;
    _syncEngine = null;
    if (engine != null) unawaited(engine.stop());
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
      lastScan = _withSavedLinks(await platform.scanInstalled());
    } catch (e) {
      lastScan = null;
      discoveryError = e is StateError ? e.message.toString() : '$e';
    } finally {
      _scanning = false;
      notifyListeners();
    }
  }

  /// 本机扫描之外，把用户已经绑定过的程序 / 应用也带回候选列表：
  /// 通过「添加游戏 → 手动指定路径」或「选择本机已安装的应用」纳入清单的游戏，
  /// 下次打开「发现本机游戏」时仍然看得到（来源标为「手动定位」/「已选应用」，显示「已在清单」）。
  DiscoveryScan _withSavedLinks(DiscoveryScan scan) {
    final candidates = [...scan.candidates];
    final coveredGames = <String>{};
    final seenKeys = <String>{};
    for (final c in candidates) {
      final gid = candidateGameId(c);
      if (gid != null) coveredGames.add(gid);
      seenKeys.add('${c.platform}|${c.key}');
      for (final extra in c.extraKeys) {
        seenKeys.add('${c.platform}|$extra');
      }
    }
    for (final link in store.gameLinks()) {
      if (coveredGames.contains(link.gameId)) continue;
      final name = _gameNameById(link.gameId);
      if (name == null || name.isEmpty) continue;
      if (seenKeys.contains('${link.platform}|${link.key}')) continue;
      seenKeys.add('${link.platform}|${link.key}');
      coveredGames.add(link.gameId);
      candidates.add(DiscoveryCandidate(
        id: '${link.platform}:${link.kind}:${link.key}',
        platform: link.platform,
        kind: link.kind,
        key: link.key,
        name: name,
        source: link.platform == 'windows' ? '手动定位' : '已选应用',
        detail: link.label,
        dictionaryId: link.dictionaryId,
        recognized: (link.dictionaryId ?? '').isNotEmpty,
        iconPng: null,
      ));
    }
    return DiscoveryScan(candidates: candidates, sourcesChecked: scan.sourcesChecked, warnings: scan.warnings);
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

  bool _hasActiveLink(String platform, String key) {
    final link = store.linkFor(platform, key);
    if (link == null) return false;
    return store.games().any((g) => g.id == link.gameId);
  }

  String? _gameNameById(String id) {
    for (final g in games) {
      if (g.id == id) return g.name;
    }
    return null;
  }

  /// Android「全部已安装应用」选择器里点「纳入清单」：按应用名（或字典名）建游戏并绑定包名。
  Future<({String gameId, bool created})> adoptInstalledApp(InstalledApp app, {String? name}) async {
    final d = matchDictionaryByName(app.label);
    final display = (name != null && name.trim().isNotEmpty) ? name.trim() : (d?.name ?? app.label);
    final before = _hasActiveLink('android', app.packageName);
    final rel = _storeIcon('android:${app.packageName}', app.iconPng);
    final r = store.linkGame(
      name: display,
      platform: 'android',
      kind: 'package',
      key: app.packageName,
      label: app.packageName,
      dictionaryId: d?.id,
      iconRef: rel,
    );
    if (rel != null) store.setGameIconIfEmpty(r.gameId, rel);
    final actual = _gameNameById(r.gameId) ?? display;
    lastMessage = before ? '「$actual」已在清单中' : '已把「$display」纳入清单';
    notifyListeners();
    return r;
  }

  /// 「添加游戏」对话框的统一入口。
  /// - 附带 [candidate]（Windows 路径识别出的程序/目录）或 [app]（Android 已安装应用）时，
  ///   创建/复用游戏后写本机绑定，之后才能记录它的启动；
  /// - [iconRef] 是已经存好的图标（例如从截图裁出来的）；没有时用候选/应用的图标；
  /// - 没填区服名时走默认的「默认区服 / 主账号」；填了就在新建时按填的加。
  Future<({String gameId, bool created})> addGameWithAttachments({
    required String name,
    int resetMinute = defaultResetMinute,
    String serverName = '',
    String accountName = '',
    DiscoveryCandidate? candidate,
    InstalledApp? app,
    String? iconRef,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('请先填写游戏名称');
    final sn = serverName.trim();
    final an = accountName.trim();
    final useDefault = sn.isEmpty;
    var rel = iconRef;
    String? platform;
    String kind = '';
    String key = '';
    String label = '';
    String? dictionaryId;
    List<String> extras = const [];

    if (candidate != null) {
      platform = candidate.platform;
      kind = candidate.kind;
      key = candidate.key;
      label = candidate.detail;
      dictionaryId = candidate.dictionaryId;
      rel ??= _storeIcon(candidate.key, candidate.iconPng);
      extras = candidate.extraKeys;
    } else if (app != null) {
      platform = 'android';
      kind = 'package';
      key = app.packageName;
      label = app.packageName;
      dictionaryId = matchDictionaryByName(app.label)?.id;
      rel ??= _storeIcon('android:${app.packageName}', app.iconPng);
    }

    ({String gameId, bool created}) result;
    if (platform == null) {
      final gid = store.addGame(clean, resetMinute: resetMinute, withDefaultSetup: useDefault);
      if (!useDefault) store.addServerAndAccount(gid, sn, an.isEmpty ? '主账号' : an);
      if (rel != null) store.setGameIconIfEmpty(gid, rel);
      result = (gameId: gid, created: true);
    } else {
      final r = store.linkGame(
        name: clean,
        platform: platform,
        kind: kind,
        key: key,
        label: label,
        dictionaryId: dictionaryId,
        iconRef: rel,
        resetMinute: resetMinute,
        withDefaultSetup: useDefault,
      );
      if (rel != null && rel != iconRef) store.setGameIconIfEmpty(r.gameId, rel);
      // 用户这次在「添加游戏」里明确填了新的区服和账号：无论游戏是不是已经在清单里，都照填的加上。
      if (!useDefault) {
        store.addServerAndAccount(r.gameId, sn, an.isEmpty ? '主账号' : an);
      }
      for (final extra in extras) {
        if (extra == key) continue;
        store.attachLink(
          gameId: r.gameId,
          platform: platform,
          kind: kind,
          key: extra,
          label: label,
          dictionaryId: dictionaryId,
        );
      }
      result = r;
    }
    final actual = _gameNameById(result.gameId) ?? clean;
    lastMessage = result.created ? '已添加「$actual」' : '「$actual」已在清单中';
    notifyListeners();
    return result;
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

  /// 选一张本地图片（用作游戏图标）；取消或失败返回 null。
  Future<String?> pickImage() async {
    try {
      return await platform.pickImage();
    } catch (_) {
      return null;
    }
  }

  /// Android：读取本机全部带桌面入口的应用（用于「从已安装应用里选」）。
  Future<List<InstalledApp>> listInstalledApps() => platform.listInstalledApps();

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

  /// 把内存里的 PNG（例如截图里裁出来的图标）落到应用数据目录；返回相对路径或 null。
  String? storeIconBytes(String key, List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      return _storeIcon(key, 'b64:${base64Encode(bytes)}');
    } catch (_) {
      return null;
    }
  }

  /// 相对图标路径 → 磁盘绝对路径（文件不存在时为 null）。
  String? iconAbsPath(String? rel) {
    final dir = dataDir;
    if (dir == null || rel == null || rel.isEmpty) return null;
    final f = File('$dir/$rel');
    return f.existsSync() ? f.path : null;
  }

  /// 用用户选的一张图片替换游戏图标；成功返回 null，失败返回能直接显示的原因。
  Future<String?> setGameIconFromFile(String gameId, String sourcePath) async {
    try {
      final f = File(sourcePath);
      if (!f.existsSync()) return '找不到这张图片，请重新选择';
      final bytes = f.readAsBytesSync();
      if (bytes.isEmpty) return '这张图片是空的，请换一张';
      if (bytes.length > 3 * 1024 * 1024) return '图片太大了（请选 3MB 以内的 PNG / JPG）';
      // 真解码一次（缩到 256 宽，避免大图占内存）：不是图片就明确报错，不写坏图标文件。
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 256);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      final rel = storeIconBytes('custom:$gameId:${DateTime.now().microsecondsSinceEpoch}', bytes);
      if (rel == null) return '没能把图片保存到应用目录';
      store.setGameIcon(gameId, rel);
      lastMessage = null;
      notifyListeners();
      return null;
    } catch (_) {
      return '读不出这张图片，换一张 PNG / JPG 试试';
    }
  }

  /// 恢复自动识别的图标（该游戏绑定记录里保存的原始图标）；没有就回到默认图标。
  void restoreAutoGameIcon(String gameId) {
    String ref = '';
    for (final l in store.gameLinks()) {
      if (l.gameId == gameId && (l.iconRef ?? '').isNotEmpty) {
        ref = l.iconRef!;
        break;
      }
    }
    store.setGameIcon(gameId, ref);
    lastMessage = null;
    notifyListeners();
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
    await _applyDesktopShellOptions();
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
    if (platform.isAndroid) {
      await refreshUsageAccess();
      await refreshNotificationPermission();
    }
    if (trackingEnabled) await collectLaunchesNow();
    if (syncEnabled) {
      await _startSyncIfNeeded();
      await syncAllNow();
    }
    _ensureReminderTimer();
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
        final events = await platform.usageLaunches(since: since, until: until, packages: links.keys.toList());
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

  /// 某账号在某个游戏日（默认今天）的状态。
  /// 传 [day] 时，`confirmation`/`makeupForDay` 都落在这一天；`yesterdays*` 相对这一天往前一天。
  AccountDayView viewFor(GameRow game, AccountRow account, {String? day}) {
    final reset = game.resetMinute;
    final current = serviceDayAt(now, reset);
    final viewDate = (day == null ? null : parseDayKey(day)) ?? current;
    final key = dayKey(viewDate);
    final yKey = dayKey(DateTime(viewDate.year, viewDate.month, viewDate.day - 1));
    return AccountDayView(
      account: account,
      serviceDay: key,
      resetMinute: reset,
      confirmation: store.confirmWinner(account.id, key),
      launchesToday: store.hasLaunchInWindow(game.id, viewDate, reset),
      yesterdaysMakeup: store.makeupWinner(account.id, yKey),
      yesterdaysConfirmation: store.confirmWinner(account.id, yKey),
      makeupForDay: store.makeupWinner(account.id, key),
    );
  }

  ({int done, int total}) summaryFor(GameRow game, {String? day}) {
    var done = 0;
    var total = 0;
    for (final s in game.servers) {
      for (final a in s.accounts) {
        total++;
        if (viewFor(game, a, day: day).done) done++;
      }
    }
    return (done: done, total: total);
  }

  /// 这款游戏在指定游戏日是否启动过（只作游戏级提示，不代表任何账号完成）。
  bool launchedOn(GameRow game, String day) {
    final d = parseDayKey(day);
    if (d == null) return false;
    return store.hasLaunchInWindow(game.id, d, game.resetMinute);
  }

  // ---------- 日历 ----------

  /// 每个账号的创建时刻（一次查出，供当页的日期计算复用）。
  Map<String, DateTime?> accountBirthTimes() {
    final out = <String, DateTime?>{};
    for (final g in games) {
      for (final s in g.servers) {
        for (final a in s.accounts) {
          out[a.id] = store.accountCreatedAt(a.id);
        }
      }
    }
    return out;
  }

  DateTime? _birth(String accountId, Map<String, DateTime?>? births) {
    return births != null && births.containsKey(accountId) ? births[accountId] : store.accountCreatedAt(accountId);
  }

  /// 这个账号在 [day] 这一天是不是已经存在（当天窗口结束前添加的才算）。
  /// 刚添加的账号不该让过去的日期变成「有遗漏」。
  bool accountCountsForDay(GameRow game, AccountRow account, String day, {Map<String, DateTime?>? births}) {
    final d = parseDayKey(day);
    if (d == null) return false;
    final created = _birth(account.id, births);
    if (created == null) return true; // 老数据没有创建时间：按存在处理
    final w = serviceWindow(d, game.resetMinute);
    return created.toUtc().isBefore(w.end.toUtc());
  }

  /// 某一天所有游戏的完成情况（未来日期、尚未有账号的日期 eligible 为 0）。
  CalendarDaySummary calendarSummaryFor(String day, {Map<String, DateTime?>? births}) {
    var eligible = 0;
    var done = 0;
    for (final g in games) {
      if (day.compareTo(dayKeyFor(g)) > 0) continue; // 对这款游戏来说还没到这一天
      for (final s in g.servers) {
        for (final a in s.accounts) {
          if (!accountCountsForDay(g, a, day, births: births)) continue;
          eligible++;
          if (viewFor(g, a, day: day).done) done++;
        }
      }
    }
    return CalendarDaySummary(eligible: eligible, done: done);
  }

  /// 日历里给某一天点「完成」：今天走原来的确认；过去的日子写一条补记（原记录保留）。
  /// 未来的日期、或当前游戏日之后的日子不做任何事。
  void markDoneOn(GameRow game, ServerRow server, AccountRow account, String day) {
    final currentKey = dayKeyFor(game);
    if (day.compareTo(currentKey) > 0) return;
    if (day == currentKey) {
      markDone(game, server, account);
      return;
    }
    store.makeUp(account.id, day);
    lastMessage = '已为「${account.name}」补记 $day：奖励已领完（原记录保留）';
    notifyListeners();
  }

  /// 日历里撤回某天的完成：今天撤回确认；过去的日子只撤回补记（或误点的历史确认）。
  void undoDoneOn(GameRow game, ServerRow server, AccountRow account, String day) {
    final currentKey = dayKeyFor(game);
    if (day.compareTo(currentKey) > 0) return;
    if (day == currentKey) {
      withdraw(game, server, account);
      return;
    }
    final v = viewFor(game, account, day: day);
    if (v.fixedByMakeup) {
      store.withdrawMakeup(account.id, day);
      lastMessage = '已撤回「${account.name}」$day 的补记';
      notifyListeners();
    } else if (v.confirmedDone) {
      store.withdraw(account.id, day);
      lastMessage = '已撤回「${account.name}」$day 的完成确认';
      notifyListeners();
    }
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

  // ---------- 多设备同步（M3） ----------
  //
  // 离线优先：平时完全不联网；只有用户亲手打开「设备同步」后才在局域网/热点内监听，
  // 并且只和用 6 位配对码亲手配对过的设备交换数据。关闭开关或退出应用即停止监听。

  /// 是否开启了设备同步（默认关闭；关闭时不监听任何端口）。
  bool get syncEnabled => store.setting('sync_enabled') == '1';
  bool get syncRunning => _syncEngine?.running ?? false;
  int? get syncPort => _syncEngine?.running == true ? _syncEngine!.port : null;
  PairingInvite? get syncInvite => _syncEngine?.invite;
  List<SyncPeerRow> get syncPeers => listSyncPeers(store);
  String get syncPlatform => Platform.isAndroid ? 'android' : (Platform.isWindows ? 'windows' : Platform.operatingSystem);

  /// 最近有真实同步往来的已配对设备数（左下角「已连接 N 台设备」用）。
  int get syncConnectedDeviceCount => _syncEngine?.activePeerIds.length ?? 0;

  /// 这台设备给别的设备看的名字（可在同步页修改）。
  String get deviceName {
    final v = store.setting('device_name').trim();
    if (v.isNotEmpty) return v;
    if (Platform.isAndroid) return 'Android 手机';
    if (Platform.isWindows) return 'Windows 电脑';
    return '这台设备';
  }

  void setDeviceName(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return;
    store.setSetting('device_name', clean.length > 40 ? clean.substring(0, 40) : clean);
    notifyListeners();
  }

  void _onSyncChanged() {
    if (_disposed) return;
    notifyListeners();
  }

  Future<void> _startSyncIfNeeded() async {
    if (_syncEngine != null || _disposed) return;
    final starting = _syncStarting;
    if (starting != null) return starting;
    final f = _doStartSync();
    _syncStarting = f;
    try {
      await f;
    } finally {
      if (identical(_syncStarting, f)) _syncStarting = null;
    }
  }

  Future<void> _doStartSync() async {
    final engine = SyncEngine(
      store: store,
      dataDir: dataDir,
      deviceName: () => deviceName,
      onChanged: _onSyncChanged,
    );
    _syncEngine = engine;
    syncStartError = null;
    try {
      await engine.start();
    } catch (e) {
      syncStartError = friendlySyncError(e);
      if (identical(_syncEngine, engine)) _syncEngine = null;
      try {
        await engine.stop();
      } catch (_) {}
      _onSyncChanged();
      return;
    }
    // 启动过程中用户又关掉了开关/页面销毁了：不要留下监听。
    if (_disposed || !syncEnabled) {
      if (identical(_syncEngine, engine)) _syncEngine = null;
      try {
        await engine.stop();
      } catch (_) {}
      return;
    }
    _onSyncChanged();
  }

  /// 用户手动开/关设备同步。开启失败不抛出，原因写进 [syncStartError]。
  Future<void> setSyncEnabled(bool enabled) async {
    store.setSetting('sync_enabled', enabled ? '1' : '0');
    if (enabled) {
      await _startSyncIfNeeded();
    } else {
      final engine = _syncEngine;
      _syncEngine = null;
      syncStartError = null;
      await engine?.stop();
    }
    _onSyncChanged();
  }

  Future<List<String>> localSyncAddresses() async {
    final engine = _syncEngine;
    if (engine == null || !engine.running) return const [];
    return engine.localAddresses();
  }

  /// 配对需要本机也在监听（对方要回连这台设备、把数据推过来）。
  Future<void> _ensureSyncForPairing() async {
    if (!syncEnabled) {
      await setSyncEnabled(true);
    } else {
      await _startSyncIfNeeded();
    }
    final engine = _syncEngine;
    if (engine == null || !engine.running) {
      throw SyncException(syncStartError ?? '同步服务没有开启');
    }
  }

  /// 生成一次性 6 位配对码（5 分钟有效）。会给别的设备看的配对页用。
  Future<PairingInvite> createPairingInvite() async {
    await _ensureSyncForPairing();
    return _syncEngine!.createInvite();
  }

  /// 作为发起方：用对方的地址 + 配对码配对，成功后立刻同步一轮。
  Future<SyncPeerRow> pairWithDevice({required String host, required int port, required String code}) async {
    await _ensureSyncForPairing();
    final peer = await _syncEngine!.pairWithDevice(host: host, port: port, code: code);
    await _syncEngine!.syncPeer(peer.deviceId);
    _onSyncChanged();
    return peer;
  }

  Future<List<NearbyDevice>> discoverNearbyDevices() async {
    final engine = _syncEngine;
    if (engine == null || !engine.running) return const [];
    return engine.discoverNearby();
  }

  Future<SyncRoundResult?> syncPeerNow(String deviceId) async {
    final engine = _syncEngine;
    if (engine == null || !engine.running) return null;
    return engine.syncPeer(deviceId);
  }

  Future<void> syncAllNow() async {
    final engine = _syncEngine;
    if (engine == null || !engine.running) return;
    await engine.syncAll();
  }

  void unpairDevice(String deviceId) {
    removeSyncPeer(store, deviceId);
    notifyListeners();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    // Android：内容/状态一变就（合并到微任务里）把最新排程交给原生重新排。
    // Windows 不需要原生排程，这里直接跳过。
    if (!_disposed) _scheduleReminderSyncIfNeeded();
  }

  // ---------- 每日提醒（M4） ----------
  //
  // 默认关闭；只有用户亲手打开并设置时间后才提醒。提醒内容只读「今日未确认」，
  // 绝不自动改任何确认状态。Windows：应用内计时器 + 托盘气泡（应用退出后提醒停止）；
  // Android：把当天待确认文案与设置交给系统 AlarmManager（进程被划掉后仍按最近一次排程提醒）。

  ReminderPlatform? get reminderPlatform =>
      platform is ReminderPlatform ? platform as ReminderPlatform : null;

  /// 当前平台能否弹系统通知（Windows / Android 为 true；测试用的 Noop 为 false）。
  bool get reminderSupported => reminderPlatform?.supportsNotifications ?? false;

  /// 主动提醒总开关（默认关；未开启时既不弹通知，Android 也不会排系统闹钟）。
  bool get reminderEnabled => store.setting('notify_enabled') == '1';

  /// 每日提醒时间（分钟数，0–1439）；默认 21:00。
  int get reminderMinute =>
      normalizeReminderMinute(int.tryParse(store.setting('notify_minute'))) ?? defaultReminderMinute;

  /// 重复间隔（分钟，0 = 当天只提醒一次）；默认不重复。
  int get reminderRepeatMinutes => normalizeReminderRepeat(int.tryParse(store.setting('notify_repeat_min')));

  /// true = Android：到点通知由原生 AlarmManager 负责；false = Windows 或测试。
  bool get reminderUsesNativeSchedule => reminderPlatform != null && !reminderPlatform!.usesInAppReminderTimer;

  /// Android 通知权限；其它平台或尚未检查时为 null。
  bool? get notificationPermissionGranted => _notificationPermission;

  bool get autostartSupported => reminderPlatform?.supportsAutoStart ?? false;

  /// Windows 开机自启开关（默认关；写入 HKCU Run 后带 --tray 静默启动）。
  bool get autostartEnabled => store.setting('autostart_enabled') == '1';

  /// Windows 关闭窗口时是否隐藏到托盘继续运行（提醒或启动记录任一开启就需要常驻）。
  bool get desktopCloseToTrayActive => platform.isWindows && (reminderEnabled || trackingEnabled);

  /// 今天还没确认的账号（按首页的游戏/区服/账号顺序）。只读，不写库。
  List<ReminderPending> reminderPending() {
    final out = <ReminderPending>[];
    for (final g in games) {
      for (final s in g.servers) {
        for (final a in s.accounts) {
          if (!viewFor(g, a).done) {
            out.add(ReminderPending(
              gameId: g.id,
              gameName: g.name,
              accountId: a.id,
              accountName: a.name,
            ));
          }
        }
      }
    }
    return out;
  }

  /// 生成一份最新排程（Android 原生 / 设置页预览用）。[ReminderSchedule.enabled] 为 false
  /// 时原生必须取消已排的闹钟。
  ReminderSchedule buildReminderSchedule() {
    final pending = reminderPending();
    final today = todayReminderContent(pending);
    final fallback = fallbackReminderContent();
    return ReminderSchedule(
      enabled: reminderEnabled,
      minute: reminderMinute,
      repeatMinutes: reminderRepeatMinutes,
      todayKey: dayKey(now),
      todayPending: pending.isNotEmpty,
      todayTitle: today.title,
      todayBody: today.body,
      allTitle: fallback.title,
      allBody: fallback.body,
    );
  }

  /// 设置页「下次提醒」预览用；未开启时返回 null。
  DateTime? nextReminderPreview() {
    if (!reminderEnabled) return null;
    return nextReminderSlot(now, reminderMinute, reminderRepeatMinutes,
        todayPending: reminderPending().isNotEmpty);
  }

  /// 确保 Windows 的应用内提醒计时器与开关一致；Android 这里什么也不做。
  void _ensureReminderTimer() {
    final p = reminderPlatform;
    if (p == null || !p.usesInAppReminderTimer) return;
    if (!reminderEnabled) {
      _reminderTimer?.cancel();
      _reminderTimer = null;
      return;
    }
    _reminderTimer ??= Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_checkDueReminder()));
    unawaited(_checkDueReminder());
  }

  /// Windows：每 10 秒看一次「最近一个提醒槽位」是否到点且还没处理过。
  Future<void> _checkDueReminder() async {
    if (_disposed || _reminderCheckRunning) return;
    final p = reminderPlatform;
    if (p == null || !p.usesInAppReminderTimer || !reminderEnabled) return;
    _reminderCheckRunning = true;
    try {
      final n = now;
      final slot = latestReminderSlot(n, reminderMinute, reminderRepeatMinutes);
      if (slot == null) return;
      final key = reminderSlotKey(slot);
      if (store.setting('notify_last_slot') == key) return;
      // 应用当时没在运行而错过的槽位不补发：只把这个槽位记为已处理。
      if (n.difference(slot) > const Duration(minutes: 2)) {
        store.setSetting('notify_last_slot', key);
        return;
      }
      store.setSetting('notify_last_slot', key);
      final pending = reminderPending();
      if (pending.isEmpty) return; // 今天的都确认完了：到点静默跳过
      final content = todayReminderContent(pending);
      bool ok;
      try {
        ok = await p.showNotification(title: content.title, body: content.body);
      } catch (_) {
        ok = false;
      }
      if (!ok && !_disposed) {
        reminderNotice = '到了提醒时间，但系统没有接受通知（Windows 需要托盘图标就绪）。';
        notifyListeners();
      }
    } finally {
      _reminderCheckRunning = false;
    }
  }

  /// 把排程合并到微任务里推给 Android 原生；内容没变不会重复跨平台调用。
  void _scheduleReminderSyncIfNeeded() {
    final p = reminderPlatform;
    if (p == null || p.usesInAppReminderTimer || _disposed) return;
    if (_reminderSyncQueued) return;
    _reminderSyncQueued = true;
    scheduleMicrotask(() {
      _reminderSyncQueued = false;
      unawaited(_pushReminderSchedule());
    });
  }

  Future<void> _pushReminderSchedule({bool force = false}) async {
    final p = reminderPlatform;
    if (p == null || p.usesInAppReminderTimer || _disposed) return;
    final schedule = buildReminderSchedule();
    if (!force && schedule.signature == _lastScheduleSignature) return;
    _lastScheduleSignature = schedule.signature;
    try {
      await p.syncReminderSchedule(schedule);
    } catch (_) {}
  }

  /// 用户亲手打开/关闭每日提醒。打开时在 Android 上会请求系统通知权限。
  Future<void> setReminderEnabled(bool enabled) async {
    store.setSetting('notify_enabled', enabled ? '1' : '0');
    reminderNotice = null;
    final p = reminderPlatform;
    if (enabled && p != null && p.supportsNotificationPermission) {
      var granted = await p.notificationPermissionGranted();
      if (!granted) granted = await p.requestNotificationPermission();
      _notificationPermission = granted;
      if (!granted) reminderNotice = '系统通知权限还没打开：请允许每日二游发送通知，否则到点提醒可能不会出现。';
    }
    await _applyDesktopShellOptions();
    await _pushReminderSchedule(force: true);
    _ensureReminderTimer();
    if (!_disposed) notifyListeners();
  }

  /// 修改每日提醒时间（0–1439 分钟）。
  Future<void> setReminderMinute(int minute) async {
    final clean = normalizeReminderMinute(minute);
    if (clean == null) return;
    store.setSetting('notify_minute', '$clean');
    reminderNotice = null;
    await _pushReminderSchedule(force: true);
    _ensureReminderTimer();
    if (!_disposed) notifyListeners();
  }

  /// 修改重复间隔（0 = 不重复；15 / 30 / 60 分钟为一组选项）。
  Future<void> setReminderRepeatMinutes(int minutes) async {
    final clean = normalizeReminderRepeat(minutes);
    store.setSetting('notify_repeat_min', '$clean');
    reminderNotice = null;
    await _pushReminderSchedule(force: true);
    _ensureReminderTimer();
    if (!_disposed) notifyListeners();
  }

  /// 重新读取 Android 通知权限状态（从系统设置返回时调用）。
  Future<void> refreshNotificationPermission() async {
    final p = reminderPlatform;
    if (p == null || !p.supportsNotificationPermission) {
      _notificationPermission = null;
      return;
    }
    final v = await p.notificationPermissionGranted();
    final changed = v != _notificationPermission;
    _notificationPermission = v;
    if (changed && !_disposed) notifyListeners();
  }

  /// Android：在应用内向系统申请通知权限（Android 13+ 的系统弹窗）。
  Future<void> requestReminderPermission() async {
    final p = reminderPlatform;
    if (p == null || !p.supportsNotificationPermission) return;
    final v = await p.requestNotificationPermission();
    _notificationPermission = v;
    reminderNotice = v ? null : '通知权限还没打开：可以在系统设置里允许每日二游发送通知。';
    if (!_disposed) notifyListeners();
  }

  Future<void> openReminderNotificationSettings() async {
    try {
      await reminderPlatform?.openNotificationSettings();
    } catch (_) {}
  }

  /// 立刻试发一条系统通知（Windows 托盘气泡 / Android 通知栏）。需要先打开提醒开关。
  Future<bool> sendTestNotification() async {
    final p = reminderPlatform;
    if (p == null || !p.supportsNotifications) {
      reminderNotice = '当前平台不支持系统通知。';
      if (!_disposed) notifyListeners();
      return false;
    }
    if (!reminderEnabled) {
      reminderNotice = '请先打开「每日提醒」开关，再试发通知。';
      if (!_disposed) notifyListeners();
      return false;
    }
    final pending = reminderPending();
    final content = pending.isEmpty ? fallbackReminderContent() : todayReminderContent(pending);
    bool ok;
    try {
      ok = await p.showNotification(title: '【测试】${content.title}', body: content.body);
    } catch (_) {
      ok = false;
    }
    reminderNotice = ok ? '测试通知已发出：请看托盘通知 / 通知栏。' : '系统没有接受通知：请检查通知权限（Windows 需要托盘图标就绪）。';
    if (!_disposed) notifyListeners();
    return ok;
  }

  /// Windows：把「关闭窗口是否隐藏到托盘」同步给 runner；并把已开启的开机自启重写为当前 exe 路径。
  Future<void> _applyDesktopShellOptions() async {
    final p = reminderPlatform;
    if (p == null || !platform.isWindows) return;
    final want = desktopCloseToTrayActive;
    if (_lastCloseToTraySent != want) {
      try {
        final ok = await p.setCloseToTray(want);
        if (ok) _lastCloseToTraySent = want;
      } catch (_) {}
    }
    if (autostartEnabled && !_autoStartRegistered && p.supportsAutoStart) {
      try {
        _autoStartRegistered = await p.setAutoStart(true);
      } catch (_) {
        _autoStartRegistered = false;
      }
    }
  }

  /// Windows：打开/关闭开机自启（登录后 `daily_gacha.exe --tray` 静默到托盘）。
  Future<void> setAutoStartEnabled(bool enabled) async {
    final p = reminderPlatform;
    if (p == null || !p.supportsAutoStart) return;
    bool ok;
    try {
      ok = await p.setAutoStart(enabled);
    } catch (_) {
      ok = false;
    }
    if (ok) {
      store.setSetting('autostart_enabled', enabled ? '1' : '0');
      _autoStartRegistered = enabled;
      reminderNotice = enabled ? '已设为开机自启：登录 Windows 后会在托盘静默启动。' : '已关闭开机自启。';
    } else {
      reminderNotice = '修改开机自启失败：系统没有接受对注册表的写入。';
    }
    if (!_disposed) notifyListeners();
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
