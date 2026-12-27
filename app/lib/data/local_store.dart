import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

import '../core/calendar.dart';
import '../core/vectors.dart';

/// 离线优先的第一版本地库：SQLite 文件 + 追加式操作日志。
/// 只保存事实；「现在是什么状态」一律由下面的查询算出。
class LocalStore {
  final Database db;
  final String deviceId;
  final DateTime Function()? _clock;

  LocalStore._(this.db, this.deviceId, this._clock);

  /// 打开一个文件（或 ':memory:'）。必须设置本机设备 ID。
  /// [now] 可选，给测试注入可变的时钟；缺省用系统时间。
  static LocalStore open(String path, {required String deviceId, DateTime Function()? now}) {
    final db = sqlite3.open(path);
    final store = LocalStore._(db, deviceId, now);
    db.execute('PRAGMA foreign_keys = ON');
    if (path != ':memory:') {
      db.execute('PRAGMA journal_mode = WAL');
    }
    store._migrate();
    return store;
  }

  void close() => db.close();

  void _migrate() {
    final v = db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (v >= 4) return;
    db.execute('BEGIN');
    try {
      if (v < 1) {
        db.execute('''
        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS games(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          reset_minute INTEGER,
          icon_ref TEXT,
          created_at TEXT NOT NULL,
          deleted_at TEXT
        );
        CREATE TABLE IF NOT EXISTS servers(
          id TEXT PRIMARY KEY,
          game_id TEXT NOT NULL REFERENCES games(id),
          name TEXT NOT NULL,
          reset_minute INTEGER,
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          deleted_at TEXT
        );
        CREATE TABLE IF NOT EXISTS accounts(
          id TEXT PRIMARY KEY,
          server_id TEXT NOT NULL REFERENCES servers(id),
          name TEXT NOT NULL,
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          deleted_at TEXT
        );
        CREATE TABLE IF NOT EXISTS confirm_ops(
          op_id TEXT PRIMARY KEY,
          account_id TEXT NOT NULL REFERENCES accounts(id),
          service_day TEXT NOT NULL,
          completed INTEGER NOT NULL CHECK(completed IN (0,1)),
          clock INTEGER NOT NULL,
          device_id TEXT NOT NULL,
          recorded_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_confirm_account_day ON confirm_ops(account_id, service_day);
        CREATE TABLE IF NOT EXISTS makeup_ops(
          op_id TEXT PRIMARY KEY,
          account_id TEXT NOT NULL REFERENCES accounts(id),
          target_day TEXT NOT NULL,
          makeup INTEGER NOT NULL CHECK(makeup IN (0,1)),
          clock INTEGER NOT NULL,
          device_id TEXT NOT NULL,
          recorded_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_makeup_account_day ON makeup_ops(account_id, target_day);
        CREATE TABLE IF NOT EXISTS launch_facts(
          event_id TEXT PRIMARY KEY,
          game_id TEXT NOT NULL REFERENCES games(id),
          source_device_id TEXT NOT NULL,
          started_at TEXT NOT NULL,
          collected_at TEXT NOT NULL,
          source TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_launch_game_time ON launch_facts(game_id, started_at);
        CREATE TABLE IF NOT EXISTS field_set_ops(
          op_id TEXT PRIMARY KEY,
          entity_kind TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          field TEXT NOT NULL,
          value TEXT NOT NULL,
          clock INTEGER NOT NULL,
          device_id TEXT NOT NULL,
          applied INTEGER NOT NULL DEFAULT 1
        );
        CREATE TABLE IF NOT EXISTS delete_ops(
          op_id TEXT PRIMARY KEY,
          entity_kind TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          clock INTEGER NOT NULL,
          device_id TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS day_overrides(
          account_id TEXT NOT NULL,
          service_day TEXT NOT NULL,
          reset_minute INTEGER NOT NULL,
          PRIMARY KEY(account_id, service_day)
        );
        CREATE TABLE IF NOT EXISTS settings(
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        );
      ''');
        final stmt = db.prepare('INSERT OR IGNORE INTO meta(key, value) VALUES (?, ?)');
        stmt.execute(['device_id', deviceId]);
        stmt.execute(['lamport', '0']);
        stmt.execute(['schema_version', '1']);
        stmt.close();
      }
      if (v < 2) {
        _migratePerGameReset();
        _setMeta('schema_version', '2');
        db.execute('PRAGMA user_version = 2');
      }
      if (v < 3) {
        // v3（M2）：本机识别到的游戏与清单条目的绑定 + 图标引用。
        // 一张 game_links 行代表「这台设备的某个程序/包属于哪款游戏」。
        // 只在本机使用，不参与多设备合并；同步时由 game / icon_ref 等字段承载。
        db.execute('''
        CREATE TABLE IF NOT EXISTS game_links(
          id TEXT PRIMARY KEY,
          game_id TEXT NOT NULL REFERENCES games(id),
          platform TEXT NOT NULL,
          kind TEXT NOT NULL,
          link_key TEXT NOT NULL,
          label TEXT NOT NULL,
          dictionary_id TEXT,
          icon_ref TEXT,
          linked_at TEXT NOT NULL,
          UNIQUE(platform, link_key)
        );
        CREATE INDEX IF NOT EXISTS idx_links_game ON game_links(game_id);
        ''');
        _setMeta('schema_version', '3');
        db.execute('PRAGMA user_version = 3');
      }
      if (v < 4) {
        // v4（M3）：已配对的其他设备。地址与共享密钥只留在本机，不属于同步表清单。
        db.execute('''
        CREATE TABLE IF NOT EXISTS sync_peers(
          device_id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          platform TEXT NOT NULL,
          address TEXT NOT NULL,
          token TEXT NOT NULL,
          paired_at TEXT NOT NULL,
          last_synced_at TEXT,
          last_result TEXT
        );
        ''');
        _setMeta('schema_version', '4');
        db.execute('PRAGMA user_version = 4');
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// v1 → v2：旧库的游戏没有自己的重置时间时继承「全局默认」。
  /// 从这一版起每款游戏都保存自己的刷新时间：把旧的有效值固化到游戏上，
  /// 并补一条字段操作，保持「表里的列只是 field_set_ops 的读模型」。
  /// 每个被固化的游戏单独占一个时钟值，避免同一设备同一时钟的同字段冲突。
  void _migratePerGameReset() {
    final rawLegacy = int.tryParse(_setting('global_reset_minute'));
    final legacy = (rawLegacy != null && rawLegacy >= 0 && rawLegacy <= 1439) ? rawLegacy : defaultResetMinute;
    final rows = db.select('SELECT id, reset_minute FROM games');
    for (final r in rows) {
      final gid = r['id'] as String;
      final cur = currentFieldValue('game', gid, 'reset_minute');
      if (cur != null && cur.isNotEmpty) continue;
      // 旧库里游戏自己有值的（哪怕没有字段日志）优先保留；否则用旧全局默认。
      final own = r['reset_minute'] as int?;
      final fallback = (own != null && own >= 0 && own <= 1439) ? own : legacy;
      final clock = _lamport() + 1;
      _setMeta('lamport', '$clock');
      db.execute('UPDATE games SET reset_minute=? WHERE id=?', [fallback, gid]);
      _addFieldOp(clock, 'game', gid, 'reset_minute', '$fallback');
    }
    // 旧的全局默认值已经物化到每款游戏上，这个设置不再参与任何计算。
    db.execute("DELETE FROM settings WHERE key='global_reset_minute'");
  }

  int _lamport() => int.parse(db.select('SELECT value FROM meta WHERE key=?', ['lamport']).single.columnAt(0) as String);
  void _setMeta(String key, String value) =>
      db.execute('INSERT INTO meta(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value', [key, value]);
  void _bumpLamport(int observed) {
    final current = _lamport();
    if (observed > current) _setMeta('lamport', '$observed');
  }

  /// 本机 Lamport 时钟当前值（多设备同步导入后观察远端时钟用）。
  int get lamportValue => _lamport();

  /// 收到远端操作后推进本机时钟：下一次本地写入的时钟一定大于它。
  void observeClock(int remoteClock) => _bumpLamport(remoteClock);

  /// 本机设备 ID；首次打开时由调用方生成并持久化。
  String get storedDeviceId => db.select('SELECT value FROM meta WHERE key=?', ['device_id']).single.columnAt(0) as String;

  /// 开始一次事务并把即将写入的时钟值留到提交后再观察也无妨：
  /// tick 立即持久化，进程在提交前崩掉只会跳号，不会重复使用。
  T _write<T>(T Function(int clock) body) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final clock = _lamport() + 1;
      _setMeta('lamport', '$clock');
      final result = body(clock);
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  String _id(int clock, String prefix) => '$prefix-$deviceId-$clock';

  // ---------- 手动清单（M1 的核心闭环） ----------

  /// 新建游戏。默认同时建一个「默认区服 / 主账号」，方便一步开始用；
  /// 已经准备好自己的区服和账号时传 withDefaultSetup: false。
  String addGame(String name, {int resetMinute = defaultResetMinute, bool withDefaultSetup = true}) {
    final clean = _requireName(name);
    final reset = parseResetMinute(resetMinute);
    final now = clockNow().toIso8601String();
    return _write((c) {
      final gid = _uuidLike('g');
      db.execute('INSERT INTO games(id,name,reset_minute,created_at) VALUES(?,?,?,?)', [gid, clean, reset, now]);
      _addFieldOp(c, 'game', gid, 'name', clean);
      _addFieldOp(c, 'game', gid, 'reset_minute', '$reset');
      if (withDefaultSetup) {
        final sid = _uuidLike('s');
        db.execute('INSERT INTO servers(id,game_id,name,created_at) VALUES(?,?,?,?)', [sid, gid, '默认区服', now]);
        final aid = _uuidLike('a');
        db.execute('INSERT INTO accounts(id,server_id,name,created_at) VALUES(?,?,?,?)', [aid, sid, '主账号', now]);
        _addFieldOp(c, 'server', sid, 'game_id', gid);
        _addFieldOp(c, 'server', sid, 'name', '默认区服');
        _addFieldOp(c, 'account', aid, 'server_id', sid);
      }
      return gid;
    });
  }

  String addServer(String gameId, String name) {
    final clean = _requireName(name);
    return _write((c) {
      final exists = db.select('SELECT 1 FROM games WHERE id=? AND deleted_at IS NULL', [gameId]);
      if (exists.isEmpty) throw StateError('找不到游戏');
      final sid = _uuidLike('s');
      db.execute('INSERT INTO servers(id,game_id,name,created_at) VALUES(?,?,?,?)', [sid, gameId, clean, clockNow().toIso8601String()]);
      _addFieldOp(c, 'server', sid, 'game_id', gameId);
      return sid;
    });
  }

  String addAccount(String serverId, String name) {
    final clean = _requireName(name);
    return _write((c) {
      final exists = db.select('SELECT 1 FROM servers WHERE id=? AND deleted_at IS NULL', [serverId]);
      if (exists.isEmpty) throw StateError('找不到区服');
      final aid = _uuidLike('a');
      db.execute('INSERT INTO accounts(id,server_id,name,created_at) VALUES(?,?,?,?)', [aid, serverId, clean, clockNow().toIso8601String()]);
      _addFieldOp(c, 'account', aid, 'server_id', serverId);
      return aid;
    });
  }

  /// 一步建好「区服 + 账号」；账号名可留空（默认「主账号」）。
  /// 若该游戏下已有同名区服，则把账号加到那个区服里，不重复建区服。
  void addServerAndAccount(String gameId, String serverName, String accountName) {
    final sname = _requireName(serverName);
    final aname = accountName.trim().isEmpty ? '主账号' : _requireName(accountName);
    final existing = db.select('SELECT id FROM servers WHERE game_id=? AND name=? AND deleted_at IS NULL', [gameId, sname]);
    final sid = existing.isEmpty ? addServer(gameId, sname) : existing.first['id'] as String;
    addAccount(sid, aname);
  }

  void renameGame(String gameId, String name) => _requireName(name).isEmpty ? throw ArgumentError('名称不能为空') : _setField('game', gameId, 'name', _requireName(name));
  void renameServer(String serverId, String name) => _setField('server', serverId, 'name', _requireName(name));
  void renameAccount(String accountId, String name) => _setField('account', accountId, 'name', _requireName(name));

  /// 每款游戏都必须有自己的刷新时间；不存在「清空 = 继承全局」了。
  void setGameReset(String gameId, int minute) {
    final exists = db.select('SELECT 1 FROM games WHERE id=? AND deleted_at IS NULL', [gameId]);
    if (exists.isEmpty) throw StateError('找不到游戏');
    _setField('game', gameId, 'reset_minute', '${parseResetMinute(minute)}');
  }

  String _requireName(String name) {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 80) throw ArgumentError('名称需为 1–80 个字');
    return clean;
  }

  void _addFieldOp(int clock, String kind, String entityId, String field, String value) {
    db.execute('INSERT INTO field_set_ops(op_id,entity_kind,entity_id,field,value,clock,device_id) VALUES(?,?,?,?,?,?,?)',
        ['${_id(clock, 'f')}:$kind:$field', kind, entityId, field, value, clock, deviceId]);
  }

  /// 当前已应用的字段值操作（每个实体每个字段取最高版本）。
  void _setField(String kind, String entityId, String field, String value) {
    final current = currentFieldValue(kind, entityId, field);
    if (current == value) return;
    final v = currentVector(kind, entityId, field);
    // 见过更高的远端值后再改，必须产生比它更高的本机时钟。
    if (v != null) _bumpLamport(v.clock);
    _write((c) => _addFieldOp(c, kind, entityId, field, value));
    // 表上的列是当前值的读模型，改名/改重置时间后同步维护，
    // 这样像「同名区服」查询这类按列查的逻辑不会看到旧值。
    if (field == 'name') {
      db.execute('UPDATE ${kind}s SET name=? WHERE id=?', [value, entityId]);
    } else if (field == 'reset_minute') {
      db.execute('UPDATE ${kind}s SET reset_minute=? WHERE id=?', [value.isEmpty ? null : int.tryParse(value), entityId]);
    } else if (field == 'icon_ref' && kind == 'game') {
      db.execute('UPDATE games SET icon_ref=? WHERE id=?', [value, entityId]);
    }
  }

  /// 软删除：种子下的实体整体隐藏；不改历史确认、不删启动事实。
  void deleteGame(String gameId) => _write((c) {
    final now = clockNow().toIso8601String();
    db.execute('UPDATE games SET deleted_at=? WHERE id=?', [now, gameId]);
    _addDeleteOp(c, 'game', gameId);
    for (final s in db.select('SELECT id FROM servers WHERE game_id=?', [gameId])) {
      final sid = s['id'] as String;
      db.execute('UPDATE servers SET deleted_at=? WHERE id=?', [now, sid]);
      _addDeleteOp(c, 'server', sid);
      for (final a in db.select('SELECT id FROM accounts WHERE server_id=?', [sid])) {
        final aid = a['id'] as String;
        db.execute('UPDATE accounts SET deleted_at=? WHERE id=?', [now, aid]);
        _addDeleteOp(c, 'account', aid);
      }
    }
  });

  void deleteServer(String serverId) => _write((c) {
    final now = clockNow().toIso8601String();
    db.execute('UPDATE servers SET deleted_at=? WHERE id=?', [now, serverId]);
    _addDeleteOp(c, 'server', serverId);
    for (final a in db.select('SELECT id FROM accounts WHERE server_id=?', [serverId])) {
      final aid = a['id'] as String;
      db.execute('UPDATE accounts SET deleted_at=? WHERE id=?', [now, aid]);
      _addDeleteOp(c, 'account', aid);
    }
  });

  void deleteAccount(String accountId) => _write((c) {
    final now = clockNow().toIso8601String();
    db.execute('UPDATE accounts SET deleted_at=? WHERE id=?', [now, accountId]);
    _addDeleteOp(c, 'account', accountId);
  });

  void _addDeleteOp(int clock, String kind, String entityId) {
    db.execute('INSERT INTO delete_ops(op_id,entity_kind,entity_id,clock,device_id) VALUES(?,?,?,?,?)',
        ['${_id(clock, 'd')}:$kind', kind, entityId, clock, deviceId]);
  }

  /// 墓碑数量，供测试与将来同步审计使用。
  int deleteOpsCount() => db.select('SELECT COUNT(*) AS n FROM delete_ops').single['n']! as int;

  /// 没有持久化时间的时钟：由调用方在操作时传入更准确，但 app 需要默认。
  DateTime clockNow() => (_clock?.call() ?? DateTime.now()).toUtc();

  // ---------- 每日确认、撤回、补记 ----------

  /// 用户亲手点「每日奖励已领完」。不带日期时由调用方计算 serviceDay。
  void confirm(String accountId, String serviceDay) => _addConfirm(accountId, serviceDay, true);
  void withdraw(String accountId, String serviceDay) => _addConfirm(accountId, serviceDay, false);
  void _addConfirm(String accountId, String day, bool completed) {
    if (parseDayKey(day) == null) throw ArgumentError('日期格式应为 YYYY-MM-DD');
    _write((c) {
      final check = db.select('SELECT 1 FROM accounts WHERE id=? AND deleted_at IS NULL', [accountId]);
      if (check.isEmpty) throw StateError('找不到账号');
      db.execute('INSERT INTO confirm_ops(op_id,account_id,service_day,completed,clock,device_id,recorded_at) VALUES(?,?,?,?,?,?,?)',
          [_id(c, 'c'), accountId, day, completed ? 1 : 0, c, deviceId, clockNow().toIso8601String()]);
    });
  }

  void makeUp(String accountId, String targetDay) => _addMakeup(accountId, targetDay, true);
  void withdrawMakeup(String accountId, String targetDay) => _addMakeup(accountId, targetDay, false);
  void _addMakeup(String accountId, String day, bool makeup) {
    if (parseDayKey(day) == null) throw ArgumentError('日期格式应为 YYYY-MM-DD');
    _write((c) {
      final check = db.select('SELECT 1 FROM accounts WHERE id=? AND deleted_at IS NULL', [accountId]);
      if (check.isEmpty) throw StateError('找不到账号');
      db.execute('INSERT INTO makeup_ops(op_id,account_id,target_day,makeup,clock,device_id,recorded_at) VALUES(?,?,?,?,?,?,?)',
          [_id(c, 'm'), accountId, day, makeup ? 1 : 0, c, deviceId, clockNow().toIso8601String()]);
    });
  }

  /// 某个账号某日的赢家确认操作（没有就是 null）。
  ConfirmOp? confirmWinner(String accountId, String day) {
    final rows = db.select('SELECT * FROM confirm_ops WHERE account_id=? AND service_day=?', [accountId, day]);
    if (rows.isEmpty) return null;
    var best = rows.first;
    for (final r in rows.skip(1)) {
      if (_cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String) > 0 ||
          (_cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String) == 0 &&
              (r['op_id'] as String).compareTo(best['op_id'] as String) > 0)) {
        best = r;
      }
    }
    return ConfirmOp(
      opId: best['op_id'] as String,
      accountId: best['account_id'] as String,
      serviceDay: best['service_day'] as String,
      completed: (best['completed'] as int) == 1,
      clock: best['clock'] as int,
      deviceId: best['device_id'] as String,
      recordedAt: DateTime.parse(best['recorded_at'] as String),
    );
  }

  MakeupOp? makeupWinner(String accountId, String day) {
    final rows = db.select('SELECT * FROM makeup_ops WHERE account_id=? AND target_day=?', [accountId, day]);
    if (rows.isEmpty) return null;
    var best = rows.first;
    for (final r in rows.skip(1)) {
      if (_cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String) > 0 ||
          (_cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String) == 0 &&
              (r['op_id'] as String).compareTo(best['op_id'] as String) > 0)) {
        best = r;
      }
    }
    return MakeupOp(
      opId: best['op_id'] as String,
      accountId: best['account_id'] as String,
      targetDay: best['target_day'] as String,
      makeup: (best['makeup'] as int) == 1,
      clock: best['clock'] as int,
      deviceId: best['device_id'] as String,
      recordedAt: DateTime.parse(best['recorded_at'] as String),
    );
  }

  static int _cmp(int ca, String da, int cb, String db) {
    final c = ca.compareTo(cb);
    return c != 0 ? c : da.compareTo(db);
  }

  /// 当前字段：只看尚未删除实体的最高版本字段操作。
  String? currentFieldValue(String kind, String entityId, String field) {
    final rows = db.select('SELECT value, clock, device_id, op_id FROM field_set_ops WHERE entity_kind=? AND entity_id=? AND field=?',
        [kind, entityId, field]);
    if (rows.isEmpty) return null;
    var best = rows.first;
    for (final r in rows.skip(1)) {
      if (_cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String) > 0 ||
          (_cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String) == 0 &&
              (r['op_id'] as String).compareTo(best['op_id'] as String) > 0)) {
        best = r;
      }
    }
    return best['value'] as String;
  }

  VersionVector? currentVector(String kind, String entityId, String field) {
    final rows = db.select('SELECT clock, device_id, op_id FROM field_set_ops WHERE entity_kind=? AND entity_id=? AND field=?',
        [kind, entityId, field]);
    if (rows.isEmpty) return null;
    var best = rows.first;
    for (final r in rows.skip(1)) {
      final cmp = _cmp(r['clock'] as int, r['device_id'] as String, best['clock'] as int, best['device_id'] as String);
      if (cmp > 0 || (cmp == 0 && (r['op_id'] as String).compareTo(best['op_id'] as String) > 0)) best = r;
    }
    return VersionVector(best['clock'] as int, best['device_id'] as String, best['op_id'] as String);
  }

  // ---------- 启动记录（只追加的游戏级事实） ----------

  /// 写一条启动事实。重复投递同一个 eventId 不会重复写入；返回是否真的新增了一行。
  bool addLaunchFact(LaunchFact fact) {
    // 启动记录没有时钟，只追加；重复投递同一 eventId 只生效一次。
    // 外键：(game_id → games.id)；游戏被物理删除时随之删除（M1 仅软删除，不会走到这里）。
    db.execute('INSERT OR IGNORE INTO launch_facts(event_id,game_id,source_device_id,started_at,collected_at,source) VALUES(?,?,?,?,?,?)',
        [fact.eventId, fact.gameId, fact.sourceDeviceId, fact.startedAt.toUtc().toIso8601String(),
         fact.collectedAt.toUtc().toIso8601String(), fact.source]);
    return db.updatedRows > 0;
  }

  // ---------- 本机识别绑定（M2，不进同步） ----------

  /// 这台设备上所有仍然有效的游戏绑定（所属游戏未删除）。
  List<GameLinkRow> gameLinks() {
    final rows = db.select(
        'SELECT l.* FROM game_links l JOIN games g ON g.id = l.game_id WHERE g.deleted_at IS NULL ORDER BY l.linked_at, l.id');
    return rows.map(_linkFrom).toList();
  }

  GameLinkRow? linkFor(String platform, String key) {
    final rows = db.select('SELECT * FROM game_links WHERE platform=? AND link_key=? LIMIT 1', [platform, key]);
    if (rows.isEmpty) return null;
    return _linkFrom(rows.first);
  }

  GameLinkRow _linkFrom(Row r) => GameLinkRow(
        id: r['id'] as String,
        gameId: r['game_id'] as String,
        platform: r['platform'] as String,
        kind: r['kind'] as String,
        key: r['link_key'] as String,
        label: r['label'] as String,
        dictionaryId: r['dictionary_id'] as String?,
        iconRef: r['icon_ref'] as String?,
        linkedAt: r['linked_at'] as String,
      );

  /// 把一个刚打开的本机程序/已安装包纳入清单。
  /// - 该 key 已属于某个未删除的游戏：幂等返回那个游戏，不重复建。
  /// - 否则如果清单里已有一款同名游戏（例如之前手动添加过）：把绑定挂到它下面，不再建重复项。
  /// - 否则新建游戏（自带一个「默认区服 / 主账号」），写绑定，并可写入字典标识与图标。
  /// - [iconRef] 是应用数据目录下的相对路径（由调用方复制好），写进绑定的同时写进游戏字段日志；
  ///   游戏已有图标时保留原图标，不覆盖。
  /// 返回 `(gameId, created)`；`created` 表示这次是否新建了游戏。
  ({String gameId, bool created}) linkGame({
    required String name,
    required String platform,
    required String kind,
    required String key,
    required String label,
    String? dictionaryId,
    String? iconRef,
    int resetMinute = defaultResetMinute,
    bool withDefaultSetup = true,
  }) {
    final existing = linkFor(platform, key);
    if (existing != null) {
      final alive = db.select('SELECT 1 FROM games WHERE id=? AND deleted_at IS NULL', [existing.gameId]);
      if (alive.isNotEmpty) return (gameId: existing.gameId, created: false);
      // 绑定的游戏已被移除：解除旧绑定，再按当前清单重新挂靠。
      db.execute('DELETE FROM game_links WHERE id=?', [existing.id]);
    }
    final clean = _requireName(name);
    final sameName = db.select('SELECT id FROM games WHERE name=? AND deleted_at IS NULL ORDER BY created_at, id LIMIT 1', [clean]);
    final created = sameName.isEmpty;
    final gid = created
        ? addGame(clean, resetMinute: resetMinute, withDefaultSetup: withDefaultSetup)
        : sameName.first['id'] as String;
    _write((c) {
      final now = clockNow().toIso8601String();
      db.execute(
          'INSERT INTO game_links(id,game_id,platform,kind,link_key,label,dictionary_id,icon_ref,linked_at) VALUES(?,?,?,?,?,?,?,?,?)',
          [_uuidLike('l'), gid, platform, kind, key, label, dictionaryId, iconRef, now]);
      if (dictionaryId != null) {
        _addFieldOp(c, 'game', gid, 'dictionary_id', dictionaryId);
      }
      if (iconRef != null && iconRef.isNotEmpty && currentFieldValue('game', gid, 'icon_ref') == null) {
        db.execute('UPDATE games SET icon_ref=? WHERE id=?', [iconRef, gid]);
        _addFieldOp(c, 'game', gid, 'icon_ref', iconRef);
      }
    });
    return (gameId: gid, created: created);
  }

  /// 给现有游戏手动绑定另一个本机程序/包（例如同一游戏既有启动器又有 exe）。
  /// 已属于别的游戏的 key 不允许抢占（返回 false）；已属于本游戏的幂等返回 true。
  bool attachLink({
    required String gameId,
    required String platform,
    required String kind,
    required String key,
    required String label,
    String? dictionaryId,
  }) {
    final existing = linkFor(platform, key);
    if (existing != null) return existing.gameId == gameId;
    final alive = db.select('SELECT 1 FROM games WHERE id=? AND deleted_at IS NULL', [gameId]);
    if (alive.isEmpty) throw StateError('找不到游戏');
    db.execute(
        'INSERT INTO game_links(id,game_id,platform,kind,link_key,label,dictionary_id,linked_at) VALUES(?,?,?,?,?,?,?,?)',
        [_uuidLike('l'), gameId, platform, kind, key, label, dictionaryId, clockNow().toIso8601String()]);
    return true;
  }

  int launchCountForGame(String gameId) =>
      db.select('SELECT COUNT(*) AS n FROM launch_facts WHERE game_id=?', [gameId]).single['n']! as int;

  String? gameIconRef(String gameId) => currentFieldValue('game', gameId, 'icon_ref');

  /// 游戏还没有图标时补一个（例如截图标里的图标）；已有图标不覆盖。返回是否写入。
  bool setGameIconIfEmpty(String gameId, String iconRef) {
    if (iconRef.isEmpty) return false;
    if (currentFieldValue('game', gameId, 'icon_ref') != null) return false;
    return _write((c) {
      db.execute('UPDATE games SET icon_ref=? WHERE id=?', [iconRef, gameId]);
      _addFieldOp(c, 'game', gameId, 'icon_ref', iconRef);
      return true;
    });
  }

  /// 设置（或清空）游戏图标引用；空字符串表示回到默认图标。走 field_set_ops，后续同步可带走。
  void setGameIcon(String gameId, String iconRef) => _setField('game', gameId, 'icon_ref', iconRef.trim());

  /// 某款游戏在今天这个窗口里是否有过启动（给列表/卡片用的便捷查询）。
  bool gameLaunchedInWindow(String gameId, DateTime serviceDay, int resetMinute) =>
      hasLaunchInWindow(gameId, serviceDay, resetMinute);

  /// 账号的创建时刻。日历判断「那天是否已经有这个账号」用。
  DateTime? accountCreatedAt(String accountId) {
    final rows = db.select('SELECT created_at FROM accounts WHERE id = ?', [accountId]);
    if (rows.isEmpty) return null;
    final raw = rows.first['created_at'];
    return raw is String ? DateTime.tryParse(raw) : null;
  }

  /// 在某账号对应的那一个每日窗口内，游戏是否有启动事实。
  /// 只代表游戏启动过，不代表某个账号玩过，更不代表领过奖励。
  bool hasLaunchInWindow(String gameId, DateTime serviceDay, int resetMinute) {
    final w = serviceWindow(serviceDay, resetMinute);
    final start = w.start.toUtc().toIso8601String();
    final end = w.end.toUtc().toIso8601String();
    final hit = db.select('SELECT 1 FROM launch_facts WHERE game_id=? AND started_at >= ? AND started_at < ? LIMIT 1', [gameId, start, end]);
    return hit.isNotEmpty;
  }

  // ---------- 读取界面用的完整层级 ----------

  List<GameRow> games() {
    final rows = db.select('SELECT * FROM games WHERE deleted_at IS NULL ORDER BY created_at, name');
    return rows.map((r) => GameRow(
      id: r['id'] as String,
      name: _currentName('game', r['id'] as String, r['name'] as String),
      resetMinute: _parseGameReset(r['id'] as String, r['reset_minute'] as int?),
      servers: _serversFor(r['id'] as String),
    )).toList();
  }

  List<ServerRow> _serversFor(String gameId) {
    final rows = db.select('SELECT * FROM servers WHERE game_id=? AND deleted_at IS NULL ORDER BY sort_order, created_at, name', [gameId]);
    return rows.map((r) => ServerRow(
      id: r['id'] as String,
      gameId: gameId,
      name: _currentName('server', r['id'] as String, r['name'] as String),
      accounts: _accountsFor(r['id'] as String),
    )).toList();
  }

  List<AccountRow> _accountsFor(String serverId) {
    final rows = db.select('SELECT * FROM accounts WHERE server_id=? AND deleted_at IS NULL ORDER BY sort_order, created_at, name', [serverId]);
    return rows.map((r) => AccountRow(
      id: r['id'] as String,
      serverId: serverId,
      name: _currentName('account', r['id'] as String, r['name'] as String),
    )).toList();
  }

  String _currentName(String kind, String id, String fallback) {
    final v = currentFieldValue(kind, id, 'name');
    if (v != null && v.trim().isNotEmpty) return v;
    return fallback;
  }

  /// 每款游戏都有自己的刷新时间：先看它自己的字段操作，再看列/兜底。
  /// 区服不再参与时间计算。
  int _parseGameReset(String id, int? fallback) {
    final parsed = int.tryParse(currentFieldValue('game', id, 'reset_minute') ?? '');
    if (parsed != null && parsed >= 0 && parsed <= 1439) return parsed;
    final own = fallback;
    if (own != null && own >= 0 && own <= 1439) return own;
    return defaultResetMinute;
  }

  // ---------- 设置 ----------

  String _setting(String key) {
    final r = db.select('SELECT value FROM settings WHERE key=?', [key]);
    return r.isEmpty ? '' : r.first['value'] as String;
  }

  /// 读一个设备级设置（不存在时返回空串）。
  String setting(String key) => _setting(key);

  /// 记录一次已发生的设备级变更到设置表；不参与确认日志。
  void setSetting(String key, String value) => db.execute('INSERT INTO settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value', [key, value]);

  /// Android/Windows 采集器用的稳定设备 ID。
  String get device => storedDeviceId;

  static String _uuidLike(String prefix) {
    // 仅用于客户端生成的稳定 ID；与同步时钟无关。
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final rand = _rng.nextInt(1 << 32).toRadixString(36).padLeft(6, '0');
    return '$prefix-$now-${_seq++}-$rand';
  }

  static int _seq = 0;
  static final Random _rng = Random.secure();

  /// 安全测试用：把整库导出成因为 JSON 结构（方便持久性断言）。
  String exportDebugJson() => jsonEncode({
        'device': storedDeviceId,
        'lamport': _lamport(),
        'games': db.select('SELECT * FROM games').map((r) => Map<String, Object?>.from(r)).toList(),
        'accounts': db.select('SELECT * FROM accounts').map((r) => Map<String, Object?>.from(r)).toList(),
        'confirm_ops': db.select('SELECT * FROM confirm_ops').map((r) => Map<String, Object?>.from(r)).toList(),
        'makeup_ops': db.select('SELECT * FROM makeup_ops').map((r) => Map<String, Object?>.from(r)).toList(),
      });
}

class GameRow {
  final String id;
  final String name;
  /// 这款游戏自己的每日刷新时间（分钟偏移）；每款游戏必有且独立。
  final int resetMinute;
  final List<ServerRow> servers;
  GameRow({required this.id, required this.name, required this.resetMinute, required this.servers});
}

class ServerRow {
  final String id;
  final String gameId;
  final String name;
  final List<AccountRow> accounts;
  ServerRow({required this.id, required this.gameId, required this.name, required this.accounts});
}

class AccountRow {
  final String id;
  final String serverId;
  final String name;
  AccountRow({required this.id, required this.serverId, required this.name});
}

/// 本机识别绑定（M2）：哪个本机程序/包被用户纳入到了哪款游戏下。
class GameLinkRow {
  final String id;
  final String gameId;
  final String platform;
  final String kind;
  final String key;
  final String label;
  final String? dictionaryId;
  final String? iconRef;
  final String linkedAt;
  const GameLinkRow({
    required this.id,
    required this.gameId,
    required this.platform,
    required this.kind,
    required this.key,
    required this.label,
    this.dictionaryId,
    this.iconRef,
    required this.linkedAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'game_id': gameId,
        'platform': platform,
        'kind': kind,
        'link_key': key,
        'label': label,
        'dictionary_id': dictionaryId,
        'icon_ref': iconRef,
        'linked_at': linkedAt,
      };
}
