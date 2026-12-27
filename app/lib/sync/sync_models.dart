/// M3 多设备同步：协议常量与纯数据模型（不依赖 Flutter，便于测试）。
///
/// 设计底线（见 docs/decisions-daily-gacha.md）：
/// - 离线优先，每台设备都有完整副本；不做云端账号，不同步设置/本机绑定。
/// - 同一个字段、同一天的确认/补记，按 (clock, deviceId, opId) 最大的操作胜出。
/// - 启动记录只做并集；删除墓碑优先，已删除的实体不会因为另一台设备的修改而复活。
library;

/// 协议版本：两台设备的版本必须一致，否则拒绝交换（避免各写各的）。
const int syncProtocolVersion = 1;

/// 默认的同步 HTTP 端口（TCP，仅局域网/热点）。被占用时依次尝试后 9 个，仍不行就用系统分配端口。
const int defaultSyncPort = 47821;
const int syncPortAttempts = 10;

/// 局域网发现用 UDP 广播的端口（固定，便于互相听见）。
const int syncDiscoveryPort = 47820;
const String syncDiscoveryMagic = 'daily_gacha_sync';

/// 已开启同步时，多久自动和已配对设备同步一轮。
const int syncPollSeconds = 20;

/// 最近这段时间内有过一次真实同步往来的已配对设备，界面上算作「已连接」。
/// 自动同步约每 20 秒一轮，所以对方关掉应用后，最迟约一分钟内会回到「暂无设备连接」。
const Duration syncActiveWindow = Duration(seconds: 45);

/// 一张参与同步的表：列白名单 + 主键。顺序即导入顺序（被引用的实体在前）。
class SyncTableSpec {
  final String name;
  final String primaryKey;
  final List<String> columns;
  const SyncTableSpec(this.name, this.primaryKey, this.columns);

  String get columnList => columns.join(', ');
  String get placeholders => List.filled(columns.length, '?').join(', ');
}

const List<SyncTableSpec> syncTableSpecs = [
  SyncTableSpec('games', 'id', ['id', 'name', 'reset_minute', 'icon_ref', 'created_at', 'deleted_at']),
  SyncTableSpec('servers', 'id', ['id', 'game_id', 'name', 'reset_minute', 'sort_order', 'created_at', 'deleted_at']),
  SyncTableSpec('accounts', 'id', ['id', 'server_id', 'name', 'sort_order', 'created_at', 'deleted_at']),
  SyncTableSpec('confirm_ops', 'op_id', ['op_id', 'account_id', 'service_day', 'completed', 'clock', 'device_id', 'recorded_at']),
  SyncTableSpec('makeup_ops', 'op_id', ['op_id', 'account_id', 'target_day', 'makeup', 'clock', 'device_id', 'recorded_at']),
  SyncTableSpec('field_set_ops', 'op_id', ['op_id', 'entity_kind', 'entity_id', 'field', 'value', 'clock', 'device_id', 'applied']),
  SyncTableSpec('delete_ops', 'op_id', ['op_id', 'entity_kind', 'entity_id', 'clock', 'device_id']),
  SyncTableSpec('launch_facts', 'event_id', ['event_id', 'game_id', 'source_device_id', 'started_at', 'collected_at', 'source']),
];

final Map<String, SyncTableSpec> syncTableByName = {for (final s in syncTableSpecs) s.name: s};

/// 一台设备在协议里的自我介绍。
class SyncDeviceInfo {
  final String deviceId;
  final String name;
  final String platform;
  const SyncDeviceInfo({required this.deviceId, required this.name, required this.platform});

  Map<String, Object?> toJson() => {'deviceId': deviceId, 'name': name, 'platform': platform};

  static SyncDeviceInfo? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['deviceId'];
    final name = raw['name'];
    final platform = raw['platform'];
    if (id is! String) return null;
    final cleanId = id.trim();
    if (cleanId.isEmpty || cleanId.length > 128) return null;
    String cleanName = name is String ? name.trim() : '';
    if (cleanName.isEmpty) cleanName = '未命名设备';
    if (cleanName.length > 60) cleanName = cleanName.substring(0, 60);
    String cleanPlatform = platform is String ? platform.trim() : '';
    if (cleanPlatform.isEmpty) cleanPlatform = 'unknown';
    if (cleanPlatform.length > 24) cleanPlatform = cleanPlatform.substring(0, 24);
    return SyncDeviceInfo(deviceId: cleanId, name: cleanName, platform: cleanPlatform);
  }
}

/// 已配对设备（存在本机 sync_peers 里；地址与共享密钥不参与同步）。
class SyncPeerRow {
  final String deviceId;
  final String name;
  final String platform;
  final String address;
  final String token;
  final String pairedAt;
  final String? lastSyncedAt;
  final String? lastResult;

  const SyncPeerRow({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.address,
    required this.token,
    required this.pairedAt,
    this.lastSyncedAt,
    this.lastResult,
  });
}

/// 一次性配对邀请（6 位数字，5 分钟有效，只能用一次）。
class PairingInvite {
  final String code;
  final DateTime expiresAt;
  final List<String> addresses;
  final int port;
  const PairingInvite({required this.code, required this.expiresAt, required this.addresses, required this.port});
}

/// 局域网里听到的设备。
class NearbyDevice {
  final String deviceId;
  final String name;
  final String platform;
  final String address;
  final bool paired;
  const NearbyDevice({required this.deviceId, required this.name, required this.platform, required this.address, required this.paired});
}

/// 一轮与某台设备的同步结果。
class SyncRoundResult {
  final String peerDeviceId;
  final String peerName;
  final bool ok;
  final int sent;
  final int received;
  final int iconsSent;
  final int iconsReceived;
  final String message;

  const SyncRoundResult({
    required this.peerDeviceId,
    required this.peerName,
    required this.ok,
    required this.sent,
    required this.received,
    required this.iconsSent,
    required this.iconsReceived,
    required this.message,
  });
}

/// 同步过程中可以直接展示给用户的中文错误。
class SyncException implements Exception {
  final String message;
  const SyncException(this.message);
  @override
  String toString() => message;
}

/// 平台标识转成界面文案。
String syncPlatformLabel(String platform) {
  switch (platform) {
    case 'windows':
      return 'Windows';
    case 'android':
      return 'Android';
    case 'ios':
      return 'iOS';
    default:
      return platform;
  }
}

/// 把 `host:port` / `[v6]:port` 解析出来；无效返回 null。
/// 容忍用户粘贴 `http://host:port/`。
({String host, int port})? parseSyncAddress(String raw) {
  var s = raw.trim();
  if (s.startsWith('http://')) s = s.substring(7);
  if (s.startsWith('https://')) s = s.substring(8);
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.isEmpty) return null;
  String host;
  String portPart;
  if (s.startsWith('[')) {
    final end = s.indexOf(']');
    if (end <= 1 || end + 1 >= s.length || s[end + 1] != ':') return null;
    host = s.substring(1, end);
    portPart = s.substring(end + 2);
  } else {
    final i = s.lastIndexOf(':');
    if (i <= 0) return null;
    host = s.substring(0, i).trim();
    portPart = s.substring(i + 1).trim();
    if (host.contains(':')) return null;
  }
  final port = int.tryParse(portPart);
  if (port == null || port < 1 || port > 65535) return null;
  if (host.isEmpty || host.contains(' ') || host.contains('/')) return null;
  return (host: host, port: port);
}

String formatSyncAddress(String host, int port) {
  final h = host.replaceAll('[', '').replaceAll(']', '');
  return h.contains(':') ? '[$h]:$port' : '$h:$port';
}
