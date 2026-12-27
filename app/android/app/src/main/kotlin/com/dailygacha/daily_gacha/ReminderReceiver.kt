package com.dailygacha.daily_gacha

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * M4 每日提醒的闹钟到点回调。只处理自己排的 action，不接收外部广播。
 * 是否真的发通知、发哪套文案、下一个槽位怎么排，全部由 ReminderScheduler 按
 * SharedPreferences 里的最新数据决定（提醒关闭时什么都不做）。
 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ReminderScheduler.ACTION_REMINDER) return
        try {
            ReminderScheduler.onAlarm(context)
        } catch (_: Exception) {
            // 闹钟广播不能崩：任何异常都吞掉，避免系统弹「应用停止运行」。
        }
    }
}
