import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// 本应用只承诺 Windows 与 Android。
/// Windows 用 %APPDATA%\DailyGacha；Android 通过极小的原生通道取应用私有目录，
/// 因此 M1 不需要 Flutter 插件（也就绕开了本机缺少符号链接特权的问题）。
Future<String> resolveDataDirectory() async {
  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'];
    if (appData == null || appData.isEmpty) {
      throw StateError('Windows 没有 APPDATA 环境变量，无法定位本地数据目录');
    }
    final dir = p.join(appData, 'DailyGacha');
    // 首次启动时目录还不存在：必须在写入设备 ID / 数据库前建好。
    Directory(dir).createSync(recursive: true);
    return dir;
  }
  if (Platform.isAndroid) {
    const channel = MethodChannel('daily_gacha/storage');
    final dir = await channel.invokeMethod<String>('filesDir');
    if (dir == null || dir.isEmpty) throw StateError('Android 未返回数据目录');
    return dir;
  }
  throw UnsupportedError('第一版只支持 Windows 与 Android');
}

/// 读取本机设备 ID；首次运行创建一个随机 ID 并保存在数据目录。
/// 这个 ID 只用于同步时区分「哪台设备写的」。
String loadOrCreateDeviceId(String dir) {
  final file = File(p.join(dir, 'device_id.txt'));
  if (file.existsSync()) {
    final v = file.readAsStringSync().trim();
    if (v.isNotEmpty) return v;
  }
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  final id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  file.writeAsStringSync(id, flush: true);
  return id;
}
