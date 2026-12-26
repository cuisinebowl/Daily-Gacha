/// 离线优先的同步合并原语：只依赖输入，不读时钟。
///
/// 规则定稿（用户已确认技术选型后细化为第一版实现契约）：
/// 1) 手动确认、撤回、补记、实体修改：Lamport 时钟 + 设备 ID 的字典序最大者生效。
///    Lamport 每次本地写入 = max(见过的时钟) + 1，所以「见过后改」必然更新。
///    离线并发时时钟大者胜；时钟也相同则 deviceId 大者胜，保证两端一致。
/// 2) 启动记录只并集：同 eventId 只算一次；不删除、不改写。
/// 3) 删除是墓碑：处于墓碑后，非删除修改不能把实体复活。
/// 4) 补记使用独立的钥匙 (accountId, targetDay)，与 ConfirmOp 不共享记录。
/// 5) 事件/操作的时钟是操作自己的；接收方更新本机 Lamport 时钟。
library;

/// 一次写入的比较键。先比 clock，再比 deviceId。
int compareOpVectors({
  required int clockA,
  required String deviceA,
  required int clockB,
  required String deviceB,
}) {
  final c = clockA.compareTo(clockB);
  if (c != 0) return c;
  return deviceA.compareTo(deviceB);
}

class LamportClock {
  int _seen = 0;
  int get value => _seen;

  /// 本机写入：返回新的、大于所有已知值的时钟。
  int tick() => ++_seen;

  /// 收到远端时钟后：本机后续写入一定比它大。
  void observe(int remote) {
    if (remote > _seen) _seen = remote;
  }
}

/// 确认（完成/撤回）操作。`completed == false` 表示撤回误勾。
class ConfirmOp {
  final String opId;
  final String accountId;
  final String serviceDay; // YYYY-MM-DD
  final bool completed;
  final int clock;
  final String deviceId;
  final DateTime recordedAt;
  const ConfirmOp({
    required this.opId,
    required this.accountId,
    required this.serviceDay,
    required this.completed,
    required this.clock,
    required this.deviceId,
    required this.recordedAt,
  });
  Map<String, Object?> toMap() => {
        'op_id': opId,
        'account_id': accountId,
        'service_day': serviceDay,
        'completed': completed ? 1 : 0,
        'clock': clock,
        'device_id': deviceId,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };
}

/// 补记操作。`makeup == true` 表示给已结束的窗口补记「奖励已领完」。
/// 它与 ConfirmOp 是分开的事实，UI 必须同时显示原状态和补记。
class MakeupOp {
  final String opId;
  final String accountId;
  final String targetDay;
  final bool makeup;
  final int clock;
  final String deviceId;
  final DateTime recordedAt;
  const MakeupOp({
    required this.opId,
    required this.accountId,
    required this.targetDay,
    required this.makeup,
    required this.clock,
    required this.deviceId,
    required this.recordedAt,
  });
  Map<String, Object?> toMap() => {
        'op_id': opId,
        'account_id': accountId,
        'target_day': targetDay,
        'makeup': makeup ? 1 : 0,
        'clock': clock,
        'device_id': deviceId,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };
}

/// 游戏级启动记录；只追加。source 保留来源（platform / launcher / manual）。
class LaunchFact {
  final String eventId;
  final String gameId;
  final String sourceDeviceId;
  final DateTime startedAt;
  final DateTime collectedAt;
  final String source;
  const LaunchFact({
    required this.eventId,
    required this.gameId,
    required this.sourceDeviceId,
    required this.startedAt,
    required this.collectedAt,
    required this.source,
  });
  Map<String, Object?> toMap() => {
        'event_id': eventId,
        'game_id': gameId,
        'source_device_id': sourceDeviceId,
        'started_at': startedAt.toUtc().toIso8601String(),
        'collected_at': collectedAt.toUtc().toIso8601String(),
        'source': source,
      };
}

/// 带时钟的按实体字段值（用于游戏/区服/账号的属性）。空值不是合法操作。
class FieldSetOp {
  final String opId;
  final String entityKind; // game / server / account
  final String entityId;
  final String field;
  final String value;
  final int clock;
  final String deviceId;
  const FieldSetOp({
    required this.opId,
    required this.entityKind,
    required this.entityId,
    required this.field,
    required this.value,
    required this.clock,
    required this.deviceId,
  });
  Map<String, Object?> toMap() => {
        'op_id': opId,
        'entity_kind': entityKind,
        'entity_id': entityId,
        'field': field,
        'value': value,
        'clock': clock,
        'device_id': deviceId,
      };
}

/// 删除墓碑：实体创建者写入。删除后任何字段修改都不会复活。
class DeleteOp {
  final String opId;
  final String entityKind;
  final String entityId;
  final int clock;
  final String deviceId;
  const DeleteOp({
    required this.opId,
    required this.entityKind,
    required this.entityId,
    required this.clock,
    required this.deviceId,
  });
  Map<String, Object?> toMap() => {
        'op_id': opId,
        'entity_kind': entityKind,
        'entity_id': entityId,
        'clock': clock,
        'device_id': deviceId,
      };
}

/// 合并用的通用版本向量。
class VersionVector {
  final int clock;
  final String deviceId;
  final String opId;
  const VersionVector(this.clock, this.deviceId, this.opId);

  static VersionVector fromMap(Map<String, Object?> m) =>
      VersionVector(m['clock'] as int, m['device_id'] as String, m['op_id'] as String);

  int compareTo(VersionVector other) => compareOpVectors(
        clockA: clock,
        deviceA: deviceId,
        clockB: other.clock,
        deviceB: other.deviceId,
      );
}

/// 从一组版本向量里选出唯一赢家。空集合返回 null。
T? pickWinner<T>(
  Iterable<T> candidates,
  VersionVector Function(T) version,
  String Function(T) id,
) {
  T? best;
  VersionVector? bestVersion;
  for (final c in candidates) {
    final v = version(c);
    if (best == null || v.compareTo(bestVersion!) > 0 ||
        (v.compareTo(bestVersion) == 0 && id(c).compareTo(id(best)) > 0)) {
      best = c;
      bestVersion = v;
    }
  }
  return best;
}

/// 按日期分类工具：与日历模块解耦，方便纯合并测试。
String dateKeyOf(DateTime instant) =>
    '${instant.year.toString().padLeft(4, '0')}-'
    '${instant.month.toString().padLeft(2, '0')}-'
    '${instant.day.toString().padLeft(2, '0')}';
