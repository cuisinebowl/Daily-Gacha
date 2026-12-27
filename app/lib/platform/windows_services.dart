// Windows 平台能力：本机游戏发现、图标、手动选择、进程快照。
//
// 约束：本工程不引入 Flutter 插件（这台 Windows 没有符号链接特权，插件构建会失败），
// 所以系统查询用两种方式完成：
//   - 读注册表/快捷方式/弹系统对话框：调用系统自带的 Windows PowerShell（脚本写到缓存目录执行）。
//   - 进程快照：dart:ffi 直接调 kernel32.dll（只读查询，不发任何输入）。
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/reminder.dart';
import '../discovery/game_dictionary.dart';
import 'platform_models.dart';
import 'reminder_platform.dart';
import 'platform_services.dart';

class WindowsPlatformServices implements PlatformServices, ReminderPlatform {
  final String dataDir;

  WindowsPlatformServices({required this.dataDir});

  @override
  bool get isWindows => true;
  @override
  bool get isAndroid => false;
  @override
  bool get supportsDiscovery => true;
  @override
  bool get supportsLaunchMonitoring => true;

  String get _cacheDir => p.join(dataDir, 'icons', 'cache');
  String get _psDir => p.join(dataDir, 'cache', 'ps');

  // ------------------------------------------------------------------ 公共能力

  @override
  Future<DiscoveryScan> scanInstalled() async {
    final warnings = <String>[];
    var sourcesChecked = 0;
    final builds = <String, _BuiltCandidate>{};
    final inv = await _readInventory(warnings);
    if (inv != null) {
      sourcesChecked += inv.uninstall.length + inv.shortcuts.length;

      // 1. 快捷方式：目标 exe 的文件名直接命中字典才算。注册表里的「鸣潮工坊」之类
      //    名字相近的条目，不会被当成游戏，最终以 exe 为准。
      for (final sc in inv.shortcuts) {
        final target = sc['targetPath'] ?? '';
        if (target.isEmpty) continue;
        final d = matchDictionaryByExeName(target);
        if (d == null) continue;
        final norm = normalizeWinPath(target);
        if (builds.containsKey(norm)) continue;
        // 只保留磁盘上真实存在的快捷方式目标。
        if (!File(target).existsSync()) continue;
        builds[norm] = _BuiltCandidate(
          DiscoveryCandidate(
            id: 'windows:exe:$norm',
            platform: 'windows',
            kind: 'exe',
            key: norm,
            name: d.name,
            source: '快捷方式',
            detail: target,
            dictionaryId: d.id,
            recognized: true,
          ),
          iconSource: target,
        );
      }

      // 2. 卸载登记项：按显示名命中字典 → 在安装根目录里找字典里的主程序 exe。
      //    找不到主程序就不报候选（启动器 exe 不能当游戏主程序）。
      for (final e in inv.uninstall) {
        final d = matchDictionaryByName(e.displayName);
        if (d == null) continue;
        final roots = <String>[];
        if (e.installLocation.isNotEmpty && Directory(e.installLocation).existsSync()) {
          roots.add(e.installLocation);
        }
        final iconExe = cleanIconPath(e.displayIcon);
        if (iconExe.toLowerCase().endsWith('.exe') && File(iconExe).existsSync()) {
          // 有的卸载项 DisplayIcon 直接就是游戏主程序（或启动器）。
          final iconName = baseNameOf(iconExe).toLowerCase();
          if (d.exeNames.contains(iconName)) {
            _addBuilt(builds, iconExe, d, '注册表', preferredIcon: iconExe);
            continue;
          }
          final dir = parentDirOf(iconExe);
          if (dir.isNotEmpty && Directory(dir).existsSync() && !roots.contains(dir)) roots.add(dir);
        }
        for (final root in roots) {
          final found = await _findExes(root, d.exeNames);
          if (found.isNotEmpty) {
            _addBuilt(builds, found.first, d, '注册表', preferredIcon: e.displayIcon, extraExes: found.skip(1).toList());
            break;
          }
        }
      }

      // 3. Steam：库配置 + appmanifest；只报字典里认识的游戏。
      if (inv.steamPath.isNotEmpty) {
        final steamRoots = <String>[inv.steamPath];
        final lf = File(p.join(inv.steamPath, 'steamapps', 'libraryfolders.vdf'));
        if (await lf.exists()) {
          try {
            for (final lib in parseSteamLibraryPaths(await lf.readAsString())) {
              if (!steamRoots.contains(lib)) steamRoots.add(lib);
            }
          } catch (err) {
            warnings.add('读取 Steam 库配置失败：$err');
          }
        }
        for (final lib in steamRoots) {
          final appsDir = Directory(p.join(lib, 'steamapps'));
          if (!await appsDir.exists()) continue;
          try {
            await for (final f in appsDir.list(followLinks: false)) {
              final base = baseNameOf(f.path).toLowerCase();
              if (f is! File || !base.startsWith('appmanifest_') || !base.endsWith('.acf')) continue;
              sourcesChecked++;
              final acf = await f.readAsString();
              final parsed = parseSteamAppManifest(acf);
              if (parsed == null) continue;
              final d = matchDictionaryByName(parsed.name);
              if (d == null) continue;
              final dir = p.join(lib, 'steamapps', 'common', parsed.installDir);
              final found = await _findExes(dir, d.exeNames);
              if (found.isNotEmpty) {
                _addBuilt(builds, found.first, d, 'Steam 库', extraExes: found.skip(1).toList());
              }
            }
          } catch (err) {
            warnings.add('读取 Steam 游戏目录失败（$lib）：$err');
          }
        }
      }
    }

    final out = builds.values.toList();
    await _populateIcons(out, warnings);
    return DiscoveryScan(
      candidates: out.map((b) => b.candidate).toList(),
      sourcesChecked: sourcesChecked,
      warnings: warnings,
    );
  }

  void _addBuilt(Map<String, _BuiltCandidate> builds, String exe, GameDictionaryEntry d, String source,
      {String? preferredIcon, List<String> extraExes = const []}) {
    final norm = normalizeWinPath(exe);
    final existing = builds[norm];
    if (existing != null) {
      // 已有更具体的来源就保留；仅当之前没有唯一定位时不会被覆盖。
      return;
    }
    final extras = <String>[];
    for (final x in extraExes) {
      final n = normalizeWinPath(x);
      if (n != norm && !extras.contains(n)) extras.add(n);
    }
    builds[norm] = _BuiltCandidate(
      DiscoveryCandidate(
        id: 'windows:exe:$norm',
        platform: 'windows',
        kind: 'exe',
        key: norm,
        name: d.name,
        source: source,
        detail: exe,
        dictionaryId: d.id,
        recognized: true,
        extraKeys: extras,
      ),
      iconSource: preferredIcon != null && _existsFile(preferredIcon) ? preferredIcon : exe,
    );
  }

  @override
  Future<DiscoveryCandidate?> inspectManualPath(String path) async {
    var raw = path.trim();
    if (raw.startsWith('"') && raw.endsWith('"') && raw.length >= 2) {
      raw = raw.substring(1, raw.length - 1).trim();
    }
    if (raw.isEmpty) return null;
    final type = FileSystemEntity.typeSync(raw);
    String exe;
    var extras = <String>[];
    if (type == FileSystemEntityType.file) {
      if (!raw.toLowerCase().endsWith('.exe')) return null;
      exe = raw;
    } else if (type == FileSystemEntityType.directory) {
      // 先按目录名猜是哪款游戏，只在它的主程序名里找；猜不出再把字典里所有 exe 名都找一遍。
      List<String> found = const [];
      final byDirName = matchDictionaryByName(baseNameOf(raw));
      if (byDirName != null) {
        found = await _findExes(raw, byDirName.exeNames, maxDepth: 6);
      }
      if (found.isEmpty) {
        found = await _findExes(raw, [for (final e in kGameDictionary) ...e.exeNames], maxDepth: 6);
      }
      if (found.isNotEmpty) {
        exe = found.first;
        final d0 = matchDictionaryByExeName(exe);
        extras = [
          for (final f in found.skip(1))
            if (matchDictionaryByExeName(f) == d0) normalizeWinPath(f),
        ];
      } else {
        final likely = await _findLikelyGameExe(raw);
        if (likely == null) return null;
        exe = likely;
      }
    } else {
      return null;
    }
    final d = matchDictionaryByExeName(exe);
    if (d != null) {
      final norm = normalizeWinPath(exe);
      final built = _BuiltCandidate(
        DiscoveryCandidate(
          id: 'windows:exe:$norm',
          platform: 'windows',
          kind: 'exe',
          key: norm,
          name: d.name,
          source: '手动选择',
          detail: exe,
          dictionaryId: d.id,
          recognized: true,
          extraKeys: extras.where((x) => x != norm).toList(),
        ),
        iconSource: exe,
      );
      final w = <String>[];
      await _populateIcons([built], w);
      return built.candidate;
    }
    // 字典收不进去的游戏：仍然可以纳入，名字尽量从程序信息或目录名读出来。
    var name = guessDisplayName(exe);
    final info = await _readFileDescription(exe);
    if (info != null && info.isNotEmpty && !_looksGeneric(info)) name = info;
    final norm = normalizeWinPath(exe);
    final built = _BuiltCandidate(
      DiscoveryCandidate(
        id: 'windows:exe:$norm',
        platform: 'windows',
        kind: 'exe',
        key: norm,
        name: name,
        source: '手动选择',
        detail: exe,
        recognized: false,
      ),
      iconSource: exe,
    );
    final w = <String>[];
    await _populateIcons([built], w);
    return built.candidate;
  }

  bool _looksGeneric(String s) {
    final t = s.toLowerCase().trim();
    return t.isEmpty || t == 'launcher' || t == 'game' || t == 'application' || t == 'setup' || t == 'installer' || t == 'unity crash handler';
  }

  @override
  Future<String?> pickProgram() => _pickPath('program');

  @override
  Future<String?> pickDirectory() => _pickPath('directory');

  /// 选一张本地图片（用作游戏图标）。和程序/目录选择一样走系统对话框。
  @override
  Future<String?> pickImage() => _pickPath('image');

  Future<String?> _pickPath(String mode) async {
    // 注意：以前这里把模式写死在脚本里的 `$program` 变量上，但调用时从未给它赋值，
    // PowerShell 里未定义变量为 $null，导致「浏览程序」也走了选文件夹的分支。
    // 现在由 Dart 显式把 `$mode` 注入脚本开头。
    final script = "\$mode = '$mode'\n" r'''
    Add-Type -AssemblyName System.Windows.Forms
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
  $form = New-Object System.Windows.Forms.Form
  $form.TopMost = $true
  $form.StartPosition = 'CenterScreen'
  $form.WindowState = 'Minimized'
  $form.ShowInTaskbar = $false
  $form.Show()
  $form.Activate()
  if ($mode -eq 'program' -or $mode -eq 'image') {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    if ($mode -eq 'program') {
      $dlg.Title = '选择游戏主程序（.exe）'
      $dlg.Filter = '程序 (*.exe)|*.exe'
    } else {
      $dlg.Title = '选择游戏图标图片'
      $dlg.Filter = '图片 (*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif|所有文件 (*.*)|*.*'
    }
    $dlg.Multiselect = $false
    $dlg.CheckFileExists = $true
    $dlg.CheckPathExists = $true
  } else {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择游戏安装目录'
    $dlg.ShowNewFolderButton = $false
  }
  $res = $dlg.ShowDialog($form)
  if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
    if ($mode -eq 'directory') { [Console]::Out.WriteLine('PICKED:' + $dlg.SelectedPath) } else { [Console]::Out.WriteLine('PICKED:' + $dlg.FileName) }
  }
  $form.Close()
} catch {
  [Console]::Out.WriteLine('PICKERR:' + $_.Exception.Message)
}
''';
    try {
      final r = await _runPsScript('pick', script);
      for (final line in const LineSplitter().convert(r.out)) {
        if (line.startsWith('PICKED:')) {
          final v = line.substring(7).trim();
          return v.isEmpty ? null : v;
        }
      }
      if (r.out.contains('PICKERR:')) return null;
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  Future<List<ProcessInfo>> snapshotProcesses() async {
    // FFI 调用很快，放到一个微任务里同步完成（不阻塞 UI 线程太久，通常 < 50ms）。
    return _snapshotProcesses();
  }

  // 使用情况访问是 Android 特有的能力；Windows 上这些调用永远不产生结果。
  @override
  Future<bool> hasUsageAccess() async => false;
  @override
  Future<void> openUsageAccessSettings() async {}
  @override
  Future<List<AndroidLaunchEvent>> usageLaunches({
    required DateTime since,
    required DateTime until,
    List<String>? packages,
  }) async =>
      const [];
  // 应用清单选择是 Android 的能力；Windows 用「指定程序/目录路径」。图片选择两边都用系统文件选择器。
  @override
  Future<List<InstalledApp>> listInstalledApps() async => const [];

  // ------------------------------------------------------------------ 提醒 / 托盘（M4）
  //
  // 托盘图标、关闭窗口隐藏到托盘、托盘气泡通知都在 runner（C++）里用 Win32 API 实现，
  // Dart 侧通过 MethodChannel 调它；这里不依赖任何 Flutter 插件。
  static const MethodChannel _desktopChannel = MethodChannel('daily_gacha/desktop');

  @override
  bool get supportsNotifications => true;
  @override
  bool get usesInAppReminderTimer => true;
  @override
  bool get supportsAutoStart => true;
  @override
  bool get supportsNotificationPermission => false;

  @override
  Future<bool> notificationPermissionGranted() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> showNotification({required String title, required String body}) async {
    try {
      final ok = await _desktopChannel.invokeMethod<bool>('showNotification', {
        'title': title,
        'body': body,
      });
      return ok ?? false;
    } catch (_) {
      // 旧窗口 / 宿主没有这个通道：返回失败，由控制器记下错误提示，不崩溃。
      return false;
    }
  }

  @override
  Future<void> syncReminderSchedule(ReminderSchedule schedule) async {
    // Windows 的定时与气泡都在应用进程内完成，原生侧不需要排程。
  }

  @override
  Future<bool> setCloseToTray(bool enabled) async {
    try {
      final ok = await _desktopChannel.invokeMethod<bool>('setCloseToTray', {'enabled': enabled});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> setAutoStart(bool enabled) async {
    const runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
    try {
      if (enabled) {
        final exe = Platform.resolvedExecutable;
        final r = await Process.run('reg', [
          'add', runKey, '/v', 'DailyGacha', '/t', 'REG_SZ', '/d', '"$exe" --tray', '/f',
        ]);
        return r.exitCode == 0;
      }
      final r = await Process.run('reg', ['delete', runKey, '/v', 'DailyGacha', '/f']);
      // 值本来就不存在（退出码 1）也算已经是关闭状态。
      return r.exitCode == 0 || r.exitCode == 1;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------------ 系统清单

  Future<_SystemInventory?> _readInventory(List<String> warnings) async {
    final script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'
$paths = @(
  'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$rows = New-Object System.Collections.ArrayList
foreach ($p in $paths) {
  Get-ItemProperty -Path $p | Where-Object { $_.DisplayName -and -not $_.SystemComponent -and -not $_.ParentKeyName } | ForEach-Object {
    [void]$rows.Add([pscustomobject]@{
      DisplayName = [string]$_.DisplayName
      InstallLocation = [string]$_.InstallLocation
      DisplayIcon = [string]$_.DisplayIcon
      Publisher = [string]$_.Publisher
    })
  }
}
$steamPath = ''
try {
  $sp = (Get-ItemProperty -Path 'HKCU:\SOFTWARE\Valve\Steam').SteamPath
  if ($sp) { $steamPath = [string]$sp }
} catch {}
if (-not $steamPath) {
  $guess = Join-Path ${env:ProgramFiles(x86)} 'Steam'
  if (Test-Path -LiteralPath $guess) { $steamPath = $guess }
}
$shortcuts = New-Object System.Collections.ArrayList
try {
  $shell = New-Object -ComObject WScript.Shell
  $dirs = @(
    [Environment]::GetFolderPath('Desktop'),
    [Environment]::GetFolderPath('CommonDesktopDirectory'),
    [Environment]::GetFolderPath('Programs'),
    [Environment]::GetFolderPath('CommonPrograms')
  )
  foreach ($d in $dirs) {
    if (-not $d) { continue }
    if (-not (Test-Path -LiteralPath $d)) { continue }
    Get-ChildItem -LiteralPath $d -Recurse -Filter *.lnk -File | ForEach-Object {
      try {
        $sc = $shell.CreateShortcut($_.FullName)
        $tp = [string]$sc.TargetPath
        if ($tp -and $tp.ToLower().EndsWith('.exe')) {
          [void]$shortcuts.Add([pscustomobject]@{ name = [string]$_.BaseName; targetPath = $tp; arguments = [string]$sc.Arguments })
        }
      } catch {}
    }
  }
} catch {}
[pscustomobject]@{ uninstall = @($rows); steamPath = $steamPath; shortcuts = @($shortcuts) } | ConvertTo-Json -Depth 4 -Compress
''';
    try {
      final r = await _runPsScript('inventory', script, timeout: const Duration(seconds: 40));
      if (r.exitCode != 0 || r.out.trim().isEmpty) {
        warnings.add('读取注册表 / 快捷方式失败（退出码 ${r.exitCode}）');
        return null;
      }
      dynamic decoded;
      try {
        decoded = jsonDecode(r.out.trim());
      } catch (_) {
        warnings.add('读取注册表 / 快捷方式失败：输出无法解析');
        return null;
      }
      if (decoded is! Map) return null;
      List<Map<String, String>> maps(dynamic v) {
        final list = v is List ? v : (v == null ? const [] : [v]);
        final res = <Map<String, String>>[];
        for (final item in list) {
          if (item is Map) {
            res.add(item.map((k, val) => MapEntry('$k', val == null ? '' : '$val')));
          }
        }
        return res;
      }

      final uninstallRaw = maps(decoded['uninstall']);
      final uninstall = <UninstallEntry>[];
      for (final m in uninstallRaw) {
        final name = m['DisplayName']?.trim() ?? '';
        if (name.isEmpty) continue;
        uninstall.add(UninstallEntry(
          displayName: name,
          installLocation: (m['InstallLocation'] ?? '').trim(),
          displayIcon: (m['DisplayIcon'] ?? '').trim(),
          publisher: (m['Publisher'] ?? '').trim(),
        ));
      }
      final steamPath = (decoded['steamPath'] ?? '').toString().trim();
      final shortcuts = maps(decoded['shortcuts']);
      return _SystemInventory(uninstall: uninstall, steamPath: steamPath, shortcuts: shortcuts);
    } catch (err) {
      warnings.add('读取本机游戏来源失败：$err');
      return null;
    }
  }

  // ------------------------------------------------------------------ 目录里找 exe

  static const _skipDirs = {
    r'$recycle.bin', 'system volume information', 'windows', 'node_modules', '.git', '.svn',
    'engine', 'content', 'paks', 'saved', 'cache', 'caches', 'logs', 'log', 'crashpad',
    'redist', 'redistributables', 'redistributable', '__pycache__', 'resources', 'locales',
    'crashreporter', 'crashreport', 'debug', 'symbols', 'backup', 'backups',
  };

  bool _skipDir(String name) {
    final n = name.toLowerCase();
    if (n.isEmpty) return true;
    if (n.startsWith('.')) return true;
    if (_skipDirs.contains(n)) return true;
    if (n.endsWith('_data')) return true;
    return false;
  }

  /// 在 [root] 下广度优先找 [exeNames] 里的 exe，按 [exeNames] 的先后排优先级
  /// （排第一的就是游戏真正的主程序；例如鸣潮的 Client-Win64-Shipping.exe 优先于引导 exe）。
  /// 找到排第一的主程序就停；其它已遇到的同款 exe 一并返回，供绑定为同一款游戏的附加程序。
  /// 最多下探 [maxDepth] 层、[maxDirs] 个目录。
  Future<List<String>> _findExes(String root, List<String> exeNames, {int maxDepth = 5, int maxDirs = 4000}) async {
    final r = root.trim();
    if (r.isEmpty) return const [];
    final start = Directory(r);
    if (!await start.exists()) return const [];
    final names = <String>[];
    for (final e in exeNames) {
      final n = e.toLowerCase();
      if (!names.contains(n)) names.add(n);
    }
    if (names.isEmpty) return const [];
    final primary = names.first;
    final found = <String, String>{};
    List<String> ordered() => [for (final n in names) if (found[n] != null) found[n]!];
    final queue = <({String dir, int depth})>[(dir: r, depth: 0)];
    var visited = 0;
    while (queue.isNotEmpty && visited < maxDirs) {
      final cur = queue.removeAt(0);
      visited++;
      List<FileSystemEntity> entries;
      try {
        entries = await Directory(cur.dir).list(followLinks: false).toList();
      } catch (_) {
        continue;
      }
      final dirs = <String>[];
      for (final e in entries) {
        if (e is File) {
          final name = baseNameOf(e.path).toLowerCase();
          if (names.contains(name) && !found.containsKey(name)) {
            found[name] = e.path;
            if (name == primary) return ordered();
          }
        } else if (e is Directory) {
          final name = baseNameOf(e.path);
          if (!_skipDir(name)) dirs.add(e.path);
        }
      }
      if (cur.depth < maxDepth) {
        dirs.sort();
        for (final d in dirs) {
          queue.add((dir: d, depth: cur.depth + 1));
        }
      }
    }
    return ordered();
  }

  /// 用户手动选了不知道游戏名的目录：找一个最像主程序的 exe（最大且不是安装/卸载器）。
  Future<String?> _findLikelyGameExe(String root) async {
    final bad = RegExp(r'(unins|uninst|uninstall|update|setup|install|redist|vcredist|dxweb|crashreport|report|repair|clean|elevat)', caseSensitive: false);
    final queue = <({String dir, int depth})>[(dir: root, depth: 0)];
    String? best;
    var bestSize = 0;
    var visited = 0;
    while (queue.isNotEmpty && visited < 800) {
      final cur = queue.removeAt(0);
      visited++;
      List<FileSystemEntity> entries;
      try {
        entries = await Directory(cur.dir).list(followLinks: false).toList();
      } catch (_) {
        continue;
      }
      final dirs = <String>[];
      for (final e in entries) {
        if (e is File && e.path.toLowerCase().endsWith('.exe')) {
          final name = baseNameOf(e.path);
          if (bad.hasMatch(name)) continue;
          int size;
          try {
            size = await e.length();
          } catch (_) {
            continue;
          }
          if (size < 200 * 1024) continue;
          if (size > bestSize) {
            bestSize = size;
            best = e.path;
          }
        } else if (e is Directory) {
          final name = baseNameOf(e.path);
          if (!_skipDir(name) && name.toLowerCase() != 'appdata') dirs.add(e.path);
        }
      }
      if (cur.depth < 3) {
        dirs.sort();
        for (final d in dirs) {
          queue.add((dir: d, depth: cur.depth + 1));
        }
      }
    }
    return best;
  }

  Future<String?> _readFileDescription(String exe) async {
    final script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$p = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($env:DG_PATH))
try {
  $vi = (Get-Item -LiteralPath $p).VersionInfo
  [pscustomobject]@{ description = [string]$vi.FileDescription; product = [string]$vi.ProductName } | ConvertTo-Json -Compress
} catch { '{}' }
''';
    try {
      final r = await _runPsScript('versioninfo', script, env: {'DG_PATH': base64.encode(utf8.encode(exe))}, timeout: const Duration(seconds: 10));
      final text = r.out.trim();
      if (text.isEmpty) return null;
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        final d = (decoded['description'] ?? '').toString().trim();
        return d.isEmpty ? null : d;
      }
    } catch (_) {}
    return null;
  }

  // ------------------------------------------------------------------ 图标

  Future<void> _populateIcons(List<_BuiltCandidate> builds, List<String> warnings) async {
    final items = <Map<String, String>>[];
    for (final b in builds) {
      if (b.candidate.iconPng != null) continue;
      final src = b.iconSource;
      if (src == null || src.isEmpty) continue;
      final hash = _stableHash(b.candidate.key);
      final out = p.join(_cacheDir, '$hash.png');
      if (File(out).existsSync() && File(out).lengthSync() > 0) {
        b.candidate = b.candidate.withIcon(out);
        continue;
      }
      items.add({'src': src, 'out': out});
    }
    if (items.isEmpty) return;
    try {
      await Directory(_cacheDir).create(recursive: true);
    } catch (err) {
      warnings.add('无法创建图标缓存目录：$err');
      return;
    }
    final script = r'''
$ErrorActionPreference = 'SilentlyContinue'
try {
  Add-Type -AssemblyName System.Drawing
  $json = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($env:DG_ICON_ITEMS))
  $items = $json | ConvertFrom-Json
  foreach ($it in $items) {
    $src = [string]$it.src
    $out = [string]$it.out
    try {
      $icon = $null
      if ($src.ToLower().EndsWith('.ico') -and (Test-Path -LiteralPath $src)) {
        try { $icon = New-Object System.Drawing.Icon($src, 64, 64) } catch { $icon = $null }
      }
      if ($icon -eq $null) {
        $exe = $src
        if (-not $exe.ToLower().EndsWith('.exe')) { $exe = [Environment]::ExpandEnvironmentVariables($exe) }
        if (Test-Path -LiteralPath $exe) { $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($exe) }
      }
      if ($icon -ne $null) {
        $bmp = $icon.ToBitmap()
        $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        $icon.Dispose()
      }
    } catch {}
  }
} catch {}
''';
    try {
      await _runPsScript('icons', script,
          env: {'DG_ICON_ITEMS': base64.encode(utf8.encode(jsonEncode(items)))}, timeout: const Duration(seconds: 40));
    } catch (err) {
      warnings.add('提取图标失败：$err');
    }
    for (final b in builds) {
      if (b.candidate.iconPng != null) continue;
      final hash = _stableHash(b.candidate.key);
      final out = p.join(_cacheDir, '$hash.png');
      if (File(out).existsSync() && File(out).lengthSync() > 0) {
        b.candidate = b.candidate.withIcon(out);
      }
    }
  }

  // ------------------------------------------------------------------ PowerShell 运行

  Future<_PsResult> _runPsScript(String name, String script, {Map<String, String>? env, Duration timeout = const Duration(seconds: 30)}) async {
    final dir = Directory(_psDir);
    await dir.create(recursive: true);
    final file = File(p.join(_psDir, '$name.ps1'));
    // Windows PowerShell 5.1 只有看到 BOM 才把脚本当 UTF-8 读。
    await file.writeAsString('\uFEFF$script', encoding: utf8, flush: true);
    final process = await Process.start(
      'powershell',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', file.path],
      environment: {...env ?? const <String, String>{}},
      runInShell: false,
    );
    final outFuture = _collect(process.stdout);
    final errFuture = _collect(process.stderr);
    final code = await process.exitCode.timeout(timeout, onTimeout: () {
      process.kill();
      return -1;
    });
    final out = await outFuture;
    final err = await errFuture;
    return _PsResult(code, out, err);
  }

  Future<String> _collect(Stream<List<int>> stream) async {
    final bytes = <int>[];
    await for (final chunk in stream) {
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  bool _existsFile(String path) {
    try {
      final cleaned = cleanIconPath(path);
      return cleaned.toLowerCase().endsWith('.ico') && File(cleaned).existsSync();
    } catch (_) {
      return false;
    }
  }

  String _stableHash(String s) {
    // FNV-1a 64bit → 16 位十六进制文件名，跨版本稳定，不依赖任何包。
    var hash = BigInt.parse('14695981039346656037');
    final prime = BigInt.parse('1099511628211');
    final mask = (BigInt.one << 64) - BigInt.one;
    for (final b in utf8.encode(s)) {
      hash = (hash ^ BigInt.from(b)) * prime & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  // ------------------------------------------------------------------ 进程快照（FFI）

  List<ProcessInfo> _snapshotProcesses() {
    final kernel = DynamicLibrary.open('kernel32.dll');
    final createSnapshot = kernel.lookupFunction<IntPtr Function(Uint32, Uint32), int Function(int, int)>('CreateToolhelp32Snapshot');
    final process32First = kernel.lookupFunction<Int32 Function(IntPtr, Pointer<_PROCESSENTRY32W>), int Function(int, Pointer<_PROCESSENTRY32W>)>('Process32FirstW');
    final process32Next = kernel.lookupFunction<Int32 Function(IntPtr, Pointer<_PROCESSENTRY32W>), int Function(int, Pointer<_PROCESSENTRY32W>)>('Process32NextW');
    final openProcess = kernel.lookupFunction<IntPtr Function(Uint32, Int32, Uint32), int Function(int, int, int)>('OpenProcess');
    final queryImage = kernel.lookupFunction<Int32 Function(IntPtr, Uint32, Pointer<Uint16>, Pointer<Uint32>), int Function(int, int, Pointer<Uint16>, Pointer<Uint32>)>('QueryFullProcessImageNameW');
    final getTimes = kernel.lookupFunction<Int32 Function(IntPtr, Pointer<_FILETIME>, Pointer<_FILETIME>, Pointer<_FILETIME>, Pointer<_FILETIME>), int Function(int, Pointer<_FILETIME>, Pointer<_FILETIME>, Pointer<_FILETIME>, Pointer<_FILETIME>)>('GetProcessTimes');
    final closeHandle = kernel.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

    const th32csSnapProcess = 0x00000002;
    const processQueryLimitedInformation = 0x1000;
    final snap = createSnapshot(th32csSnapProcess, 0);
    if (snap == 0 || snap == -1) {
      throw StateError('无法读取本机进程列表');
    }
    final entry = calloc<_PROCESSENTRY32W>();
    final buf = calloc<Uint16>(1024);
    final sizePtr = calloc<Uint32>();
    final creation = calloc<_FILETIME>();
    final exitTime = calloc<_FILETIME>();
    final kernelTime = calloc<_FILETIME>();
    final userTime = calloc<_FILETIME>();
    final out = <ProcessInfo>[];
    try {
      entry.ref.dwSize = sizeOf<_PROCESSENTRY32W>();
      var ok = process32First(snap, entry);
      while (ok != 0) {
        final pid = entry.ref.th32ProcessID;
        final name = _readWide(entry.ref.szExeFile);
        // 只查可执行映像（排除 0 / 4 系统进程）；读不到路径的进程保留名字，exePath 为空。
        if (pid > 4 && name.isNotEmpty) {
          String? path;
          DateTime? createdAt;
          final h = openProcess(processQueryLimitedInformation, 0, pid);
          if (h != 0) {
            try {
              sizePtr.value = 1024;
              if (queryImage(h, 0, buf, sizePtr) != 0) {
                final pathText = _readWidePtr(buf, sizePtr.value);
                if (pathText.isNotEmpty) path = pathText;
              }
              if (getTimes(h, creation, exitTime, kernelTime, userTime) != 0) {
                final low = creation.ref.dwLowDateTime;
                final high = creation.ref.dwHighDateTime;
                final fileTime = (high << 32) | low;
                final micros = (fileTime ~/ 10) - 11644473600000000;
                if (micros > 0) createdAt = DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true);
              }
            } finally {
              closeHandle(h);
            }
          }
          out.add(ProcessInfo(pid: pid, name: name, exePath: path, createdAt: createdAt));
        }
        ok = process32Next(snap, entry);
      }
    } finally {
      closeHandle(snap);
      calloc.free(entry);
      calloc.free(buf);
      calloc.free(sizePtr);
      calloc.free(creation);
      calloc.free(exitTime);
      calloc.free(kernelTime);
      calloc.free(userTime);
    }
    return out;
  }

  String _readWide(Array<Uint16> arr) {
    final codes = <int>[];
    for (var i = 0; i < 260; i++) {
      final c = arr[i];
      if (c == 0) break;
      codes.add(c);
    }
    return String.fromCharCodes(codes);
  }

  String _readWidePtr(Pointer<Uint16> ptr, int length) {
    final codes = <int>[];
    for (var i = 0; i < length; i++) {
      final c = ptr[i];
      if (c == 0) break;
      codes.add(c);
    }
    return String.fromCharCodes(codes);
  }
}

class _SystemInventory {
  final List<UninstallEntry> uninstall;
  final String steamPath;
  final List<Map<String, String>> shortcuts;
  _SystemInventory({required this.uninstall, required this.steamPath, required this.shortcuts});
}

class _BuiltCandidate {
  DiscoveryCandidate candidate;
  final String? iconSource;
  _BuiltCandidate(this.candidate, {this.iconSource});
}

class _PsResult {
  final int exitCode;
  final String out;
  final String err;
  _PsResult(this.exitCode, this.out, this.err);
}

final class _PROCESSENTRY32W extends Struct {
  @Uint32()
  external int dwSize;
  @Uint32()
  external int cntUsage;
  @Uint32()
  external int th32ProcessID;
  @UintPtr()
  external int th32DefaultHeapID;
  @Uint32()
  external int th32ModuleID;
  @Uint32()
  external int cntThreads;
  @Uint32()
  external int th32ParentProcessID;
  @Int32()
  external int pcPriClassBase;
  @Uint32()
  external int dwFlags;
  @Array(260)
  external Array<Uint16> szExeFile;
}

final class _FILETIME extends Struct {
  @Uint32()
  external int dwLowDateTime;
  @Uint32()
  external int dwHighDateTime;
}
