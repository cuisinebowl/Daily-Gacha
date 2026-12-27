package com.dailygacha.daily_gacha

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.util.Calendar
import java.util.Locale

/**
 * M4 每日提醒的 Android 原生部分（不引入任何额外依赖）：
 *  - 把 Dart 传来的「提醒设置 + 今天待确认文案 + 兜底文案」存进 SharedPreferences；
 *  - 用 AlarmManager 排下一个提醒槽位（当天还有未确认 → 今天；否则 → 明天兜底）；
 *  - 到点由 ReminderReceiver 调用 [onAlarm]：发系统通知，再排下一个槽位；
 *  - 重启后由 BootReceiver 调用 [scheduleNext] 恢复排程（系统会在重启时清掉闹钟）。
 *
 * 只发本应用自己的本地通知，不联网、不申请使用情况之外的危险权限。
 */
object ReminderScheduler {
    const val ACTION_REMINDER = "com.dailygacha.daily_gacha.action.DAILY_REMINDER"

    private const val PREFS = "dg_reminder"
    private const val CHANNEL_ID = "daily_reminder"
    private const val NOTIFICATION_ID = 20260401
    private const val REQUEST_ALARM = 19765
    private const val REQUEST_NOTIFY = 19766

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun dayKey(millis: Long): String {
        val c = Calendar.getInstance()
        c.timeInMillis = millis
        return String.format(
            Locale.US, "%04d-%02d-%02d",
            c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH)
        )
    }

    private fun alarmPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context.applicationContext, ReminderReceiver::class.java)
            .setAction(ACTION_REMINDER)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        return PendingIntent.getBroadcast(context.applicationContext, REQUEST_ALARM, intent, flags)
    }

    /** Dart 每次状态变化后调用：写入最新数据并重排闹钟。enabled=false 时取消已排的闹钟。 */
    fun syncSchedule(
        context: Context,
        enabled: Boolean,
        minute: Int,
        repeatMinutes: Int,
        todayKey: String,
        todayPending: Boolean,
        todayTitle: String,
        todayBody: String,
        allTitle: String,
        allBody: String,
    ) {
        val p = prefs(context)
        p.edit()
            .putBoolean("enabled", enabled)
            .putInt("minute", minute.coerceIn(0, 1439))
            .putInt("repeat_minutes", if (repeatMinutes > 0) repeatMinutes else 0)
            .putString("today_key", todayKey)
            .putBoolean("today_pending", todayPending)
            .putString("today_title", todayTitle)
            .putString("today_body", todayBody)
            .putString("all_title", allTitle)
            .putString("all_body", allBody)
            .apply()
        cancel(context)
        if (enabled) scheduleNext(context, System.currentTimeMillis())
    }

    fun cancel(context: Context) {
        try {
            val am = context.applicationContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.cancel(alarmPendingIntent(context))
        } catch (_: Exception) {
        }
    }

    /**
     * 下一个槽位（毫秒）。规则与 Dart 的 nextReminderSlot 一致：
     *  - 今天还有未确认（todayPending 且 todayKey 还是今天）：今天 minute 或其后每个 repeat 分钟；
     *  - 其余（今天全完成 / 已过最后槽位 / 保存的是昨天的数据）：明天 minute（用兜底文案）。
     * 返回 (触发时刻, 是否用今天的精准文案)。
     */
    fun nextSlotMillis(
        nowMillis: Long,
        minute: Int,
        repeatMinutes: Int,
        todayKey: String,
        todayPending: Boolean,
    ): Pair<Long, Boolean> {
        val now = Calendar.getInstance()
        now.timeInMillis = nowMillis
        val safeMinute = minute.coerceIn(0, 1439)
        val start = Calendar.getInstance()
        start.timeInMillis = nowMillis
        start.set(Calendar.HOUR_OF_DAY, safeMinute / 60)
        start.set(Calendar.MINUTE, safeMinute % 60)
        start.set(Calendar.SECOND, 0)
        start.set(Calendar.MILLISECOND, 0)
        start.set(Calendar.YEAR, now.get(Calendar.YEAR))
        start.set(Calendar.DAY_OF_YEAR, now.get(Calendar.DAY_OF_YEAR))

        val todayIsCurrent = todayKey.isNotEmpty() && todayKey == dayKey(nowMillis)
        if (todayPending && todayIsCurrent) {
            val startAt = start.timeInMillis
            if (nowMillis <= startAt) return Pair(startAt, true)
            if (repeatMinutes > 0) {
                val elapsedMin = ((nowMillis - startAt) / 60000L).toInt()
                var k = elapsedMin / repeatMinutes + 1
                val maxK = (1439 - safeMinute) / repeatMinutes
                if (k <= maxK) return Pair(startAt + k * repeatMinutes * 60000L, true)
            }
        }
        val tomorrow = Calendar.getInstance()
        tomorrow.timeInMillis = start.timeInMillis
        tomorrow.add(Calendar.DAY_OF_MONTH, 1)
        tomorrow.set(Calendar.HOUR_OF_DAY, safeMinute / 60)
        tomorrow.set(Calendar.MINUTE, safeMinute % 60)
        tomorrow.set(Calendar.SECOND, 0)
        tomorrow.set(Calendar.MILLISECOND, 0)
        return Pair(tomorrow.timeInMillis, false)
    }

    /** 按 SharedPreferences 里的最新数据排下一个闹钟；未开启则什么也不做（已取消）。 */
    fun scheduleNext(context: Context, nowMillis: Long) {
        val ctx = context.applicationContext
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return
        val minute = p.getInt("minute", 21 * 60)
        val repeat = p.getInt("repeat_minutes", 0)
        val todayKey = p.getString("today_key", "") ?: ""
        val todayPending = p.getBoolean("today_pending", false)
        val (triggerAt, _) = nextSlotMillis(nowMillis, minute, repeat, todayKey, todayPending)
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = alarmPendingIntent(ctx)
        try {
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms() -> {
                    // 没有「闹钟与提醒」精确闹钟权限时退回到非精确的 allow-while-idle：
                    // 系统可能推迟几分钟（省电模式/Doze 下更明显），仍会提醒。
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                    } else {
                        am.set(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                    }
                }
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.M -> {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                }
                else -> am.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pi)
            }
        } catch (_: SecurityException) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                } else {
                    am.set(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                }
            } catch (_: Exception) {
            }
        } catch (_: Exception) {
        }
    }

    /** 闹钟到点：发通知（若还有效）并排下一个槽位。由 ReminderReceiver 调用。 */
    fun onAlarm(context: Context) {
        val ctx = context.applicationContext
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return
        val now = System.currentTimeMillis()
        val todayKey = p.getString("today_key", "") ?: ""
        val todayPending = p.getBoolean("today_pending", false)
        val useToday = todayPending && todayKey == dayKey(now)
        val title = if (useToday) {
            p.getString("today_title", "") ?: ""
        } else {
            p.getString("all_title", "") ?: ""
        }
        val body = if (useToday) {
            p.getString("today_body", "") ?: ""
        } else {
            p.getString("all_body", "") ?: ""
        }
        if (title.isNotEmpty()) {
            postNotification(ctx, title, body)
        }
        scheduleNext(ctx, now)
    }

    fun canPostNotifications(context: Context): Boolean {
        val ctx = context.applicationContext
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                if (ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                    return false
                }
            }
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            return nm.areNotificationsEnabled()
        } catch (_: Exception) {
            return false
        }
    }

    private fun ensureChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            val channel = NotificationChannel(CHANNEL_ID, "每日提醒", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "每天提醒还有哪些账号没确认（可在系统设置里关闭）"
            nm.createNotificationChannel(channel)
        }
    }

    /** 发一条本地通知；系统不允许时返回 false（不崩溃）。 */
    fun postNotification(context: Context, title: String, body: String): Boolean {
        val ctx = context.applicationContext
        if (!canPostNotifications(ctx)) return false
        return try {
            ensureChannel(ctx)
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
                ?: Intent(ctx, MainActivity::class.java)
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            var piFlags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                piFlags = piFlags or PendingIntent.FLAG_IMMUTABLE
            }
            val contentIntent = PendingIntent.getActivity(ctx, REQUEST_NOTIFY, launch, piFlags)
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(ctx, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(ctx)
            }
            builder.setSmallIcon(ctx.applicationInfo.icon)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(contentIntent)
                .setWhen(System.currentTimeMillis())
                .setShowWhen(true)
                .setOnlyAlertOnce(false)
                .setPriority(Notification.PRIORITY_HIGH)
            nm.notify(NOTIFICATION_ID, builder.build())
            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    /** 跳到系统里本应用的通知设置页。 */
    fun openNotificationSettings(context: Context) {
        val ctx = context.applicationContext
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
            } else {
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${ctx.packageName}")
                )
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            ctx.startActivity(intent)
        } catch (_: Exception) {
            try {
                val fallback = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${ctx.packageName}")
                )
                fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                ctx.startActivity(fallback)
            } catch (_: Exception) {
            }
        }
    }
}
