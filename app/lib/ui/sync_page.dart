import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_models.dart';
import 'dialogs.dart';
import 'theme.dart';

/// 设备同步页（M3-1 起是主导航里的独立页面）：开关、本机地址、配对码、已配对设备、附近设备。
///
/// 所有状态都来自身份唯一的 [AppController]，这里只负责展示与触发。
class SyncPage extends StatefulWidget {
  final AppController controller;

  /// 为 true 时直接嵌在主界面的导航区里（不带自己的 Scaffold / AppBar）。
  final bool embedded;
  const SyncPage({super.key, required this.controller, this.embedded = false});

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  bool _busyToggle = false;
  bool _busyInvite = false;
  bool _busySyncAll = false;
  String? _message;
  bool _messageIsError = false;
  PairingInvite? _invite;
  String? _inviteError;
  List<String> _addresses = const [];
  final Map<String, bool> _syncingPeers = {};

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _refreshAddresses();
  }

  Future<void> _refreshAddresses() async {
    try {
      final list = await c.localSyncAddresses();
      if (mounted) setState(() => _addresses = list);
    } catch (_) {
      // 拿不到地址时界面会显示占位说明，不影响开关与配对。
    }
  }

  void _say(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  Future<void> _toggleSync(bool enabled) async {
    if (_busyToggle) return;
    setState(() => _busyToggle = true);
    await c.setSyncEnabled(enabled);
    if (!mounted) return;
    setState(() {
      _busyToggle = false;
      if (!enabled) {
        _invite = null;
        _inviteError = null;
        _addresses = const [];
      }
    });
    if (enabled) {
      final err = c.syncStartError;
      if (err != null) {
        _say(err, error: true);
        return;
      }
      await _refreshAddresses();
      if (mounted) _say('同步已开启：只与配对过的设备交换记录');
    } else {
      _say('同步已关闭：不再监听端口，也不再向附近广播');
    }
  }

  Future<void> _createInvite() async {
    if (_busyInvite) return;
    setState(() {
      _busyInvite = true;
      _inviteError = null;
    });
    try {
      final invite = await c.createPairingInvite();
      if (mounted) setState(() => _invite = invite);
      await _refreshAddresses();
    } catch (e) {
      if (mounted) setState(() => _inviteError = friendlySyncError(e));
    } finally {
      if (mounted) setState(() => _busyInvite = false);
    }
  }

  Future<void> _syncAll() async {
    if (_busySyncAll) return;
    setState(() => _busySyncAll = true);
    await c.syncAllNow();
    if (!mounted) return;
    setState(() => _busySyncAll = false);
    final peers = c.syncPeers;
    if (peers.isEmpty) {
      _say('还没有已配对设备：先把另一台设备配对进来');
      return;
    }
    final failed = peers.where((p) => (p.lastResult ?? '').startsWith('失败')).length;
    if (failed > 0) {
      _say('有 $failed 台设备没同步成功，原因见下方设备状态', error: true);
    } else {
      _say('已和 ${peers.length} 台已配对设备各同步一轮');
    }
  }

  Future<void> _syncPeer(SyncPeerRow peer) async {
    if (_syncingPeers[peer.deviceId] == true) return;
    setState(() => _syncingPeers[peer.deviceId] = true);
    try {
      final r = await c.syncPeerNow(peer.deviceId);
      if (r == null) {
        _say('同步服务没有在运行，先打开本页的同步开关', error: true);
      } else if (r.ok) {
        _say('和「${peer.name}」同步完成：${r.message}');
      } else {
        _say('和「${peer.name}」同步失败：${r.message}', error: true);
      }
    } catch (e) {
      _say('和「${peer.name}」同步失败：${friendlySyncError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _syncingPeers.remove(peer.deviceId));
    }
  }

  Future<void> _unpair(SyncPeerRow peer) async {
    final ok = await confirmDialog(
      context,
      title: '解除配对',
      message: '不再和「${peer.name}」同步吗？\n\n已合并到本机的记录会保留，对方设备上的记录不受影响。以后想再同步，需要在两台设备上重新配对。',
      confirmLabel: '解除配对',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    c.unpairDevice(peer.deviceId);
    _say('已解除和「${peer.name}」的配对');
  }

  Future<void> _editName() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _DeviceNameDialog(initial: c.deviceName),
    );
    if (name != null && mounted) {
      c.setDeviceName(name);
      _say('设备名称已改为「${c.deviceName}」');
    }
  }

  Future<void> _addPeer() async {
    if (!c.syncEnabled) await c.setSyncEnabled(true);
    if (!mounted) return;
    if (!c.syncRunning) {
      _say(c.syncStartError ?? '同步服务还没开启，请先打开上面的同步开关', error: true);
      return;
    }
    await _refreshAddresses();
    if (!mounted) return;
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddPeerDialog(controller: c),
    );
    if (added == true && mounted) _say('配对成功，并已完成第一轮同步');
  }

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: widget.embedded ? const EdgeInsets.fromLTRB(28, 28, 28, 44) : const EdgeInsets.fromLTRB(24, 18, 24, 44),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.embedded) ...[
                    const PageHeader(
                      icon: Icons.sync_rounded,
                      title: '设备同步',
                      subtitle: '同一 Wi-Fi / 热点下，和亲手配对过的设备双向合并；默认关闭，不经过云端。',
                    ),
                    const SizedBox(height: 24),
                  ],
                  _introCard(),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    _banner(_message!, error: _messageIsError),
                  ],
                  const SizedBox(height: 16),
                  _thisDeviceCard(),
                  const SizedBox(height: 16),
                  _inviteCard(),
                  const SizedBox(height: 16),
                  _peersCard(),
                  const SizedBox(height: 16),
                  _rulesCard(),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(
        title: const Text('设备同步', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: AppColors.bg,
        surfaceTintColor: AppColors.bg,
      ),
      body: SafeArea(child: content),
    );
  }

  Widget _introCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(14)),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline_rounded, size: 18, color: AppColors.green),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              '离线优先：每台设备都保存完整记录。只有你开启同步并用配对码亲手添加设备后，才会在同一个 Wi-Fi / 热点内直接和这些设备双向合并，不经过任何云端。',
              style: TextStyle(fontSize: 12.5, color: AppColors.green, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _banner(String text, {required bool error}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: error ? const Color(0xFFF7E3DF) : AppColors.greenSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              size: 18, color: error ? AppColors.red : AppColors.green),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: error ? AppColors.red : AppColors.green, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.green),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ],
    );
  }

  Widget _thisDeviceCard() {
    final enabled = c.syncEnabled;
    final running = c.syncRunning;
    final String status;
    if (!enabled) {
      status = '已关闭（默认）。开启后才会在局域网监听，并且只与配对过的设备交换数据。';
    } else if (!running) {
      status = c.syncStartError ?? '正在开启同步服务…';
    } else {
      status = '正在监听端口 ${c.syncPort}（仅局域网）· 只与已配对设备同步';
    }
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _sectionTitle(Icons.computer_rounded, '这台设备')),
              TextButton.icon(
                onPressed: _editName,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('改名'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${c.deviceName} · ${syncPlatformLabel(c.syncPlatform)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 4),
          const Text(
            '这个名字会显示在对方的已配对设备列表里。',
            style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('开启设备同步', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text(status,
                          style: TextStyle(
                              fontSize: 12,
                              color: enabled && !running ? AppColors.red : AppColors.muted,
                              height: 1.5)),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('sync-enabled-switch'),
                  value: enabled,
                  onChanged: _busyToggle ? null : _toggleSync,
                ),
              ],
            ),
          ),
          if (enabled && running) ...[
            const SizedBox(height: 16),
            const Text('本机地址（在另一台设备上填这里）', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.muted)),
            const SizedBox(height: 8),
            if (_addresses.isEmpty)
              const Text('正在获取本机局域网地址…若一直没有，请确认这台设备已连上 Wi-Fi 或热点。',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in _addresses)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(10)),
                      child: SelectableText(a,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.green)),
                    ),
                ],
              ),
            const SizedBox(height: 6),
            const Text(
              '如果另一台设备看不到你这里的配对码，可能是因为这个网络屏蔽了广播；在对方的「添加已配对设备」里手动填上面的地址也能配对。',
              style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.55),
            ),
          ],
        ],
      ),
    );
  }

  Widget _inviteCard() {
    final enabled = c.syncEnabled && c.syncRunning;
    final invite = _invite;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.key_rounded, '让另一台设备添加这台'),
          const SizedBox(height: 8),
          const Text(
            '先在这台点「生成配对码」，再在另一台设备的「已配对设备 → 添加已配对设备」里填入下面的地址和 6 位数字。两台设备要连在同一个 Wi-Fi / 热点。',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: (_busyInvite || !c.syncEnabled) ? null : _createInvite,
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: Text(_busyInvite ? '正在生成…' : (invite == null ? '生成配对码' : '重新生成配对码')),
              ),
              if (!c.syncEnabled)
                const Text('先打开上面的「开启设备同步」', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ],
          ),
          if (_inviteError != null) ...[
            const SizedBox(height: 10),
            Text(_inviteError!, style: const TextStyle(fontSize: 12.5, color: AppColors.red, height: 1.5)),
          ],
          if (invite != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Text('配对码', style: TextStyle(fontSize: 12.5, color: AppColors.green, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 12),
                      SelectableText(
                        invite.code,
                        key: const Key('sync-invite-code'),
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 6, color: AppColors.green),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final a in invite.addresses)
                    SelectableText('地址：$a',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.ink)),
                  const SizedBox(height: 6),
                  Text(
                      '5 分钟内有效（到 ${_fmtClock(invite.expiresAt)}）· 只能用一次 · 重新生成会让上一个失效。',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            enabled
                ? '对方把上面的地址和配对码填进它的「添加已配对设备」后，两边会自动互相配对并立刻同步一轮。'
                : '同步开关打开后才能生成配对码。',
            style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _peersCard() {
    final peers = c.syncPeers;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _sectionTitle(Icons.devices_rounded, '已配对设备')),
              OutlinedButton.icon(
                key: const Key('sync-add-peer'),
                onPressed: _addPeer,
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: const Text('添加已配对设备'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '只有这里列出的设备能读写本机记录。配对后每约 20 秒自动同步一轮；也可以点「立即同步」。',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 14),
          if (peers.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
              child: const Text(
                '还没有已配对设备。\n先在一台设备上生成配对码，再在另一台点上面的「添加已配对设备」。',
                style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.7),
              ),
            )
          else
            for (final peer in peers) _peerRow(peer),
          if (peers.isNotEmpty) ...[
            const SizedBox(height: 4),
            FilledButton.icon(
              key: const Key('sync-sync-all'),
              onPressed: _busySyncAll ? null : _syncAll,
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: Text(_busySyncAll ? '正在同步全部…' : '立即同步全部'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _peerRow(SyncPeerRow peer) {
    final syncing = _syncingPeers[peer.deviceId] == true;
    final last = peer.lastResult;
    final failed = last != null && last.startsWith('失败');
    final syncedAt = _fmtTime(peer.lastSyncedAt);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(10)),
                child: Icon(syncPlatformLabel(peer.platform) == 'Android' ? Icons.smartphone_rounded : Icons.computer_rounded,
                    size: 18, color: AppColors.green),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(peer.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${syncPlatformLabel(peer.platform)} · ${peer.address}',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              Wrap(
                spacing: 2,
                children: [
                  TextButton(
                    key: Key('sync-peer-sync-${peer.deviceId}'),
                    onPressed: syncing ? null : () => _syncPeer(peer),
                    child: Text(syncing ? '同步中…' : '立即同步'),
                  ),
                  TextButton(
                    onPressed: syncing ? null : () => _unpair(peer),
                    child: const Text('解除配对', style: TextStyle(color: AppColors.muted)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            last == null
                ? '已配对，还没同步过'
                : (failed ? last : '$last${syncedAt.isEmpty ? '' : ' · $syncedAt'}'),
            style: TextStyle(fontSize: 12, color: failed ? AppColors.red : AppColors.muted, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _rulesCard() {
    const lines = <String>[
      '会同步：游戏、区服、账号（含名称、顺序、每日刷新时间、自定义图标）、每日确认与撤回、补记、删除记录、游戏启动记录。',
      '不同步：本机游戏目录发现结果、程序/安装目录/包名绑定、启动跟踪开关、设备名称、同步密钥与地址、界面偏好。这些每台设备各自保留。',
      '同一天同一账号的确认/撤回、同一字段的改名、同一天的补记/撤回补记：按操作时钟比较，最大者胜出；时钟相同按设备 ID 决定。两端离线各改各的，同步后仍会得到同一个结果。',
      '游戏启动记录只按事件 ID 去重取并集，只用于「今天启动过」的提示，不会替你确认每日奖励。',
      '删除优先：只要某条游戏/区服/账号被任何一端删除过，墓碑会同步过去，另一端之后的改名、确认、补记都会在同步时应收敛为已删除，不会再把它复活。',
      '同步时机：开关开启后每约 20 秒自动同步一轮；回到前台或点「立即同步」也会同步。关闭应用或关闭开关后停止。',
      '网络与安全：只在同一局域网/热点内直连（HTTP，未加密），靠配对码和每台设备的共享密钥挡住陌生设备；不要连公共 Wi-Fi。跨网络、纯移动数据不可达，未做内网穿透。',
    ];
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.rule_rounded, '同步什么、怎么合并'),
          const SizedBox(height: 10),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 7),
                    child: Icon(Icons.circle, size: 5, color: AppColors.muted),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(line, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.65)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String _fmtClock(DateTime at) {
  final d = at.toLocal();
  return '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
}

String _fmtTime(String? iso) {
  if (iso == null) return '';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  final hm = '${_two(d.hour)}:${_two(d.minute)}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return '今天 $hm';
  return '${d.month} 月 ${d.day} 日 $hm';
}

class _DeviceNameDialog extends StatefulWidget {
  final String initial;
  const _DeviceNameDialog({required this.initial});

  @override
  State<_DeviceNameDialog> createState() => _DeviceNameDialogState();
}

class _DeviceNameDialogState extends State<_DeviceNameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final v = _controller.text.trim();
    if (v.isEmpty) return;
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('设备名称'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('别的设备在配对和同步时会显示这个名字。',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
            const SizedBox(height: 12),
            TextField(
              key: const Key('sync-device-name-field'),
              controller: _controller,
              autofocus: true,
              maxLength: 40,
              decoration: const InputDecoration(hintText: '例如：我的电脑、客厅手机'),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

/// 添加已配对设备：搜索附近设备或手动填地址，再填对方的一次性配对码。
class _AddPeerDialog extends StatefulWidget {
  final AppController controller;
  const _AddPeerDialog({required this.controller});

  @override
  State<_AddPeerDialog> createState() => _AddPeerDialogState();
}

class _AddPeerDialogState extends State<_AddPeerDialog> {
  final TextEditingController _address = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _busy = false;
  bool _searching = false;
  bool _searched = false;
  String? _error;
  List<NearbyDevice> _nearby = const [];

  AppController get c => widget.controller;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_searching) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final list = await c.discoverNearbyDevices();
      if (!mounted) return;
      setState(() {
        _nearby = list;
        _searched = true;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searched = true;
        _error = '搜索附近设备失败：${friendlySyncError(e)}';
      });
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final raw = _address.text.trim();
    final addr = parseSyncAddress(raw);
    if (addr == null) {
      setState(() => _error = '地址格式不对，应像 192.168.1.23:47821（在对方设备同步页的「本机地址」里）。');
      return;
    }
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = '配对码是对方设备上显示的 6 位数字。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await c.pairWithDevice(host: addr.host, port: addr.port, code: code);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlySyncError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加已配对设备'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '先在另一台设备上打开「设置 → 设备同步」，点「生成配对码」，把它页面上显示的地址和 6 位数字填到这里。两台设备要连在同一个 Wi-Fi / 热点。',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('sync-search-nearby'),
                    onPressed: _searching ? null : _search,
                    icon: const Icon(Icons.radar_rounded, size: 18),
                    label: Text(_searching ? '正在搜索附近设备…' : '搜索附近设备'),
                  ),
                ],
              ),
              if (_searched) ...[
                const SizedBox(height: 10),
                if (_nearby.isEmpty)
                  const Text(
                    '附近没有搜到。可能是对方还没生成配对码、广播被这个网络屏蔽了，或者不在同一个 Wi-Fi。也可以直接手动填地址和配对码。',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
                  )
                else
                  for (final d in _nearby)
                    InkWell(
                      key: Key('sync-nearby-${d.deviceId}'),
                      onTap: d.paired ? null : () => setState(() => _address.text = d.address),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          children: [
                            Icon(
                              syncPlatformLabel(d.platform) == 'Android'
                                  ? Icons.smartphone_rounded
                                  : Icons.computer_rounded,
                              size: 18,
                              color: AppColors.green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(d.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                                  Text(
                                    d.paired ? '${d.address} · 已配对' : '${d.address} · 已生成配对码，点一下填入',
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                                  ),
                                ],
                              ),
                            ),
                            Text(d.paired ? '已配对' : '填入',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: d.paired ? AppColors.muted : AppColors.green)),
                          ],
                        ),
                      ),
                    ),
              ],
              const SizedBox(height: 14),
              TextField(
                key: const Key('sync-peer-address-field'),
                controller: _address,
                decoration: const InputDecoration(
                  labelText: '对方地址（IP:端口）',
                  hintText: '例如 192.168.1.23:47821',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('sync-peer-code-field'),
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '6 位配对码',
                  hintText: '对方页面上显示的数字',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(fontSize: 12.5, color: AppColors.red, height: 1.55)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('取消')),
        FilledButton(
          key: const Key('sync-pair-submit'),
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? '配对中…' : '配对并同步'),
        ),
      ],
    );
  }
}
