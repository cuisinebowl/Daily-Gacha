import 'dart:math' as math;
import 'dart:ui' show Rect;

import '../platform/platform_models.dart';
import 'game_dictionary.dart';

/// 截图里一行 OCR 文字命中的游戏候选。
class ScreenshotMatch {
  final GameDictionaryEntry entry;
  final String text;
  final OcrTextLine line;
  final int aliasLength;

  const ScreenshotMatch({
    required this.entry,
    required this.text,
    required this.line,
    required this.aliasLength,
  });
}

/// 从 OCR 结果里找可能对应已知游戏的文字行；同一款游戏只保留最具体的一行。
/// 返回顺序按文字从上到下、从左到右。
List<ScreenshotMatch> matchScreenshotLines(OcrResult ocr) {
  final best = <String, ScreenshotMatch>{};
  for (final line in ocr.lines) {
    final raw = line.text.trim();
    if (raw.isEmpty) continue;
    final hit = matchDictionaryInLooseText(raw);
    if (hit == null) continue;
    final m = ScreenshotMatch(
      entry: hit.entry,
      text: raw,
      line: line,
      aliasLength: hit.aliasLength,
    );
    final prev = best[hit.entry.id];
    final better = prev == null ||
        m.aliasLength > prev.aliasLength ||
        (m.aliasLength == prev.aliasLength &&
            (m.line.top < prev.line.top || (m.line.top == prev.line.top && m.line.left < prev.line.left)));
    if (better) best[hit.entry.id] = m;
  }
  final out = best.values.toList()
    ..sort((a, b) {
      final byTop = a.line.top.compareTo(b.line.top);
      if (byTop != 0) return byTop;
      return a.line.left.compareTo(b.line.left);
    });
  return out;
}

/// 由游戏名文字行的位置猜测图标默认裁剪框：图标一般在文字正上方，边长约等于行高的 4.4 倍。
/// 返回图片像素坐标里的正方形，不会越界。
Rect defaultIconCropForLine(OcrTextLine line, int imageWidth, int imageHeight) {
  final w = imageWidth.toDouble();
  final h = imageHeight.toDouble();
  if (w <= 0 || h <= 0) return Rect.zero;
  final lineH = math.max(line.bottom - line.top, h * 0.012);
  final maxSide = math.min(w, h);
  final side = (lineH * 4.4).clamp(maxSide * 0.08, maxSide * 0.5).toDouble();
  final cx = (line.left + line.right) / 2;
  final left = (cx - side / 2).clamp(0.0, w - side).toDouble();
  final top = (line.top - lineH * 0.45 - side).clamp(0.0, h - side).toDouble();
  return Rect.fromLTWH(left, top, side, side);
}

/// 没有文字命中（或 OCR 失败）时的默认裁剪框：图片上方居中的一个正方形，用户可拖动/缩放。
Rect defaultIconCrop(int imageWidth, int imageHeight) {
  final w = imageWidth.toDouble();
  final h = imageHeight.toDouble();
  if (w <= 0 || h <= 0) return Rect.zero;
  final side = math.min(w, h) * 0.32;
  return Rect.fromLTWH((w - side) / 2, h * 0.16, side, side);
}

/// 把拖拽后的裁剪框限制在图片内并保持正方形，边长不小于 [minSide]。
Rect clampSquareCrop(Rect crop, int imageWidth, int imageHeight, {double minSide = 24}) {
  final w = imageWidth.toDouble();
  final h = imageHeight.toDouble();
  final maxSide = math.min(w, h);
  if (maxSide <= 0) return Rect.zero;
  final minAllowed = math.min(minSide, maxSide);
  final side = crop.width.clamp(minAllowed, maxSide).toDouble();
  final left = crop.left.clamp(0.0, w - side).toDouble();
  final top = crop.top.clamp(0.0, h - side).toDouble();
  return Rect.fromLTWH(left, top, side, side);
}
