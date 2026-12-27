package com.dailygacha.daily_gacha

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.Manifest
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

/**
 * Android 端原生通道（不引入额外 Flutter 插件）：
 *  - daily_gacha/storage  ：应用私有目录
 *  - daily_gacha/platform ：已安装应用与图标、使用情况访问授权、启动事件、
 *                          系统图片选择（选图片用作自定义游戏图标）
 *
 * 只读查询：不申请任何危险权限，不修改任何应用或系统设置。
 * 「使用情况访问」必须由用户在系统设置里亲手开启；我们只能检查并跳转。
 */
class MainActivity : FlutterActivity() {
    private val storageChannel = "daily_gacha/storage"
    private val platformChannel = "daily_gacha/platform"

    /** 正在等系统图片选择器返回的调用；一次只允许一个。 */
    private var pendingImageResult: MethodChannel.Result? = null

    /**
     * 系统图片选择器用 startActivityForResult 取回（FlutterActivity 不是 ComponentActivity，
     * 没有 registerForActivityResult）。选中的图片复制到应用缓存目录，交给 Dart 读。
     */
    private val requestPickImage = 19763

    /** M4 每日提醒：Android 13+ 的通知权限请求；一次只允许一个。 */
    private val requestNotificationPermission = 19764
    private var pendingNotificationResult: MethodChannel.Result? = null

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != requestPickImage) return
        val result = pendingImageResult
        pendingImageResult = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val dir = File(cacheDir, "picked_images")
            dir.mkdirs()
            dir.listFiles()?.forEach { it.delete() }
            val outFile = File(dir, "shot_${System.currentTimeMillis()}.img")
            val input = contentResolver.openInputStream(uri)
                ?: throw IllegalStateException("无法读取所选图片")
            input.use { ins -> outFile.outputStream().use { outs -> ins.copyTo(outs) } }
            result.success(outFile.absolutePath)
        } catch (e: Exception) {
            result.error("PICK_FAILED", e.message ?: e.javaClass.simpleName, null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storageChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "filesDir" -> result.success(filesDir.absolutePath)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, platformChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scanInstalledApps" -> {
                        // PackageManager 查询可能稍慢：放到后台线程，结果回主线程。
                        thread(name = "dg-scan-apps") {
                            try {
                                val apps = scanInstalledApps()
                                runOnUiThread { result.success(apps) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("SCAN_FAILED", e.message ?: e.javaClass.simpleName, null) }
                            }
                        }
                    }
                    "hasUsageAccess" -> result.success(hasUsageAccess())
                    "listInstalledApps" -> {
                        thread(name = "dg-list-apps") {
                            try {
                                val apps = scanInstalledApps()
                                runOnUiThread { result.success(apps) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("SCAN_FAILED", e.message ?: e.javaClass.simpleName, null) }
                            }
                        }
                    }
                    "pickImage" -> {
                        if (pendingImageResult != null) {
                            pendingImageResult?.success(null)
                        }
                        pendingImageResult = result
                        try {
                            val intent = Intent(Intent.ACTION_GET_CONTENT)
                            intent.addCategory(Intent.CATEGORY_OPENABLE)
                            intent.type = "image/*"
                            startActivityForResult(Intent.createChooser(intent, "选择图标图片"), requestPickImage)
                        } catch (e: Exception) {
                            pendingImageResult = null
                            result.error("PICK_FAILED", e.message ?: e.javaClass.simpleName, null)
                        }
                    }
                    "openUsageAccessSettings" -> {
                        openUsageAccessSettings()
                        result.success(null)
                    }
                    "usageEvents" -> {
                        try {
                            val since = call.argument<Number>("sinceMillis")?.toLong() ?: 0L
                            val until = call.argument<Number>("untilMillis")?.toLong() ?: System.currentTimeMillis()
                            val allow = call.argument<List<String>>("packages")?.toSet()
                            result.success(usageEvents(since, until, allow))
                        } catch (e: SecurityException) {
                            result.success(emptyList<Map<String, Any>>())
                        } catch (e: Exception) {
                            result.error("USAGE_FAILED", e.message ?: e.javaClass.simpleName, null)
                        }
                    }
                    // ---- M4 每日提醒 + 通知（不联网；只发本应用自己的本地通知）----
                    "notificationPermissionGranted" -> {
                        result.success(ReminderScheduler.canPostNotifications(this))
                    }
                    "requestNotificationPermission" -> {
                        requestNotificationPermission(result)
                    }
                    "openNotificationSettings" -> {
                        ReminderScheduler.openNotificationSettings(this)
                        result.success(null)
                    }
                    "showNotification" -> {
                        val title = call.argument<String>("title") ?: ""
                        val body = call.argument<String>("body") ?: ""
                        result.success(ReminderScheduler.postNotification(this, title, body))
                    }
                    "syncReminderSchedule" -> {
                        try {
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            val minute = call.argument<Number>("minute")?.toInt() ?: (21 * 60)
                            val repeat = call.argument<Number>("repeatMinutes")?.toInt() ?: 0
                            val todayKey = call.argument<String>("todayKey") ?: ""
                            val todayPending = call.argument<Boolean>("todayPending") ?: false
                            val todayTitle = call.argument<String>("todayTitle") ?: ""
                            val todayBody = call.argument<String>("todayBody") ?: ""
                            val allTitle = call.argument<String>("allTitle") ?: ""
                            val allBody = call.argument<String>("allBody") ?: ""
                            ReminderScheduler.syncSchedule(
                                applicationContext, enabled, minute, repeat, todayKey,
                                todayPending, todayTitle, todayBody, allTitle, allBody
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("REMINDER_FAILED", e.message ?: e.javaClass.simpleName, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** 请求 Android 13+ 的通知权限；低版本直接返回通知是否可用。 */
    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(ReminderScheduler.canPostNotifications(this))
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        pendingNotificationResult?.success(false)
        pendingNotificationResult = result
        try {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), requestNotificationPermission)
        } catch (e: Exception) {
            pendingNotificationResult = null
            result.success(false)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != requestNotificationPermission) return
        val result = pendingNotificationResult
        pendingNotificationResult = null
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        result?.success(granted)
    }

    /** 有启动入口（桌面可见）的应用：返回包名、显示名、图标 PNG 的 base64。 */
    private fun scanInstalledApps(): List<Map<String, Any>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val activities = pm.queryIntentActivities(intent, 0)
        val seen = HashSet<String>()
        val out = ArrayList<Map<String, Any>>(activities.size)
        for (ri in activities) {
            val pkg = ri.activityInfo?.packageName ?: continue
            if (pkg == packageName) continue // 不把自己列成游戏
            if (!seen.add(pkg)) continue
            val label = try {
                ri.loadLabel(pm).toString()
            } catch (e: Exception) {
                pkg
            }
            val entry = HashMap<String, Any>()
            entry["packageName"] = pkg
            entry["label"] = label
            // 系统给这个应用的分类：游戏（CATEGORY_GAME）。二游通常会被标成游戏；
            // Dart 侧还会用内置字典按名字再认一遍，避免漏掉没被标成游戏的二游。
            val ai = ri.activityInfo?.applicationInfo
            val isGame = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ai?.category == ApplicationInfo.CATEGORY_GAME
            } else {
                @Suppress("DEPRECATION")
                ((ai?.flags ?: 0) and ApplicationInfo.FLAG_IS_GAME) != 0
            }
            entry["isGame"] = isGame
            try {
                val icon = ri.loadIcon(pm)
                val png = drawableToPng(icon, 96)
                if (png != null) entry["iconPngBase64"] = png
            } catch (_: Exception) {
            }
            out.add(entry)
        }
        out.sortBy { (it["label"] as? String ?: "").lowercase() }
        return out
    }

    private fun drawableToPng(drawable: Drawable, size: Int): String? {
        val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
            val src = drawable.bitmap
            val scaled = Bitmap.createScaledBitmap(src, size, size, true)
            if (scaled != src) src.recycle()
            scaled
        } else {
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(canvas)
            bmp
        }
        val bos = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, bos)
        bitmap.recycle()
        return Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP)
    }

    private fun hasUsageAccess(): Boolean {
        return try {
            val appOps = getSystemService(APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (e: Exception) {
            false
        }
    }

    /** 打开系统「使用情况访问」列表，让用户自己找到本应用并开启。 */
    private fun openUsageAccessSettings() {
        try {
            val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val intent = Intent(Settings.ACTION_SETTINGS)
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
            } catch (_: Exception) {
            }
        }
    }

    /**
     * 指定时间范围内切换到前台的启动事件。
     * - API 29+ 用 ACTIVITY_RESUMED / MOVE_TO_FOREGROUND；更老版本只有 MOVE_TO_FOREGROUND。
     * - 同一应用连续的界面切换（每次打开页面都会上报）合并为一次启动：
     *   只有「前台应用发生变化」才产生一条事件，避免在游戏内点一次按钮就算成多次启动。
     * - 排除本应用与桌面/系统界面（包名不像是游戏启动的情况由调用方只关心绑定的包）。
     */
    private fun usageEvents(since: Long, until: Long, allow: Set<String>?): List<Map<String, Any>> {
        val usm = getSystemService(USAGE_STATS_SERVICE) as UsageStatsManager
        val events = usm.queryEvents(since, until) ?: return emptyList()
        val ev = UsageEvents.Event()
        val out = ArrayList<Map<String, Any>>()
        var lastForeground: String? = null
        while (events.hasNextEvent()) {
            events.getNextEvent(ev)
            val type = ev.eventType
            val isForeground = type == UsageEvents.Event.MOVE_TO_FOREGROUND ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && type == UsageEvents.Event.ACTIVITY_RESUMED)
            if (!isForeground) continue
            val pkg = ev.packageName ?: continue
            // 先更新「当前前台包名」：本应用、桌面、其它应用都会把游戏挤出前台，
            // 这样「游戏 → 本应用 → 游戏」才不会被误合并成同一次启动。
            if (pkg == lastForeground) continue
            lastForeground = pkg
            if (pkg == packageName) continue
            if (allow != null && !allow.contains(pkg)) continue
            val m = HashMap<String, Any>()
            m["packageName"] = pkg
            m["timestampMillis"] = ev.timeStamp
            out.add(m)
        }
        return out
    }
}
