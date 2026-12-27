/// M3：局域网同步引擎。每台开启同步的设备既是 HTTP 服务端，也是客户端。
///
/// 协议 v1（JSON over HTTP，仅局域网/热点）：
/// - GET  /api/v1/info  设备自述（无认证，用于确认对方是谁）
/// - POST /api/v1/pair  用一次性 6 位配对码交换 deviceId + 共享密钥
/// - POST /api/v1/sync  认证后：交换「我有哪些主键」→ 返回 我缺的行 / 对方缺的主键 / 我缺的图标
/// - POST /api/v1/push  认证后：把对方缺的行 + 图标推过去
///
/// 只有配对时用到配对码；之后每次请求都带 `x-dg-device` + `x-dg-token` 共享密钥。
/// 不开放互联网、不做 NAT 穿透、不存云端。关闭应用或关闭同步开关即停止监听。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../data/local_store.dart';
import 'sync_models.dart';
import 'sync_repository.dart';

class _NearbyEntry {
  final String deviceId;
  final String name;
  final String platform;
  final String address;
  DateTime lastSeen;
  _NearbyEntry({required this.deviceId, required this.name, required this.platform, required this.address, required this.lastSeen});
}

class SyncEngine {
  final LocalStore store;
  final String? dataDir;
  final String Function() deviceName;
  final String? platformLabel;
  final void Function() onChanged;
  final bool enableDiscovery;
  final Duration pollInterval;

  HttpServer? _server;
  Timer? _poll;
  RawDatagramSocket? _udp;
  Timer? _beacon;
  bool _started = false;
  bool _stopped = false;
  bool _roundBusy = false;
  String? _startError;
  PairingInvite? _invite;
  int _inviteFailures = 0;
  final Map<String, _NearbyEntry> _nearby = {};
  /// deviceId → 最近一次有实际同步往来的本机时间（用于界面显示「已连接 N 台设备」）。
  final Map<String, DateTime> _peerActivity = {};
  final Random _random = Random.secure();

  SyncEngine({
    required this.store,
    this.dataDir,
    required this.deviceName,
    this.platformLabel,
    required this.onChanged,
    this.enableDiscovery = true,
    this.pollInterval = const Duration(seconds: syncPollSeconds),
  });

  String get platform {
    if (platformLabel != null && platformLabel!.isNotEmpty) return platformLabel!;
    if (Platform.isWindows) return 'windows';
    if (Platform.isAndroid) return 'android';
    return Platform.operatingSystem;
  }

  bool get running => _server != null;
  int? get port => _server?.port;
  String? get startError => _startError;
  PairingInvite? get invite => _invite;

  /// 最近 [syncActiveWindow] 内有过真实同步往来的已配对设备（只算已配对设备）。
  Set<String> get activePeerIds {
    final cutoff = DateTime.now().subtract(syncActiveWindow);
    _peerActivity.removeWhere((_, at) => at.isBefore(cutoff));
    return _peerActivity.keys.toSet();
  }

  /// 记一次「对方刚刚和我们同步过」；从无到有时通知界面刷新。
  void _markPeerActive(String deviceId) {
    final now = DateTime.now();
    final cutoff = now.subtract(syncActiveWindow);
    _peerActivity.removeWhere((_, at) => at.isBefore(cutoff));
    final wasActive = _peerActivity.containsKey(deviceId);
    _peerActivity[deviceId] = now;
    if (!wasActive) onChanged();
  }

  SyncDeviceInfo get deviceInfo => SyncDeviceInfo(deviceId: store.deviceId, name: deviceName(), platform: platform);

  /// 开启监听（幂等）。端口被占用时依次尝试 defaultSyncPort..+9，再不行用系统临时端口。
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _stopped = false;
    _startError = null;
    HttpServer? server;
    Object? lastError;
    for (var i = 0; i < syncPortAttempts; i++) {
      try {
        server = await HttpServer.bind(InternetAddress.anyIPv4, defaultSyncPort + i);
        break;
      } catch (e) {
        lastError = e;
      }
    }
    if (server == null) {
      try {
        server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      } catch (e) {
        lastError = e;
      }
    }
    if (server == null) {
      _startError = '无法开启同步端口：$lastError';
      _started = false;
      onChanged();
      throw SyncException(_startError!);
    }
    _server = server;
    server.listen((req) {
      unawaited(_handle(req));
    }, onError: (Object _) {});
    _poll = Timer.periodic(pollInterval, (_) {
      unawaited(_autoSync());
    });
    if (enableDiscovery) unawaited(_startDiscovery());
    onChanged();
  }

  Future<void> stop() async {
    _stopped = true;
    _started = false;
    _poll?.cancel();
    _poll = null;
    _beacon?.cancel();
    _beacon = null;
    _nearby.clear();
    _peerActivity.clear();
    _invite = null;
    _inviteFailures = 0;
    final udp = _udp;
    _udp = null;
    try {
      udp?.close();
    } catch (_) {}
    final server = _server;
    _server = null;
    try {
      await server?.close(force: true);
    } catch (_) {}
  }

  Future<void> _autoSync() async {
    if (_stopped) return;
    await syncAll();
  }

  // ---------- 设备信息与地址 ----------

  /// 这台设备当前可被局域网访问的地址（ip:port）。拿不到网络接口时退回 127.0.0.1。
  Future<List<String>> localAddresses() async {
    final p = _server?.port;
    if (p == null) return const [];
    final out = <String>{};
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      for (final ni in interfaces) {
        for (final a in ni.addresses) {
          if (a.isLoopback || a.isLinkLocal) continue;
          out.add(formatSyncAddress(a.address, p));
        }
      }
    } catch (_) {}
    final list = out.toList();
    list.sort((a, b) => _addressRank(a).compareTo(_addressRank(b)));
    if (list.isEmpty) list.add(formatSyncAddress('127.0.0.1', p));
    return list;
  }

  int _addressRank(String address) {
    if (address.startsWith('192.168.')) return 0;
    if (address.startsWith('10.')) return 1;
    if (address.startsWith('172.')) return 2;
    if (address.startsWith('169.254.')) return 5;
    return 3;
  }

  // ---------- 配对 ----------

  /// 生成一次性配对码：6 位数字，5 分钟内有效；生成新的会作废旧码。
  Future<PairingInvite> createInvite() async {
    final server = _server;
    if (server == null) throw const SyncException('同步服务还没有开启');
    final code = (100000 + _random.nextInt(900000)).toString();
    _inviteFailures = 0;
    final expiresAt = DateTime.now().add(const Duration(minutes: 5));
    final addresses = await localAddresses();
    final invite = PairingInvite(code: code, expiresAt: expiresAt, addresses: addresses, port: server.port);
    _invite = invite;
    _sendBeacon();
    return invite;
  }

  /// 作为发起方：用对方生成的配对码把自己登记到对方那里，并保存对方为已配对设备。
  Future<SyncPeerRow> pairWithDevice({required String host, required int port, required String code}) async {
    final server = _server;
    if (server == null) throw const SyncException('同步服务还没有开启');
    final cleanHost = host.trim().replaceAll('[', '').replaceAll(']', '');
    if (cleanHost.isEmpty) throw const SyncException('请填写对方的地址');
    if (port < 1 || port > 65535) throw const SyncException('端口无效');
    final cleanCode = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) throw const SyncException('配对码是 6 位数字');
    final token = _randomSecret();
    final resp = await _postRaw(cleanHost, port, 'pair', {
      'protocol': syncProtocolVersion,
      'code': cleanCode,
      'device': deviceInfo.toJson(),
      'listenPort': server.port,
      'token': token,
    });
    final remote = SyncDeviceInfo.tryParse(resp['device']);
    if (remote == null) throw const SyncException('对方返回的配对信息不完整');
    if (remote.deviceId == store.deviceId) throw const SyncException('不能和自己配对');
    final peer = SyncPeerRow(
      deviceId: remote.deviceId,
      name: remote.name,
      platform: remote.platform,
      address: formatSyncAddress(cleanHost, port),
      token: token,
      pairedAt: DateTime.now().toUtc().toIso8601String(),
    );
    upsertSyncPeer(store, peer);
    onChanged();
    return peer;
  }

  // ---------- 局域网发现（UDP 广播，尽力而为；失败仍可手动填地址） ----------

  Future<void> _startDiscovery() async {
    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, syncDiscoveryPort, reuseAddress: true);
      if (_stopped) {
        socket.close();
        return;
      }
      socket.broadcastEnabled = true;
      _udp = socket;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        try {
          final d = socket.receive();
          if (d != null) _onBeacon(d);
        } catch (_) {}
      }, onError: (Object _) {});
      _sendBeacon();
      _beacon = Timer.periodic(const Duration(seconds: 3), (_) {
        _sendBeacon();
      });
    } catch (_) {
      // 发现只是便利：端口被占/系统限制广播时静默降级，手动填地址仍可用。
    }
  }

  void _sendBeacon() {
    final socket = _udp;
    final server = _server;
    if (socket == null || server == null || _stopped) return;
    final invite = _invite;
    final payload = utf8.encode(jsonEncode({
      'app': syncDiscoveryMagic,
      'v': 1,
      'deviceId': store.deviceId,
      'name': deviceName(),
      'platform': platform,
      'port': server.port,
      'pairing': invite != null && DateTime.now().isBefore(invite.expiresAt),
    }));
    try {
      socket.send(payload, InternetAddress('255.255.255.255'), syncDiscoveryPort);
    } catch (_) {}
  }

  void _onBeacon(Datagram d) {
    try {
      final decoded = jsonDecode(utf8.decode(d.data, allowMalformed: true));
      if (decoded is! Map) return;
      if (decoded['app'] != syncDiscoveryMagic) return;
      final id = decoded['deviceId'];
      final port = decoded['port'];
      if (id is! String || id.isEmpty || id == store.deviceId) return;
      if (port is! int || port < 1 || port > 65535) return;
      final rawName = decoded['name'];
      final rawPlatform = decoded['platform'];
      final name = rawName is String && rawName.trim().isNotEmpty ? rawName.trim() : '未命名设备';
      final plat = rawPlatform is String && rawPlatform.trim().isNotEmpty ? rawPlatform.trim() : 'unknown';
      final address = formatSyncAddress(d.address.address, port);
      _nearby[id] = _NearbyEntry(deviceId: id, name: name, platform: plat, address: address, lastSeen: DateTime.now());
      // 已配对设备换 IP 后自动跟随（如果它也在广播）。
      final peer = findSyncPeer(store, id);
      if (peer != null && peer.address != address) {
        updateSyncPeerAddress(store, id, address);
        onChanged();
      }
    } catch (_) {}
  }

  /// 发一次广播并等一会儿，返回听到的设备（含已配对的，paired 标出）。
  Future<List<NearbyDevice>> discoverNearby({Duration wait = const Duration(milliseconds: 2500)}) async {
    if (_udp == null) return const [];
    _sendBeacon();
    await Future<void>.delayed(wait);
    final cutoff = DateTime.now().subtract(const Duration(seconds: 15));
    _nearby.removeWhere((_, e) => e.lastSeen.isBefore(cutoff));
    final peers = {for (final p in listSyncPeers(store)) p.deviceId: p};
    final list = _nearby.values
        .map((e) => NearbyDevice(deviceId: e.deviceId, name: e.name, platform: e.platform, address: e.address, paired: peers.containsKey(e.deviceId)))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  // ---------- 同步 ----------

  List<SyncPeerRow> peers() => listSyncPeers(store);

  void removePeer(String deviceId) {
    removeSyncPeer(store, deviceId);
    _peerActivity.remove(deviceId);
    onChanged();
  }

  /// 与所有已配对设备各同步一轮（自动定时器与「立即同步全部」都用它）。
  Future<List<SyncRoundResult>> syncAll() async {
    if (_server == null || _stopped) return const [];
    if (_roundBusy) return const [];
    _roundBusy = true;
    final results = <SyncRoundResult>[];
    try {
      for (final peer in listSyncPeers(store)) {
        if (_stopped) break;
        results.add(await _syncWithPeer(peer));
      }
    } finally {
      _roundBusy = false;
    }
    return results;
  }

  /// 只与指定设备同步一轮。
  Future<SyncRoundResult> syncPeer(String deviceId) async {
    final peer = findSyncPeer(store, deviceId);
    if (peer == null) throw const SyncException('这台设备还没有配对');
    if (_server == null) throw const SyncException('同步服务还没有开启');
    if (_roundBusy) {
      return SyncRoundResult(
        peerDeviceId: deviceId,
        peerName: peer.name,
        ok: false,
        sent: 0,
        received: 0,
        iconsSent: 0,
        iconsReceived: 0,
        message: '正在同步，请稍后再试',
      );
    }
    _roundBusy = true;
    try {
      return await _syncWithPeer(peer);
    } finally {
      _roundBusy = false;
    }
  }

  Future<SyncRoundResult> _syncWithPeer(SyncPeerRow peer) async {
    final repo = SyncRepository(store);
    try {
      // 1) 告诉对方我有哪些主键、我缺哪些图标 → 对方回：它独有的行、它缺的主键、我缺的图标。
      //    第一轮拿到新行后，才知道对方引用了哪些本机没有的图标；这时最多再拉一轮把图标取回来，
      //    这样「配对后立刻同步一轮」就能连同图标一起到位。
      var received = 0;
      var iconsStored = 0;
      Map<String, List<String>> need = const {};
      for (var attempt = 0; attempt < 2; attempt++) {
        final result = await _post(peer, 'sync', {
          'protocol': syncProtocolVersion,
          'from': deviceInfo.toJson(),
          'have': repo.inventory(),
          'needIcons': repo.missingIconRefs(dataDir),
        });
        final sendRows = _parseRows(result['send']);
        final iconsIn = _parseIcons(result['icons']);
        final apply = repo.applyRows(sendRows);
        final stored = repo.storeIcons(iconsIn, dataDir);
        received += apply.totalInserted;
        iconsStored += stored;
        need = _parseNeed(result['need']);
        if (repo.missingIconRefs(dataDir).isEmpty) break;
        if (apply.totalInserted == 0 && stored == 0) break;
      }

      // 2) 把对方缺的行 + 对应图标推过去。
      var sent = 0;
      var iconsSent = 0;
      final rowsToSend = repo.rowsForTables(need);
      if (rowsToSend.isNotEmpty) {
        final iconsOut = repo.collectIcons(repo.iconRefsInRows(rowsToSend), dataDir);
        final pushResp = await _post(peer, 'push', {
          'protocol': syncProtocolVersion,
          'from': deviceInfo.toJson(),
          'rows': rowsToSend,
          'icons': iconsOut,
        });
        final inserted = pushResp['inserted'];
        sent = inserted is int ? inserted : rowsToSend.values.fold<int>(0, (a, l) => a + l.length);
        iconsSent = iconsOut.length;
      }

      final msg = received == 0 && sent == 0
          ? '已是最新'
          : '收 $received 行 · 发 $sent 行${iconsStored + iconsSent > 0 ? ' · 图标 ${iconsStored + iconsSent}' : ''}';
      recordSyncPeerResult(store, peer.deviceId, ok: true, message: msg, at: DateTime.now());
      _markPeerActive(peer.deviceId);
      onChanged();
      return SyncRoundResult(
        peerDeviceId: peer.deviceId,
        peerName: peer.name,
        ok: true,
        sent: sent,
        received: received,
        iconsSent: iconsSent,
        iconsReceived: iconsStored,
        message: msg,
      );
    } catch (e) {
      final msg = friendlySyncError(e);
      recordSyncPeerResult(store, peer.deviceId, ok: false, message: '失败：$msg', at: DateTime.now());
      onChanged();
      return SyncRoundResult(
        peerDeviceId: peer.deviceId,
        peerName: peer.name,
        ok: false,
        sent: 0,
        received: 0,
        iconsSent: 0,
        iconsReceived: 0,
        message: msg,
      );
    }
  }

  String _randomSecret() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  // ---------- 服务端 ----------

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      res.headers.contentType = ContentType.json;
      final path = req.uri.path;
      if (req.method == 'GET' && path == '/api/v1/info') {
        _respond(res, 200, {'protocol': syncProtocolVersion, 'ok': true, 'device': deviceInfo.toJson(), 'port': _server?.port});
        return;
      }
      if (req.method != 'POST') {
        _respond(res, 404, {'error': '接口不存在'});
        return;
      }
      final body = await _readBody(req);
      if (path == '/api/v1/pair') {
        final out = _handlePair(req, body);
        _respond(res, out.$1, out.$2);
        return;
      }
      if (path == '/api/v1/sync' || path == '/api/v1/push') {
        final peer = _authenticate(req);
        if (peer == null) {
          _respond(res, 401, {'error': '配对已失效或共享密钥不匹配，请在对方设备上重新配对'});
          return;
        }
        if (body['protocol'] != syncProtocolVersion) {
          _respond(res, 400, {'error': '同步协议版本不一致，请把两台设备升级到同一版本'});
          return;
        }
        final out = path == '/api/v1/sync' ? _handleSync(body) : _handlePush(body);
        _respond(res, 200, out);
        _markPeerActive(peer.deviceId);
        if (path == '/api/v1/push') onChanged();
        return;
      }
      _respond(res, 404, {'error': '接口不存在'});
    } catch (e) {
      try {
        _respond(res, 400, {'error': friendlySyncError(e)});
      } catch (_) {}
    } finally {
      try {
        await res.close();
      } catch (_) {}
    }
  }

  void _respond(HttpResponse res, int status, Map<String, Object?> body) {
    res.statusCode = status;
    res.write(jsonEncode(body));
  }

  Future<Map<String, dynamic>> _readBody(HttpRequest req) async {
    final chunks = <int>[];
    await for (final c in req) {
      chunks.addAll(c);
      if (chunks.length > 32 * 1024 * 1024) throw const SyncException('请求内容过大');
    }
    if (chunks.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(utf8.decode(chunks));
    if (decoded is! Map<String, dynamic>) throw const SyncException('请求格式不正确');
    return decoded;
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  SyncPeerRow? _authenticate(HttpRequest req) {
    final deviceId = req.headers.value('x-dg-device');
    final token = req.headers.value('x-dg-token');
    if (deviceId == null || token == null) return null;
    final peer = findSyncPeer(store, deviceId);
    if (peer == null) return null;
    return _constantTimeEquals(peer.token, token) ? peer : null;
  }

  (int, Map<String, Object?>) _handlePair(HttpRequest req, Map<String, dynamic> body) {
    if (body['protocol'] != syncProtocolVersion) {
      return (400, {'error': '同步协议版本不一致，请把两台设备升级到同一版本'});
    }
    final invite = _invite;
    final now = DateTime.now();
    if (invite == null || !now.isBefore(invite.expiresAt)) {
      _invite = null;
      return (400, {'error': '配对码不存在或已过期，请在对方设备上重新生成'});
    }
    final code = body['code'];
    if (code is! String || !_constantTimeEquals(invite.code, code.trim())) {
      _inviteFailures++;
      if (_inviteFailures >= 5) {
        _invite = null;
        _inviteFailures = 0;
        return (400, {'error': '配对码错误次数过多，已作废，请重新生成'});
      }
      return (400, {'error': '配对码不正确'});
    }
    final device = SyncDeviceInfo.tryParse(body['device']);
    final listenPort = body['listenPort'];
    final token = body['token'];
    if (device == null ||
        listenPort is! int ||
        listenPort < 1 ||
        listenPort > 65535 ||
        token is! String ||
        token.length < 32 ||
        token.length > 256) {
      return (400, {'error': '对方的配对信息不完整'});
    }
    if (device.deviceId == store.deviceId) return (400, {'error': '不能和自己配对'});
    final ip = req.connectionInfo?.remoteAddress.address;
    if (ip == null || ip.isEmpty) return (400, {'error': '无法识别对方地址'});
    final host = ip.startsWith('::ffff:') ? ip.substring(7) : ip;
    final peer = SyncPeerRow(
      deviceId: device.deviceId,
      name: device.name,
      platform: device.platform,
      address: formatSyncAddress(host, listenPort),
      token: token,
      pairedAt: now.toUtc().toIso8601String(),
    );
    upsertSyncPeer(store, peer);
    _invite = null;
    _inviteFailures = 0;
    onChanged();
    return (200, {'protocol': syncProtocolVersion, 'ok': true, 'device': deviceInfo.toJson()});
  }

  Map<String, Object?> _handleSync(Map<String, dynamic> body) {
    final repo = SyncRepository(store);
    final have = repo.inventory();
    final theirs = _parseNeed(body['have']);
    final send = <String, List<Map<String, Object?>>>{};
    final need = <String, List<String>>{};
    for (final spec in syncTableSpecs) {
      final mine = have[spec.name]!.toSet();
      final theirIds = (theirs[spec.name] ?? const <String>[]).toSet();
      final sendIds = mine.difference(theirIds);
      if (sendIds.isNotEmpty) {
        final rows = repo.rowsFor(spec.name, sendIds);
        if (rows.isNotEmpty) send[spec.name] = rows;
      }
      final needIds = theirIds.difference(mine);
      if (needIds.isNotEmpty) need[spec.name] = needIds.toList(growable: false);
    }
    final wantIcons = <String>[];
    final rawIcons = body['needIcons'];
    if (rawIcons is List) {
      for (final v in rawIcons) {
        if (v is String) wantIcons.add(v);
      }
    }
    final icons = repo.collectIcons(wantIcons, dataDir);
    return {
      'protocol': syncProtocolVersion,
      'ok': true,
      'from': deviceInfo.toJson(),
      'send': send,
      'need': need,
      'icons': icons,
    };
  }

  Map<String, Object?> _handlePush(Map<String, dynamic> body) {
    final repo = SyncRepository(store);
    final rows = _parseRows(body['rows']);
    final apply = repo.applyRows(rows);
    final icons = repo.storeIcons(_parseIcons(body['icons']), dataDir);
    return {
      'protocol': syncProtocolVersion,
      'ok': true,
      'from': deviceInfo.toJson(),
      'inserted': apply.totalInserted,
      'iconsStored': icons,
    };
  }

  // ---------- 客户端 ----------

  Future<Map<String, dynamic>> _post(SyncPeerRow peer, String action, Map<String, Object?> body) async {
    final addr = parseSyncAddress(peer.address);
    if (addr == null) throw const SyncException('设备地址无效，请解除配对后重新添加');
    return _postRaw(addr.host, addr.port, action, body, headers: {'x-dg-device': store.deviceId, 'x-dg-token': peer.token});
  }

  Future<Map<String, dynamic>> _postRaw(String host, int port, String action, Map<String, Object?> body, {Map<String, String>? headers}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final uri = Uri(scheme: 'http', host: host, port: port, path: '/api/v1/$action');
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 5));
      headers?.forEach((k, v) => req.headers.set(k, v));
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 10));
      final text = await utf8.decoder.bind(res).join().timeout(const Duration(seconds: 10));
      Map<String, dynamic>? json;
      try {
        final d = jsonDecode(text);
        if (d is Map<String, dynamic>) json = d;
      } catch (_) {}
      if (res.statusCode != 200) {
        final err = json?['error'];
        throw SyncException(_serverErrorText(res.statusCode, err is String ? err : null));
      }
      if (json == null) throw const SyncException('对方返回了无法识别的内容');
      if (json['protocol'] != syncProtocolVersion) {
        throw const SyncException('对方的同步协议版本不一致，请把两台设备升级到同一版本');
      }
      return json;
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException('连接超时：请确认两台设备在同一网络、对方已开启同步，并允许防火墙访问');
    } on SocketException catch (e) {
      throw SyncException('连接不上对方：${e.osError?.message ?? e.message}');
    } catch (e) {
      throw SyncException('同步请求失败：$e');
    } finally {
      client.close(force: true);
    }
  }

  String _serverErrorText(int status, String? error) {
    if (error != null && error.isNotEmpty) return error;
    switch (status) {
      case 401:
        return '配对已失效或共享密钥不匹配，请在对方设备上重新配对';
      case 404:
        return '对方不是这台应用的同步服务，请检查地址和端口';
      default:
        return '对方返回了错误（$status）';
    }
  }

  // ---------- JSON 解析（对端数据按不可信处理：类型不对就跳过） ----------

  Map<String, List<Map<String, Object?>>> _parseRows(Object? raw) {
    final out = <String, List<Map<String, Object?>>>{};
    if (raw is! Map) return out;
    for (final spec in syncTableSpecs) {
      final list = raw[spec.name];
      if (list is! List) continue;
      final rows = <Map<String, Object?>>[];
      for (final item in list) {
        if (item is Map) {
          rows.add({for (final e in item.entries) '${e.key}': e.value});
        }
      }
      if (rows.isNotEmpty) out[spec.name] = rows;
    }
    return out;
  }

  Map<String, List<String>> _parseNeed(Object? raw) {
    final out = <String, List<String>>{};
    if (raw is! Map) return out;
    for (final spec in syncTableSpecs) {
      final list = raw[spec.name];
      if (list is! List) continue;
      final ids = <String>[];
      for (final v in list) {
        if (v is String && v.isNotEmpty) ids.add(v);
      }
      if (ids.isNotEmpty) out[spec.name] = ids;
    }
    return out;
  }

  Map<String, String> _parseIcons(Object? raw) {
    final out = <String, String>{};
    if (raw is! Map) return out;
    for (final e in raw.entries) {
      final k = e.key;
      final v = e.value;
      if (k is String && v is String) out[k] = v;
    }
    return out;
  }
}

/// 把异常转成可以直接给用户看的一句话。
String friendlySyncError(Object e) {
  if (e is SyncException) return e.message;
  final s = e.toString();
  if (s.startsWith('Exception: ')) return s.substring(11);
  return s;
}
