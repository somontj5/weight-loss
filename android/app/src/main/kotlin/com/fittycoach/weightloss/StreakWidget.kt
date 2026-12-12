package com.fittycoach.weightloss

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.time.LocalDate

/**
 * Виджет «Курс» на рабочем столе. Приложение кладёт в SharedPreferences
 * номера дней (epoch day), когда была записана еда, а курс виджет считает
 * сам при каждом обновлении. Поэтому он правильно переключается на новый
 * день, даже если приложение не открывали.
 */
class StreakWidget : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, build(context))
        }
    }

    companion object {
        const val PREFS = "fitty_widget"
        const val KEY_DONE = "done_days"
        const val KEY_START = "start_day"

        private val WD = arrayOf("Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс")

        fun save(context: Context, done: String, start: Long) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY_DONE, done)
                .putLong(KEY_START, start)
                .apply()
            refreshAll(context)
        }

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, StreakWidget::class.java))
            if (ids.isEmpty()) return
            val views = build(context)
            for (id in ids) mgr.updateAppWidget(id, views)
        }

        private fun daysWord(n: Int): String {
            val m100 = n % 100
            val m10 = n % 10
            return when {
                m100 in 11..14 -> "дней"
                m10 == 1 -> "день"
                m10 in 2..4 -> "дня"
                else -> "дней"
            }
        }

        private fun build(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val done = HashSet<Long>()
            (prefs.getString(KEY_DONE, "") ?: "").split(",").forEach {
                it.trim().toLongOrNull()?.let { v -> done.add(v) }
            }
            val start = prefs.getLong(KEY_START, -1L)
            val today = LocalDate.now().toEpochDay()
            val todayDone = done.contains(today)

            // Курс: назад от сегодня (если записано) или от вчера.
            var cursor = if (todayDone) today else today - 1
            var current = 0
            while (done.contains(cursor)) {
                current++
                cursor--
            }
            val atRisk = current > 0 && !todayDone
            val first = done.minOrNull()
            val begin = when {
                first == null && start < 0 -> null
                first == null -> start
                start < 0 -> first
                else -> minOf(first, start)
            }

            val views = RemoteViews(context.packageName, R.layout.streak_widget)
            views.setTextViewText(R.id.num, current.toString())
            views.setInt(
                R.id.num, "setBackgroundResource",
                if (current > 0) R.drawable.widget_num_bg else R.drawable.widget_num_bg_off
            )
            views.setTextColor(R.id.num, if (current > 0) 0xFFFFFFFF.toInt() else 0xFF5E6B63.toInt())
            views.setTextViewText(
                R.id.title,
                if (current == 0) "Курс пока не начат" else "Курс: $current ${daysWord(current)}"
            )
            views.setTextViewText(
                R.id.subtitle,
                when {
                    current == 0 && todayDone -> "Сегодня записано"
                    current == 0 -> "Запиши сегодняшнюю еду"
                    atRisk -> "Сегодня ещё пусто. Запиши еду"
                    else -> "Так держать"
                }
            )
            views.setTextColor(
                R.id.subtitle,
                if (atRisk) 0xFFC8501F.toInt() else 0xFF5E6B63.toInt()
            )

            val dots = intArrayOf(R.id.dot0, R.id.dot1, R.id.dot2, R.id.dot3, R.id.dot4, R.id.dot5, R.id.dot6)
            val lbls = intArrayOf(R.id.lbl0, R.id.lbl1, R.id.lbl2, R.id.lbl3, R.id.lbl4, R.id.lbl5, R.id.lbl6)
            for (i in 0..6) {
                val day = today - (6 - i)
                val isDone = done.contains(day)
                val missed = !isDone && day < today && begin != null && day >= begin
                val res = when {
                    isDone -> R.drawable.dot_done
                    missed -> R.drawable.dot_missed
                    day == today -> R.drawable.dot_today
                    else -> R.drawable.dot_empty
                }
                views.setImageViewResource(dots[i], res)
                val wd = LocalDate.ofEpochDay(day).dayOfWeek.value
                views.setTextViewText(lbls[i], WD[wd - 1])
            }

            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (launch != null) {
                val pi = PendingIntent.getActivity(
                    context, 0, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.widget_root, pi)
            }
            return views
        }
    }
}
