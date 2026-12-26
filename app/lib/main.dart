import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'app_controller.dart';
import 'data/app_paths.dart';
import 'data/local_store.dart';
import 'platform/platform_services.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupError;
  AppController? controller;
  try {
    final dir = await resolveDataDirectory();
    final deviceId = loadOrCreateDeviceId(dir);
    final store = LocalStore.open(p.join(dir, 'daily_gacha.db'), deviceId: deviceId);
    controller = AppController(
      store: store,
      platform: createPlatformServices(dataDir: dir),
      dataDir: dir,
    );
  } catch (e) {
    startupError = '$e';
  }
  runApp(DailyGachaApp(controller: controller, startupError: startupError));
}

class DailyGachaApp extends StatelessWidget {
  final AppController? controller;
  final String? startupError;
  const DailyGachaApp({super.key, this.controller, this.startupError});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return MaterialApp(
      title: '每日二游提醒',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: c == null
          ? _StartupFailure(error: startupError ?? '未知错误')
          : ListenableBuilder(
              listenable: c,
              builder: (context, _) => HomePage(controller: c),
            ),
    );
  }
}

class _StartupFailure extends StatelessWidget {
  final String error;
  const _StartupFailure({required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.error_outline, size: 40, color: AppColors.red),
              const SizedBox(height: 14),
              const Text('无法打开本地数据', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              const Text('你的数据没有被改动。请把下面的信息保留下来，重启应用仍失败时再排查：', style: TextStyle(color: AppColors.muted, height: 1.6)),
              const SizedBox(height: 12),
              SelectableText(error, style: const TextStyle(fontFamily: 'Consolas', fontSize: 12.5, color: AppColors.red)),
            ]),
          ),
        ),
      ),
    );
  }
}
