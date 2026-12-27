package com.dailygacha.daily_gacha

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * M4：系统重启或本应用升级后，AlarmManager 里排的闹钟会被清掉。
 * 这里按 SharedPreferences 里保存的提醒设置重新排下一个槽位（未开启提醒则什么都不做）。
 * 不联网、不弹通知。
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == "android.intent.action.QUICKBOOT_POWERON"
        ) {
            try {
                ReminderScheduler.scheduleNext(context.applicationContext, System.currentTimeMillis())
            } catch (_: Exception) {
            }
        }
    }
}
