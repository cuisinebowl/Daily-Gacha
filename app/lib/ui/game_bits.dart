import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../data/local_store.dart';
import 'theme.dart';

/// 游戏头像：纳入清单时从候选带过来的图标；没有图标（例如手动输入的游戏）用统一的占位图。
class GameAvatar extends StatelessWidget {
  final AppController controller;
  final GameRow game;
  final double size;
  const GameAvatar({super.key, required this.controller, required this.game, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final path = controller.iconFileFor(game.id);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(size * 0.28)),
      child: path != null
          ? Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, _, _) => Icon(Icons.sports_esports_rounded, size: size * 0.52, color: AppColors.green))
          : Icon(Icons.sports_esports_rounded, size: size * 0.52, color: AppColors.green),
    );
  }
}

/// 游戏级的启动提示：仅说明本机在这一天见过该游戏启动。
/// 它挂在游戏名旁边（不挂在账号上），也不代表任何账号玩过或领过奖励。
class LaunchHint extends StatelessWidget {
  final String label;
  final bool dense;
  const LaunchHint({super.key, this.label = '今天启动过', this.dense = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 8, vertical: dense ? 2 : 3),
      decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.play_arrow_rounded, size: dense ? 12 : 14, color: AppColors.amber),
        SizedBox(width: dense ? 1 : 2),
        Text(
          label,
          style: TextStyle(fontSize: dense ? 10.5 : 11.5, fontWeight: FontWeight.w700, color: AppColors.amber, height: 1.15),
        ),
      ]),
    );
  }
}
