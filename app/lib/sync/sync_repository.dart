/// M3：同步数据的读写边界。只碰「参与同步的表」与已配对设备表；
/// 不改变现有业务写入路径（那些仍然是 local_store 的只追加操作日志）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../data/local_store.dart';
import 'sync_models.dart';

/// 一次导入的结果（只统计真正新增的行）。
class SyncApplyResult {
  final Map<String, int> inserted;
  final int received;
  final int skipped;
  const SyncApplyResult({required this.inserted, required this.received, required this.skipped});

  int get totalInserted => inserted.values.fold<int>(0, (a, b) => a + b);
}

class SyncRepository {
  final LocalStore store;
  SyncRepository(this.store);

  Database get _db => store.db;

  /// 本机每张同步表已有的主键集合，给对端算「缺哪些」。
  Map<String, List<String>> inventory() {
    final out = <String, List<String>>{};
    for (final spec in syncTableSpecs) {
      out[spec.name] = _db
          .select('SELECT ${spec.primaryKey} AS id FROM ${spec.name}')
          .map((r) => r['id'] as String)
          .toList(growable: false);
    }
    return out;
  }

  /// 按主键取整行（只取白名单里的列）。
  List<Map<String, Object?>> rowsFor(String table, Iterable<String> ids) {
    final spec = syncTableByName[table];
    if (spec == null) return const [];
    final list = ids.toSet().toList(growable: false);
    if (list.isEmpty) return const [];
    final out = <Map<String, Object?>>[];
    for (var i = 0; i < list.length; i += 400) {
      final chunk = list.sublist(i, i + 400 > list.length ? list.length : i + 400);
      final ph = List.filled(chunk.length, '?').join(',');
      final rows = _db.select('SELECT ${spec.columnList} FROM $table WHERE ${spec.primaryKey} IN ($ph)', chunk);
      for (final r in rows) {
        out.add({for (final c in spec.columns) c: r[c]});
      }
    }
    return out;
  }

  /// {表: [id...]} → {表: [行...]}（没有的 id 会被忽略）。
  Map<String, List<Map<String, Object?>>> rowsForTables(Map<String, List<String>> idsByTable) {
    final out = <String, List<Map<String, Object?>>>{};
    for (final spec in syncTableSpecs) {
      final ids = idsByTable[spec.name];
      if (ids == null || ids.isEmpty) continue;
      final rows = rowsFor(spec.name, ids);
      if (rows.isNotEmpty) out[spec.name] = rows;
    }
    return out;
  }

  /// 把远端行导入本机。整个过程在一个事务里；已存在的行一律忽略（只追加）。
  ///
  /// 导入后重算实体表的读模型列（与 local_store 写入时保持一致），
  /// 并把 Lamport 时钟推进到见过的最大 clock，保证本机下一次操作一定更大。
  SyncApplyResult applyRows(Map<String, List<Map<String, Object?>>> rows) {
    final incoming = <String, List<Map<String, Object?>>>{};
    var received = 0;
    var skipped = 0;
    var maxClock = 0;
    for (final spec in syncTableSpecs) {
      final raw = rows[spec.name] ?? const <Map<String, Object?>>[];
      final ok = <Map<String, Object?>>[];
      for (final r in raw) {
        final clean = _cleanRow(spec, r);
        if (clean == null) {
          skipped++;
          continue;
        }
        final c = clean['clock'];
        if (c is int && c > maxClock) maxClock = c;
        ok.add(clean);
        received++;
      }
      incoming[spec.name] = ok;
    }

    final now = (DateTime.now()).toUtc().toIso8601String();
    _db.execute('BEGIN IMMEDIATE');
    try {
      final inserted = <String, int>{};
      for (final spec in syncTableSpecs) {
        final list = incoming[spec.name]!;
        var count = 0;
        for (final r in list) {
          if (!_parentsExist(spec.name, r)) {
            skipped++;
            continue;
          }
          _db.execute(
            'INSERT OR IGNORE INTO ${spec.name} (${spec.columnList}) VALUES (${spec.placeholders})',
            [for (final c in spec.columns) r[c]],
          );
          if (_db.updatedRows > 0) count++;
        }
        if (count > 0) inserted[spec.name] = count;
      }
      _refreshEntities(now);
      if (maxClock > 0) store.observeClock(maxClock);
      _db.execute('COMMIT');
      return SyncApplyResult(inserted: inserted, received: received, skipped: skipped);
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  Map<String, Object?>? _cleanRow(SyncTableSpec spec, Map<String, Object?> raw) {
    final out = <String, Object?>{};
    for (final c in spec.columns) {
      if (!raw.containsKey(c)) return null;
      final v = raw[c];
      if (v is bool) {
        out[c] = v ? 1 : 0;
      } else if (v is int || v is String || v == null) {
        out[c] = v;
      } else {
        return null; // 不支持的类型（数组/对象/浮点）
      }
    }
    final pk = out[spec.primaryKey];
    if (pk is! String || pk.isEmpty) return null;
    if (spec.columns.contains('clock') && out['clock'] is! int) return null;
    if (spec.name == 'confirm_ops' && out['completed'] is! int) return null;
    if (spec.name == 'makeup_ops' && out['makeup'] is! int) return null;
    return out;
  }

  bool _parentsExist(String table, Map<String, Object?> r) {
    switch (table) {
      case 'servers':
        return _exists('games', 'id', r['game_id']);
      case 'accounts':
        return _exists('servers', 'id', r['server_id']);
      case 'confirm_ops':
      case 'makeup_ops':
        return _exists('accounts', 'id', r['account_id']);
      case 'launch_facts':
        return _exists('games', 'id', r['game_id']);
      default:
        return true;
    }
  }

  bool _exists(String table, String column, Object? id) {
    if (id is! String || id.isEmpty) return false;
    return _db.select('SELECT 1 FROM $table WHERE $column=? LIMIT 1', [id]).isNotEmpty;
  }

  /// 实体表的读模型列只是 field_set_ops / delete_ops 的投影：合并后按本机全部操作重算一次。
  void _refreshEntities(String now) {
    final gameIds = _db.select('SELECT id FROM games').map((r) => r['id'] as String).toList();
    for (final id in gameIds) {
      final name = store.currentFieldValue('game', id, 'name');
      if (name != null && name.trim().isNotEmpty) {
        _db.execute('UPDATE games SET name=? WHERE id=?', [name, id]);
      }
      final reset = int.tryParse(store.currentFieldValue('game', id, 'reset_minute') ?? '');
      if (reset != null && reset >= 0 && reset <= 1439) {
        _db.execute('UPDATE games SET reset_minute=? WHERE id=?', [reset, id]);
      }
      final icon = store.currentFieldValue('game', id, 'icon_ref');
      if (icon != null) _db.execute('UPDATE games SET icon_ref=? WHERE id=?', [icon, id]);
      _applyTombstone('game', id, now);
    }
    final serverIds = _db.select('SELECT id FROM servers').map((r) => r['id'] as String).toList();
    for (final id in serverIds) {
      final name = store.currentFieldValue('server', id, 'name');
      if (name != null && name.trim().isNotEmpty) {
        _db.execute('UPDATE servers SET name=? WHERE id=?', [name, id]);
      }
      final gid = store.currentFieldValue('server', id, 'game_id');
      if (gid != null && _exists('games', 'id', gid)) {
        _db.execute('UPDATE servers SET game_id=? WHERE id=?', [gid, id]);
      }
      _applyTombstone('server', id, now);
    }
    final accountIds = _db.select('SELECT id FROM accounts').map((r) => r['id'] as String).toList();
    for (final id in accountIds) {
      final name = store.currentFieldValue('account', id, 'name');
      if (name != null && name.trim().isNotEmpty) {
        _db.execute('UPDATE accounts SET name=? WHERE id=?', [name, id]);
      }
      final sid = store.currentFieldValue('account', id, 'server_id');
      if (sid != null && _exists('servers', 'id', sid)) {
        _db.execute('UPDATE accounts SET server_id=? WHERE id=?', [sid, id]);
      }
      _applyTombstone('account', id, now);
    }
  }

  /// 墓碑优先：只要存在删除操作，实体就是已删除，无论另一端之后怎么改字段。
  void _applyTombstone(String kind, String id, String now) {
    final del = _db.select('SELECT 1 FROM delete_ops WHERE entity_kind=? AND entity_id=? LIMIT 1', [kind, id]);
    if (del.isNotEmpty) {
      _db.execute('UPDATE ${kind}s SET deleted_at=COALESCE(deleted_at, ?) WHERE id=?', [now, id]);
    }
  }

  // ---------- 图标（icon_ref 已随字段日志同步，这里只搬二进制） ----------

  static final RegExp iconRefPattern = RegExp(r'^icons/games/[0-9a-f]{16}\.png$');
  static const int maxIconBytes = 3 * 1024 * 1024;

  /// 本机 games.icon_ref 指向了、但文件不在本机的图标引用（向对端要）。
  List<String> missingIconRefs(String? dataDir) {
    if (dataDir == null || dataDir.isEmpty) return const [];
    final refs = <String>{};
    final rows = _db.select("SELECT icon_ref FROM games WHERE deleted_at IS NULL AND icon_ref IS NOT NULL AND icon_ref != ''");
    for (final r in rows) {
      final ref = r['icon_ref'];
      if (ref is String && iconRefPattern.hasMatch(ref)) refs.add(ref);
    }
    return [
      for (final ref in refs)
        if (!File(p.join(dataDir, ref)).existsSync()) ref,
    ];
  }

  /// 读本机存在的图标文件，返回 {ref: base64}。
  Map<String, String> collectIcons(Iterable<String> refs, String? dataDir) {
    final out = <String, String>{};
    if (dataDir == null || dataDir.isEmpty) return out;
    for (final ref in refs.toSet()) {
      if (!iconRefPattern.hasMatch(ref)) continue;
      final f = File(p.join(dataDir, ref));
      if (!f.existsSync()) continue;
      final len = f.lengthSync();
      if (len <= 0 || len > maxIconBytes) continue;
      out[ref] = base64Encode(f.readAsBytesSync());
    }
    return out;
  }

  /// 写远端来的图标（只写本机没有的；ref 已校验为 icons/games/<16hex>.png，不会写到目录外）。
  int storeIcons(Map<String, String> icons, String? dataDir) {
    if (dataDir == null || dataDir.isEmpty) return 0;
    var count = 0;
    for (final e in icons.entries) {
      if (!iconRefPattern.hasMatch(e.key)) continue;
      final f = File(p.join(dataDir, e.key));
      if (f.existsSync()) continue; // 本机已有同引用文件：不覆盖
      List<int> bytes;
      try {
        bytes = base64Decode(e.value);
      } catch (_) {
        continue;
      }
      if (bytes.isEmpty || bytes.length > maxIconBytes) continue;
      if (bytes.length < 8 || bytes[0] != 0x89 || bytes[1] != 0x50 || bytes[2] != 0x4E || bytes[3] != 0x47) continue;
      f.parent.createSync(recursive: true);
      final tmp = File('${f.path}.sync-tmp');
      tmp.writeAsBytesSync(bytes, flush: true);
      tmp.renameSync(f.path);
      count++;
    }
    return count;
  }

  /// 某批即将发送的行里提到的图标引用（games.icon_ref 与字段操作里的 icon_ref 值）。
  Set<String> iconRefsInRows(Map<String, List<Map<String, Object?>>> rows) {
    final refs = <String>{};
    for (final list in rows.values) {
      for (final r in list) {
        final a = r['icon_ref'];
        if (a is String && iconRefPattern.hasMatch(a)) refs.add(a);
        final b = r['value'];
        if (b is String && iconRefPattern.hasMatch(b)) refs.add(b);
      }
    }
    return refs;
  }
}

// ---------- sync_peers 表（本机私有，不同步） ----------

SyncPeerRow _peerFromRow(Row r) => SyncPeerRow(
      deviceId: r['device_id'] as String,
      name: r['name'] as String,
      platform: r['platform'] as String,
      address: r['address'] as String,
      token: r['token'] as String,
      pairedAt: r['paired_at'] as String,
      lastSyncedAt: r['last_synced_at'] as String?,
      lastResult: r['last_result'] as String?,
    );

List<SyncPeerRow> listSyncPeers(LocalStore store) =>
    store.db.select('SELECT * FROM sync_peers ORDER BY paired_at, device_id').map(_peerFromRow).toList();

SyncPeerRow? findSyncPeer(LocalStore store, String deviceId) {
  final rows = store.db.select('SELECT * FROM sync_peers WHERE device_id=?', [deviceId]);
  return rows.isEmpty ? null : _peerFromRow(rows.first);
}

/// 新配对或重新配对：覆盖名称、地址、密钥与配对时间；保留不了历史结果（重新配对后清零）。
void upsertSyncPeer(LocalStore store, SyncPeerRow peer) {
  store.db.execute(
    'INSERT INTO sync_peers(device_id,name,platform,address,token,paired_at,last_synced_at,last_result) VALUES(?,?,?,?,?,?,?,?) '
    'ON CONFLICT(device_id) DO UPDATE SET name=excluded.name, platform=excluded.platform, address=excluded.address, '
    'token=excluded.token, paired_at=excluded.paired_at, last_synced_at=excluded.last_synced_at, last_result=excluded.last_result',
    [peer.deviceId, peer.name, peer.platform, peer.address, peer.token, peer.pairedAt, peer.lastSyncedAt, peer.lastResult],
  );
}

void updateSyncPeerAddress(LocalStore store, String deviceId, String address) {
  store.db.execute('UPDATE sync_peers SET address=? WHERE device_id=?', [address, deviceId]);
}

void recordSyncPeerResult(LocalStore store, String deviceId, {required bool ok, required String message, required DateTime at}) {
  if (ok) {
    store.db.execute(
      'UPDATE sync_peers SET last_synced_at=?, last_result=? WHERE device_id=?',
      [at.toUtc().toIso8601String(), message, deviceId],
    );
  } else {
    store.db.execute('UPDATE sync_peers SET last_result=? WHERE device_id=?', [message, deviceId]);
  }
}

void removeSyncPeer(LocalStore store, String deviceId) {
  store.db.execute('DELETE FROM sync_peers WHERE device_id=?', [deviceId]);
}
