package com.dailygacha.daily_gacha

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import 'package:flutter/services.dart';

/// Android 端只需要知道「应用私有目录在哪」。用极小的原生通道返回 filesDir，
/// 这样第一版无需引入 Flutter 插件，也无需 Windows 开发者模式的符号链接支持。
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily_gacha/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "filesDir" -> result.success(filesDir.absolutePath)
                    else -> result.notImplemented()
                }
            }
    }
}
