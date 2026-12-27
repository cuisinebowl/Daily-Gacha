import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// 读取图片的像素尺寸；读不出来返回 null。
Future<({int width, int height})?> imageSizeOf(String path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final w = frame.image.width;
    final h = frame.image.height;
    frame.image.dispose();
    codec.dispose();
    return (width: w, height: h);
  } catch (_) {
    return null;
  }
}

/// 把截图 [path] 里 [rect]（图片像素坐标）的区域裁出来并编码成 PNG。
/// 区域会自动夹在图片范围内；裁剪失败返回 null。
Future<Uint8List?> cropImageRectToPng(String path, ui.Rect rect) async {
  ui.Image? image;
  ui.Image? cropped;
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    image = frame.image;
    codec.dispose();
    final w = image.width;
    final h = image.height;
    if (w <= 0 || h <= 0) return null;
    final left = rect.left.round().clamp(0, w - 1).toInt();
    final top = rect.top.round().clamp(0, h - 1).toInt();
    final right = rect.right.round().clamp(left + 1, w).toInt();
    final bottom = rect.bottom.round().clamp(top + 1, h).toInt();
    final outW = right - left;
    final outH = bottom - top;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(left.toDouble(), top.toDouble(), outW.toDouble(), outH.toDouble()),
      ui.Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      paint,
    );
    final picture = recorder.endRecording();
    cropped = await picture.toImage(outW, outH);
    picture.dispose();
    final png = await cropped.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) return null;
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } catch (_) {
    return null;
  } finally {
    cropped?.dispose();
    image?.dispose();
  }
}
