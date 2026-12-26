/// 内置的最小游戏识别表 + 纯匹配规则（不读系统）。
///
/// 设计取舍：
/// - 只认「名字能对上的常见游戏」；认不出的交给用户手动选程序，并尽量读出名字和图标。
/// - 匹配不区分大小写、忽略全/半角冒号和多余空格。
/// - exe 名是最后一道确认：注册表里的显示名（例如「原神」）只用来找安装根目录，
///   真正绑定到游戏的是那个会被启动的 exe 的完整路径。
library;

import 'dart:convert';

class GameDictionaryEntry {
  /// 稳定的内部标识，写进 game 的字典字段，以后同步/维护都靠它。
  final String id;

  /// 推荐展示名。
  final String name;

  /// 用于匹配安装项显示名、目录名、快捷方式名的别名（已包含 [name]）。
  final List<String> aliases;

  /// 会被启动的主程序 exe 文件名（小写）。
  final List<String> exeNames;

  const GameDictionaryEntry({required this.id, required this.name, required this.aliases, required this.exeNames});
}

/// 最小字典：只收进有把握的常见游戏。收录错了顶多认不出，不会把别的游戏认成它——
/// 因为最终以 exe 文件名确认，并且用户可以在纳入前改显示名。
const List<GameDictionaryEntry> kGameDictionary = [
  GameDictionaryEntry(id: 'genshin', name: '原神', aliases: ['原神', 'genshin impact', 'genshin'], exeNames: ['yuanshen.exe', 'genshinimpact.exe']),
  GameDictionaryEntry(id: 'hkrpg', name: '崩坏：星穹铁道', aliases: ['崩坏：星穹铁道', '崩坏:星穹铁道', '星穹铁道', 'honkai: star rail', 'honkai star rail'], exeNames: ['starrail.exe']),
  GameDictionaryEntry(id: 'nap', name: '绝区零', aliases: ['绝区零', 'zenless zone zero', 'zenless'], exeNames: ['zenlesszonezero.exe']),
  GameDictionaryEntry(id: 'bh3', name: '崩坏3', aliases: ['崩坏3', '崩坏三', '崩坏3rd', 'honkai impact 3rd', 'honkai impact 3'], exeNames: ['bh3.exe']),
  GameDictionaryEntry(id: 'wuwa', name: '鸣潮', aliases: ['鸣潮', 'wuthering waves'], exeNames: ['client-win64-shipping.exe', 'wuthering waves.exe']),
  GameDictionaryEntry(id: 'azurpromilia', name: '蓝色星原：旅谣', aliases: ['蓝色星原：旅谣', '蓝色星原:旅谣', '蓝色星原', 'azur promilia'], exeNames: ['azurpromilia.exe']),
  GameDictionaryEntry(id: 'endfield', name: '明日方舟：终末地', aliases: ['明日方舟：终末地', '明日方舟:终末地', '终末地', 'arknights: endfield', 'arknights endfield', 'endfield'], exeNames: ['endfield.exe']),
  GameDictionaryEntry(id: 'snowbreak', name: '尘白禁区', aliases: ['尘白禁区', 'snowbreak', 'snowbreak: containment zone'], exeNames: ['snowbreak.exe']),
  GameDictionaryEntry(id: 'pgr', name: '战双帕弥什', aliases: ['战双帕弥什', '战双', 'punishing: gray raven', 'punishing gray raven'], exeNames: ['pgr.exe', 'punishinggrayraven.exe']),
  GameDictionaryEntry(id: 'nikke', name: '胜利女神：妮姬', aliases: ['胜利女神：妮姬', '胜利女神:妮姬', '妮姬', 'nikke', 'goddess of victory: nikke'], exeNames: ['nikke.exe']),
  GameDictionaryEntry(id: 'reverse1999', name: '重返未来：1999', aliases: ['重返未来：1999', '重返未来:1999', '重返未来1999', 'reverse: 1999', 'reverse 1999'], exeNames: ['reverse1999.exe']),
  GameDictionaryEntry(id: 'uma', name: '赛马娘', aliases: ['赛马娘', 'umamusume', 'umamusume: pretty derby'], exeNames: ['umamusume.exe']),
];

/// 规范化名称：转小写、去首尾空白、统一冒号、压缩空白。
String normalizeGameName(String raw) {
  var s = raw.trim().toLowerCase();
  s = s.replaceAll('：', ':').replaceAll('　', ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  return s;
}

/// 名称比较键：在 [normalizeGameName] 基础上去掉空白、冒号和连接符，
/// 这样「Azur Promilia」「AzurPromilia」「Honkai: Star Rail」「HonkaiStarRail」能对上。
String _matchKey(String raw) => normalizeGameName(raw).replaceAll(RegExp(r'[\s:·・\-—_]+'), '');

/// 允许跟在游戏名后面的「装饰」：目录/快捷方式常见的后缀。
/// 只有这些后缀才允许「包含」匹配，避免把「星穹铁道工坊」这类工具认成游戏。
const Set<String> _benignNameSuffixes = {
  'game', 'launcher', 'client', 'shortcut', '快捷方式', '启动器', '客户端',
};

/// Windows 路径的稳定比较键：统一反斜杠、去重后的小写、去掉末尾分隔符。
String normalizeWinPath(String path) {
  var s = path.trim().replaceAll('/', '\\');
  while (s.length > 3 && s.endsWith('\\')) {
    s = s.substring(0, s.length - 1);
  }
  return s.toLowerCase();
}

/// 取路径最后一段（兼容 / 和 \）。
String baseNameOf(String path) {
  final parts = path.replaceAll('\\', '/').split('/').where((p) => p.isNotEmpty).toList();
  return parts.isEmpty ? '' : parts.last;
}

/// 取父目录（Windows 反斜杠输入返回反斜杠结尾的规范形式）。
String parentDirOf(String path) {
  final s = path.replaceAll('/', '\\');
  final i = s.lastIndexOf('\\');
  if (i <= 0) return '';
  var dir = s.substring(0, i);
  // 保留盘符根 C:\ 的写法
  if (RegExp(r'^[A-Za-z]:$').hasMatch(dir)) dir = '$dir\\';
  return dir;
}

/// 按 exe 文件名找字典条目；不认识返回 null。
GameDictionaryEntry? matchDictionaryByExeName(String exeNameOrPath) {
  final base = baseNameOf(exeNameOrPath).toLowerCase();
  if (base.isEmpty) return null;
  for (final e in kGameDictionary) {
    if (e.exeNames.contains(base)) return e;
  }
  return null;
}

/// 按显示名 / 目录名 / 别名找字典条目；不认识返回 null。
/// 匹配忽略大小写、空白、冒号和连接符；除完全相等外，只接受
/// 「游戏名 + 常见目录/快捷方式后缀」，例如「Genshin Impact Game」「原神 - 快捷方式」。
GameDictionaryEntry? matchDictionaryByName(String raw) {
  final n = _matchKey(raw);
  if (n.isEmpty) return null;
  GameDictionaryEntry? best;
  var bestLen = 0;
  for (final e in kGameDictionary) {
    for (final a in {...e.aliases, e.name}) {
      final na = _matchKey(a);
      if (na.isEmpty) continue;
      var hit = n == na;
      if (!hit && n.startsWith(na)) {
        var rest = n.substring(na.length);
        if (rest.startsWith('-')) rest = rest.substring(1);
        hit = _benignNameSuffixes.contains(rest);
      }
      if (hit && na.length > bestLen) {
        best = e;
        bestLen = na.length;
      }
    }
  }
  return best;
}

/// 没有字典命中时的展示名：取 exe 文件名（去扩展名），太像通用程序名就退到上级目录名。
String guessDisplayName(String exePath) {
  final base = baseNameOf(exePath);
  final noExt = base.contains('.') ? base.substring(0, base.lastIndexOf('.')) : base;
  // 通用程序名 / 启动器名不适合当游戏名，改用上级目录名（往往更像游戏名）。
  const generic = {
    'launcher', 'game', 'program', 'client', 'start', 'play', 'main', 'app', 'application',
    'unins000', 'uninstall', 'update', 'client-win64-shipping', 'client-win64-test', 'tgame', 'sgame',
  };
  if (noExt.isNotEmpty && !generic.contains(noExt.toLowerCase())) return noExt;
  final dir = parentDirOf(exePath);
  final dirName = baseNameOf(dir);
  if (dirName.isNotEmpty && !RegExp(r'^[A-Za-z]:$').hasMatch(dirName)) return dirName;
  return noExt.isEmpty ? '未知游戏' : noExt;
}

/// 从 PowerShell 输出的一行 JSON 中解析卸载项（只取需要的四个字段，容忍缺字段/空行）。
List<UninstallEntry> parseUninstallJson(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const [];
  dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    // PowerShell 5 在没有管道输出时可能带 BOM 或前后空白；再去掉 BOM 试一次。
    try {
      decoded = jsonDecode(text.replaceFirst('\uFEFF', ''));
    } catch (_) {
      return const [];
    }
  }
  final list = decoded is Map ? [decoded] : (decoded is List ? decoded : const []);
  final out = <UninstallEntry>[];
  for (final item in list) {
    if (item is! Map) continue;
    String str(dynamic v) => v is String ? v : (v == null ? '' : '$v');
    final name = str(item['DisplayName']).trim();
    if (name.isEmpty) continue;
    out.add(UninstallEntry(
      displayName: name,
      installLocation: str(item['InstallLocation']).trim(),
      displayIcon: str(item['DisplayIcon']).trim(),
      publisher: str(item['Publisher']).trim(),
    ));
  }
  return out;
}

class UninstallEntry {
  final String displayName;
  final String installLocation;
  final String displayIcon;
  final String publisher;
  const UninstallEntry({required this.displayName, required this.installLocation, required this.displayIcon, required this.publisher});
}

/// 从 DisplayIcon 字符串里取出 exe/ico 的路径：去掉末尾的 `,0` / `,1` 图标序号和包裹的引号。
String cleanIconPath(String raw) {
  var s = raw.trim();
  if (s.startsWith('"')) {
    final end = s.indexOf('"', 1);
    if (end > 0) return s.substring(1, end);
  }
  final m = RegExp(r'^(.*\.[A-Za-z0-9]{3}),\s*-?\d+$').firstMatch(s);
  if (m != null) s = m.group(1)!;
  return s.trim();
}

/// Steam 的 libraryfolders.vdf：取出所有 `"path"` 的值（转义的反斜杠还原）。
List<String> parseSteamLibraryPaths(String vdfText) {
  final out = <String>[];
  final re = RegExp(r'"path"\s+"([^"]+)"');
  for (final m in re.allMatches(vdfText)) {
    final p = m.group(1)!.replaceAll(r'\\', '\\');
    if (!out.contains(p)) out.add(p);
  }
  return out;
}

/// Steam 的 appmanifest：取 name 与 installdir。
({String name, String installDir})? parseSteamAppManifest(String acfText) {
  String? find(String key) {
    final m = RegExp('"$key"\\s+"([^"]*)"').firstMatch(acfText);
    return m?.group(1);
  }

  final name = find('name');
  final dir = find('installdir');
  if (name == null || dir == null) return null;
  return (name: name, installDir: dir);
}
